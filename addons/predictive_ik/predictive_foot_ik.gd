class_name PredictiveFootIK
extends SkeletonModifier3D
## Call prepare() from the controller's physics tick, after evaluating its unmodified
## walk pose. All raycasts happen there, never in a deferred skeleton callback.
const Path = preload("res://addons/predictive_ik/foot_path.gd")
const TwoBone = preload("res://addons/envelope_ik/two_bone.gd")
const Motion = preload("res://addons/predictive_ik/motion_envelope.gd")
const Gait = preload("res://addons/predictive_ik/gait.gd")

@export var pelvis_bone: StringName = &"pelvis"
@export var tip_names: Array[StringName] = [&"foot_R", &"foot_L"]
@export_flags_3d_physics var terrain_mask := 1
@export_range(0.01, 0.4, 0.001) var ankle_height := 0.115
@export var knee_directions: Array[Vector3] = [Vector3(-0.13, 0, 1), Vector3(0.13, 0, 1)]
## Calibration basis of each sole in the corresponding foot bone's space.
## Local Y is the sole normal. The configured motion axis points towards the toe.
@export var sole_frames: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
@export var predict := true
@export var release_height := 0.003
@export var plant_height := 0.0015
@export var landing_blend := 0.020
@export var stop_timeout := 0.62
@export var max_pelvis_offset := 0.38
@export var pivot_response := 17.0
@export var stride_scale := 1.0
@export var max_prediction_distance := 2.5
@export var sole_guard := true
@export var toe_length := 0.25
@export var heel_length := 0.143
@export var sole_half_width := 0.114
@export var motion_axis := Vector3.BACK

class Foot:
	var tip := -1
	var knee := -1
	var hip := -1
	var reference := Transform3D.IDENTITY
	var anchor_heading := Basis.IDENTITY
	var landing_heading := Basis.IDENTITY
	var curved := false
	var clearance := 0.0
	var follow_position := Vector3.ZERO
	var follow_heading := Basis.IDENTITY
	var overlay_path := PackedVector3Array()
	var future_root := Vector3.ZERO
	var sole_frame := Basis.IDENTITY
	var hit := {}
	var anchor := {}
	var landing := {}
	var path := PackedVector3Array()
	var target := Vector3.ZERO
	var normal := Vector3.UP
	var orientation := Basis.IDENTITY
	var handoff := Vector3.ZERO
	var previous_bend := Vector3.ZERO
	var solved := Vector3.ZERO
	var lift := 0.0
	var remaining := 0.0
	var progress := 0.0
	var stop_time := 0.0
	var weight := 0.0
	var planted := false
	var predicting := false
	var initialized := false
	var valid := false
	var path_error := ""
	var last_request := false
	var length_sum := 0.0
	var landing_span := 0.0
	var reach_error := 0.0

var gait := Gait.new()
var terrain := Path.new()
var feet: Array[Foot] = []
var motion: Motion
var turn_rate := 0.0
var pivot := 0.0
var pelvis_offset := 0.0
var pelvis_index := -1
var initialized := false
var prepared := false
var continuous_slope := false
var path_builds := 0
var path_failures := 0


func bind_clip(clip: Animation, samples := 240, tolerance := 0.00005) -> bool:
	var rig := get_skeleton()
	if not rig or tip_names.size() != 2 or knee_directions.size() != 2:
		return false
	reset_state()
	return gait.bake(rig, clip, tip_names, samples, tolerance)


func reset_state() -> void:
	prepared = false
	initialized = false
	pelvis_offset = 0
	feet.clear()
	var rig := get_skeleton()
	if not rig:
		return
	pelvis_index = rig.find_bone(pelvis_bone)
	if pelvis_index < 0 or tip_names.size() != 2 or knee_directions.size() != 2:
		return
	for name_id in tip_names:
		var foot := Foot.new()
		if feet.size() < sole_frames.size():
			var sole := sole_frames[feet.size()]
			if sole.determinant() > 0.00001:
				foot.sole_frame = sole.orthonormalized()
		foot.tip = rig.find_bone(name_id)
		foot.knee = rig.get_bone_parent(foot.tip) if foot.tip >= 0 else -1
		foot.hip = rig.get_bone_parent(foot.knee) if foot.knee >= 0 else -1
		if foot.hip < 0:
			feet.clear()
			return
		feet.append(foot)


func prepare(delta: float, animation_time: float, play_rate: float,
		world_velocity: Vector3, walking: bool, grounded: bool = true,
		yaw_rate: float = 0.0) -> void:
	var rig := get_skeleton()
	if not rig or feet.size() != 2:
		return
	var frame := rig.global_transform
	turn_rate = yaw_rate if is_finite(yaw_rate) else 0.0
	terrain.space = rig.get_world_3d().direct_space_state
	terrain.collision_mask = terrain_mask
	terrain.queries = 0
	var velocity := Path.horizontal(world_velocity)
	if motion:
		motion.rate = maxf(play_rate,0.001)
	for i in 2:
		var f := feet[i]
		f.reference = frame * rig.get_bone_global_pose(f.tip)
		var hip := frame * rig.get_bone_global_pose(f.hip).origin
		var knee := frame * rig.get_bone_global_pose(f.knee).origin
		f.length_sum = hip.distance_to(knee) + knee.distance_to(f.reference.origin)
		var curve := gait.read(i, animation_time, play_rate)
		_update(f, curve, frame, velocity, walking, grounded, delta)
	_update_pelvis(rig, delta, grounded)
	initialized = true
	prepared = true


func _end(f: Foot, frame: Transform3D, velocity: Vector3, curve: Dictionary) -> Dictionary:
	var reference: Vector3 = curve.reference
	var axis := motion_axis.normalized()
	reference += axis * reference.dot(axis) * (stride_scale - 1.0)
	# Limit displacement, not wall-clock seconds: slow playback may need
	# more than 1.5 s to finish the same physical stride.
	var seconds := minf(maxf(0.0, curve.remaining), max_prediction_distance / maxf(velocity.length(),0.0001))
	var offset := frame.basis * reference
	var pos: Vector3
	var basis := f.reference.basis.orthonormalized() * f.sole_frame
	var flat := TwoBone.swing(basis.y,Vector3.UP) * basis
	f.curved = absf(turn_rate) > 0.0001
	if motion:
		var root := motion.forecast(frame,velocity,turn_rate,seconds)
		f.future_root = root.origin
		var forward := maxf(0.0,offset.dot(velocity.normalized()))
		var lead := motion.forecast(frame,velocity,turn_rate,seconds+forward/maxf(velocity.length(),0.001))
		var rotation := lead.basis*frame.basis.inverse()
		pos = lead.origin + rotation*(offset-velocity.normalized()*forward)
		f.landing_heading = rotation*flat
		var hit := terrain.ground(pos)
		return motion.reserve(hit,f.landing_heading,heel_length,toe_length,sole_half_width,terrain)
	var angle := turn_rate * seconds
	var half := 0.5 * angle
	var sinc := sin(half) / half if absf(half) > 0.00001 else 1.0
	# Integrate the rotating velocity about world Y. Rotate the offset too:
	# the feet have different radii on the inner and outer arcs.
	f.future_root = frame.origin + Basis(Vector3.UP,half) * velocity * seconds * sinc
	var delta := Basis(Vector3.UP,angle)
	pos = f.future_root + delta * offset
	# Align the sole with the tangent where it lands. The reference foot
	# is ahead of the root and its tangent differs from the root's heading.
	var tangent := velocity + Vector3.UP.cross(offset) * turn_rate
	var toe_angle := velocity.signed_angle_to(tangent, Vector3.UP) if tangent.length_squared() > 0.0001 else 0.0
	f.landing_heading = delta * Basis(Vector3.UP,clampf(toe_angle,-0.4,0.4)) * flat
	return terrain.ground(pos)


func _plan(f: Foot, end: Dictionary) -> bool:
	if end.is_empty() or f.anchor.is_empty():
		f.path_error = "no landing"
		return false
	if f.path.is_empty() or f.path[-1].distance_to(end.position) > 0.012:
		path_builds += 1
		f.path = terrain.build(f.anchor.position, end.position)
		f.path_error = terrain.reason
	if f.path.size() < 2:
		return false
	f.landing = end
	return true


func _update(f: Foot, curve: Dictionary, frame: Transform3D, velocity: Vector3,
		walking: bool, grounded: bool, dt: float) -> void:
	var pos := f.reference.origin
	var prev_target := f.target
	f.overlay_path.clear()
	var was_predicting := f.predicting
	var was_planted := f.planted
	var valid_curve := not curve.is_empty()
	f.lift = curve.get("lift", 0.0)
	f.remaining = curve.get("remaining", 0.0)
	f.hit = terrain.ground(pos) if grounded else {}
	if not grounded:
		f.last_request = false
		f.planted = false
		f.predicting = false
		f.anchor = {}
		f.landing = {}
		f.path.clear()
		f.weight = move_toward(f.weight, 0, dt * 8.0)
		f.target = f.target.lerp(pos, 1.0 - exp(-14.0 * dt))
		f.handoff = Vector3.ZERO
		f.initialized = false
		return

	var request := predict and valid_curve and walking and velocity.length_squared() > 0.0001
	if not valid_curve or not f.initialized:
		f.planted = not valid_curve or f.lift <= plant_height
	elif f.lift <= plant_height:
		f.planted = true
	elif f.lift > release_height:
		f.planted = false
	if f.planted:
		if not was_planted or f.anchor.is_empty():
			f.anchor = f.landing if was_predicting and not f.landing.is_empty() else f.hit
			var incoming := f.reference.basis.orthonormalized() * f.sole_frame
			f.anchor_heading = f.landing_heading if was_predicting else TwoBone.swing(incoming.y,Vector3.UP) * incoming
		# A stop request may arrive halfway around an arc. While the other
		# foot finishes its swing, keep this anchor fixed through idle.
		if not valid_curve or (not predict and not walking) or f.anchor.is_empty() or f.hit.is_empty():
			f.anchor = f.hit
		f.predicting = false
		f.path.clear()
		f.landing = {}
		f.progress = 0
		f.clearance = 0.0
		f.stop_time = 0
	elif f.predicting and not request:
		# Finish a pending swing to the last safe target before going idle.
		f.stop_time += dt
		if not valid_curve or f.stop_time >= stop_timeout or not predict:
			f.predicting = false
	elif request and (was_planted or f.predicting or not f.last_request):
		f.stop_time = 0
		f.predicting = _plan(f, _end(f, frame, velocity, curve))
		if f.predicting:
			var future_ankle: Vector3 = f.landing.position + f.landing.normal * ankle_height
			f.landing_span = Path.horizontal(future_ankle - f.future_root).length()
		if not f.predicting:
			path_failures += 1

	f.last_request = request
	var surface := f.anchor if f.planted and not f.anchor.is_empty() else f.hit
	if not f.predicting:
		f.path.clear()
		f.landing = {}
	f.valid = f.predicting or not surface.is_empty()
	if not f.valid:
		f.weight = move_toward(f.weight, 0.0, 8.0 * dt)
		f.handoff = Vector3.ZERO
		f.target = pos
		f.initialized = false
		return
	var contact_normal: Vector3
	var point: Vector3
	var blend := 0.0
	if f.predicting:
		f.progress = Path.progress(pos, f.path[0], f.path[-1])
		if motion:
			var needed := motion.height(f,sole_half_width,terrain.max_step)
			f.clearance = needed if was_planted else move_toward(f.clearance,needed,dt*motion.rate*(3.0 if needed>f.clearance else 1.0))
			# Smooth a revised aim when the steering command changes midair.
			# Always catch the actual contact by the end of the swing.
			var weight := 1.0 if not was_predicting else clampf(dt*4.0/maxf(f.remaining,dt),0,1)
			f.follow_position = f.follow_position.lerp(f.landing.position,weight)
			f.follow_heading = f.follow_heading.slerp(f.landing_heading,weight)
			if f.path.size()==2 and velocity.length_squared()>0.0001:
				# Project the authored horizontal travel in an unrolled forward
				# stride. The countdown alone would give a linear foot rhythm.
				var step_length := velocity.length()*gait.clip.length/motion.rate
				var offset: Vector3 = frame*curve.reference-pos
				var ahead := offset.dot(velocity.normalized()) + velocity.length()*f.remaining
				var u := clampf(1.0-ahead/step_length,0,1)
				f.progress = u
				var a: Vector3 = f.anchor.position
				var b := f.follow_position
				var cross_track := Path.horizontal(pos-a.lerp(b,Path.progress(pos,a,b)))
				var arch := smoothstep(0.0,0.45,u)*smoothstep(0.0,0.45,1-u)
				var edge := minf(u,1-u)
				var soften := 0.30
				var ramp := (0.5*edge*edge/soften if edge<soften else edge-0.5*soften)/(1.0-soften)
				var ease := lerpf(u,ramp if u<=0.5 else 1.0-ramp,minf(1,f.clearance/0.13))
				pos = a.lerp(b,ease) + cross_track*arch
				if f.clearance>0.0001:
					f.overlay_path = PackedVector3Array([a,a.lerp(b,0.13)+Vector3.UP*f.clearance,
						a.lerp(b,0.87)+Vector3.UP*f.clearance,b])
		var floor_y := Path.height(f.path, pos)
		if motion and Path.coplanar(f.anchor,f.landing):
			var normal: Vector3 = f.anchor.normal
			floor_y = pos.y-(pos-f.anchor.position).dot(normal)/normal.y
		if motion:
			var under := terrain.ground(pos)
			if not under.is_empty():
				floor_y = maxf(floor_y,under.position.y)
		elif not f.hit.is_empty():
			floor_y = maxf(floor_y, f.hit.position.y)
		point = Vector3(pos.x, floor_y, pos.z)
		# On short approaches, let the foot rise before the toe passes the
		# edge. On departure, keep the heel ahead of the descending ankle.
		if sole_guard and f.path.size() > 2:
			var lead := Path.horizontal(f.path[1] - f.path[0]).length()
			var trail := Path.horizontal(f.path[-2] - f.path[-1]).length()
			if f.path[1].y > f.path[0].y + 0.05 and lead < toe_length:
				var step := Path.horizontal(point - f.path[0])
				var hold := 1.0 - smoothstep(lead * 0.66, lead + 0.16, step.length())
				point -= step * hold
			if f.path[-2].y > f.path[-1].y + 0.05 and trail < heel_length + 0.05:
				var step := Path.horizontal(f.path[-1] - point)
				var hold := 1.0 - smoothstep(trail * 0.6, trail + 0.15, step.length())
				point += step * hold
		contact_normal = f.anchor.normal.slerp(f.landing.normal, f.progress)
		# Preserve the authored lift, roll and non-linear horizontal rhythm.
		# Blend to the correct end of the step on BOTH sides of the swing.
		var near_end := f.progress >= 0.5
		var contact := f.landing if near_end else f.anchor
		blend = 1.0 - smoothstep(plant_height, plant_height + landing_blend, f.lift)
		point = point.lerp(contact.position, blend)
		contact_normal = contact_normal.slerp(contact.normal, blend)
	else:
		point = surface.position
		contact_normal = surface.normal
		blend = 1.0 if f.planted or not walking else 0.0
	var alpha := 1.0 - exp(-24.0 * dt)
	f.normal = f.normal.slerp(contact_normal, alpha) if f.initialized and not f.planted else contact_normal
	f.target = point + f.normal * ankle_height + Vector3.UP * f.lift * (1.0 - blend)
	if f.initialized and was_predicting != f.predicting and not f.planted:
		f.handoff = prev_target - f.target
	if f.planted:
		f.handoff = Vector3.ZERO
	f.target += f.handoff
	f.handoff *= 1.0 - alpha
	var basis := f.reference.basis.orthonormalized() * f.sole_frame
	# Keep authored heading. Only the supported sole fully aligns with the floor.
	var flat := TwoBone.swing(basis.y, Vector3.UP) * basis
	if f.planted or f.predicting:
		var heading := f.anchor_heading
		if f.predicting:
			heading = heading.slerp(f.follow_heading if motion else f.landing_heading,smoothstep(0.0,1.0,f.progress))
		basis = heading * flat.transposed() * basis
		flat = heading
	var aligned := TwoBone.swing(Vector3.UP, f.normal) * flat
	var tilted := TwoBone.swing(Vector3.UP, f.normal) * basis
	f.orientation = tilted.slerp(aligned, blend)
	if motion and f.predicting:
		var u := f.progress
		var falloff := smoothstep(0.055,0.455,sqrt(minf(u,1.0-u)))
		f.target.y += f.clearance * falloff / maxf(0.65,f.normal.y)
	if sole_guard and f.predicting:
		_protect_sole(f)
		if motion:
			motion.protect(f,heel_length,toe_length,sole_half_width,ankle_height,terrain.max_step)
	f.orientation *= f.sole_frame.transposed()
	f.weight = move_toward(f.weight, 1, dt * 12.0) if initialized else 1.0
	f.initialized = true


func _protect_sole(f: Foot) -> void:
	var along := f.orientation * motion_axis.normalized()
	var bottom := f.target - f.orientation.y * ankle_height
	var raise_by := 0.0
	# Explicit front/rear tests supplement the ankle ray, including narrow
	# obstacles between the ankle and toe. No second IK pass is required.
	for dz: float in [-heel_length, -0.5 * heel_length, 0.33 * toe_length, 0.67 * toe_length, toe_length]:
		var p := bottom + along * dz
		var hit := terrain.ground(p)
		if not hit.is_empty():
			raise_by = maxf(raise_by, hit.position.y - p.y)
	if f.curved:
		var across := f.orientation.y.cross(along) * sole_half_width
		for sign_x: float in [-1.0,1.0]:
			for j in 9:
				var dz := lerpf(-heel_length,toe_length,j/8.0)
				var p := bottom + along*dz + across*sign_x
				var hit := terrain.ground(p)
				if not hit.is_empty():
					raise_by = maxf(raise_by,hit.position.y-p.y)
	f.target.y += minf(raise_by, terrain.max_step)


func _update_pelvis(rig: Skeleton3D, dt: float, grounded: bool) -> void:
	var frame := rig.global_transform
	var base := frame.origin.y
	var middle := terrain.ground(frame.origin) if grounded else {}
	var limit := INF
	var low := INF
	var count := 0
	continuous_slope = not middle.is_empty()
	for f in feet:
		if not f.valid or not grounded:
			continuous_slope = false
			continue
		count += 1
		continuous_slope = continuous_slope and Path.coplanar(f.hit, middle)
		var hip := frame * rig.get_bone_global_pose(f.hip).origin
		var horizontal_sq := Path.horizontal(f.target - hip).length_squared()
		var vertical := sqrt(maxf(0, f.length_sum * f.length_sum - horizontal_sq))
		limit = minf(limit, base + f.target.y + vertical - hip.y - 0.014)
		# Begin lowering before downhill contact. A filtered pivot otherwise
		# lags a rapidly falling reach limit in the last frames of the swing.
		if f.predicting and f.landing.position.y < f.anchor.position.y - 0.01:
			var span := f.landing_span
			var available := sqrt(maxf(0, f.length_sum * f.length_sum - span * span))
			var future: float = f.landing.position.y + f.landing.normal.y * ankle_height + available - (hip.y - base) - 0.043
			var anticipate := smoothstep(0.37, 0.87, f.progress)
			limit = minf(limit, lerpf(base + 0.02, future, anticipate))
		low = minf(low, f.target.y - f.normal.y * ankle_height)
	var goal := base
	if count > 0:
		goal = middle.position.y if continuous_slope else low
		goal = minf(goal, limit - (0.028 if motion else 0.0))
	if not initialized:
		pivot = goal
	# Smooth a WORLD support height. Subtract the moving capsule only afterwards.
	pivot = lerpf(pivot, goal, 1.0 - exp(-pivot_response * dt))
	pelvis_offset = clampf(pivot - base, -max_pelvis_offset, max_pelvis_offset)
	pivot = base + pelvis_offset


func _process_modification_with_delta(_dt: float) -> void:
	if not prepared:
		return
	var rig := get_skeleton()
	var frame := rig.global_transform
	var parent := rig.get_bone_parent(pelvis_index)
	var basis := frame.basis
	if parent >= 0:
		basis *= rig.get_bone_global_pose(parent).basis
	var offset := basis.inverse() * (Vector3.UP * pelvis_offset)
	rig.set_bone_pose_position(pelvis_index, rig.get_bone_pose_position(pelvis_index) + offset)
	for i in 2:
		var f := feet[i]
		f.solved = frame * rig.get_bone_global_pose(f.tip).origin
		f.reach_error = 0.0
		if f.weight <= 0.0001 or not f.valid:
			continue
		var a := frame * rig.get_bone_global_pose(f.hip)
		var b := frame * rig.get_bone_global_pose(f.knee)
		var c := frame * rig.get_bone_global_pose(f.tip)
		var solution := TwoBone.solve(a, b, c, f.target, frame.basis * knee_directions[i], f.previous_bend)
		if solution.is_empty():
			continue
		f.previous_bend = TwoBone.project_off(solution[1].origin - a.origin,
			(solution[2].origin - a.origin).normalized()).normalized()
		var parent_id := rig.get_bone_parent(f.hip)
		var base := frame.basis
		if parent_id >= 0:
			base *= rig.get_bone_global_pose(parent_id).basis
		_rotate(rig, f.hip, base, solution[0].basis, f.weight)
		_rotate(rig, f.knee, solution[0].basis, solution[1].basis, f.weight)
		_rotate(rig, f.tip, solution[1].basis, f.orientation, f.weight)
		f.solved = frame * rig.get_bone_global_pose(f.tip).origin
		f.reach_error = f.target.distance_to(f.solved)


static func _rotate(rig: Skeleton3D, bone: int, parent: Basis, desired: Basis, amount: float) -> void:
	var local := parent.orthonormalized().transposed() * desired.orthonormalized()
	var rot := rig.get_bone_pose_rotation(bone).slerp(local.get_rotation_quaternion(), amount)
	rig.set_bone_pose_rotation(bone, rot)
