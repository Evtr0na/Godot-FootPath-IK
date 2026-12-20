class_name RunningFootIK
extends "res://addons/predictive_ik/predictive_foot_ik.gd"
## Procedural running reference + envelope IK. A contact is stored in the
## supporting body's coordinates, including rotation, until toe-off.
const SPEED := [2.4,3.6,4.8]
const STEP := [0.80,1.00,1.18]
const STANCE := [0.72,0.62,0.52]
const HOP := 0.28
var lane
var speed_index := 1
var step_time := 0.0
var stance := 0.0
var length_m := 0.0
var speed := 0.0
var air := false
var contact_local := [Transform3D.IDENTITY,Transform3D.IDENTITY]
var launch_gap := [0.0,0.0]
var start_relative := [Transform3D.IDENTITY,Transform3D.IDENTITY]
var support: Transform3D
var misses := 0
var clock := 0.0
var heading_offset := 0.0
var hop_remaining := 0.0
var hop_start_yaw := 0.0
var hop_delta := 0.0
var hop_gait := 0.0
var lean := 0.0
var commanded := 1.0
var path_s := 0.0
var base_height := 0.0
var support_id := [-9999,-9999]
var to_query: Transform3D
var from_query: Transform3D


func start(track, index: int) -> void:
	lane = track
	toe_length = 0.251
	speed_index = index
	speed = SPEED[index]
	length_m = STEP[index]
	stance = STANCE[index]
	step_time = length_m/speed
	motion = Motion.new()
	clock = 0.0
	misses = 0
	heading_offset = 0.0
	hop_remaining = 0.0
	lean = 0
	commanded = 1.0
	support_id = [-9999,-9999]
	reset_state()


func reverse_now() -> void:
	# Never rotate a planted ankle through 180 degrees. Capture the two
	# current poses, release the anchors and turn during a short hop.
	var inverse := get_skeleton().global_transform.affine_inverse()
	for i in 2:
		var f := feet[i]
		start_relative[i] = inverse*Transform3D(f.orientation,f.target)
		var start: Transform3D = lane.gate.global_transform.affine_inverse()*Transform3D(f.orientation,f.target)
		var center := start*Vector3(0,-ankle_height,0.5*(toe_length-heel_length))
		var extent := absf(start.basis.x.z)*sole_half_width+absf(start.basis.z.z)*0.5*(toe_length+heel_length)
		launch_gap[i] = signf(center.z)*maxf(0.0,absf(center.z)-extent-lane.gate.shape.size.z*0.5)
		support_id[i] = -9999
	hop_start_yaw = heading_offset
	commanded *= -1
	var target := PI if commanded<0 else 0.0
	hop_delta = wrapf(target-hop_start_yaw,-PI,PI)
	if absf(absf(hop_delta)-PI)<0.0001:
		hop_delta = PI if commanded<0 else -PI
	hop_gait = clock
	hop_remaining = HOP


func _ground(p: Vector3) -> Dictionary:
	var hit := terrain.ground(to_query*p,1)
	if hit.is_empty() or hit.collider != lane.deck:
		misses += 1
		return {}
	hit.position = from_query*hit.position
	hit.normal = (from_query.basis*hit.normal).normalized()
	return hit


# Query the predicted support patch in the deck's current pose. The next
# tick remaps the *same local patch* using the new transform of the deck.
func _patch(i: int,s: float) -> Transform3D:
	var side := (2*i-1)*0.173*commanded
	var position: Vector3 = support*lane.edge(s,side)
	var forward: Basis = support.basis*lane.pose(s).basis
	if commanded<0:
		forward *= Basis(Vector3.UP,PI)
	var hit := _ground(position)
	if hit.is_empty():
		return Transform3D(forward,position)
	var aligned: Basis = TwoBone.swing(Vector3.UP,hit.normal)*forward
	# Keep heels and toes out of the complete lateral sweep of a rail.
	var inverse: Transform3D = lane.gate.global_transform.affine_inverse()
	var local: Vector3 = inverse*hit.position
	var shoe := inverse.basis*aligned
	if absf(local.z)<0.52 and absf(local.x)<1.15 and absf(shoe.z.z)>0.68:
		var sign_z := 1.0 if local.z>0 else -1.0
		var end := heel_length if sign_z*shoe.z.z>0 else toe_length
		var margin: float = lane.gate.shape.size.z*0.5+absf(shoe.x.z)*sole_half_width+absf(shoe.z.z)*end+0.103
		if absf(local.z)<margin:
			var move := aligned.z*((sign_z*margin-local.z)/shoe.z.z)
			var safer := _ground(hit.position+move)
			if not safer.is_empty() and Path.coplanar(hit,safer):
				hit = safer
	return Transform3D(aligned,hit.position)


func _pose_body(rig: Skeleton3D,phase: float,dt: float,hop: float) -> void:
	var beat := PI*phase
	var step := fposmod(phase,1.0)
	var compress := sin(PI*minf(step/stance,1.0))
	var flight := clampf((step-stance)/(1.0-stance),0,1)
	var time := (1.0-stance)*step_time
	# Spring compression on the stance leg, then a ballistic free-flight arc.
	base_height = 0.937 - 0.059*compress + 4.905*time*time*flight*(1.0-flight)
	if hop_remaining>0:
		base_height = lerpf(base_height,0.924,sin(PI*hop))+4.905*HOP*HOP*hop*(1.0-hop)
	var turning: float = lane.k if path_s>lane.ENTRY and path_s<lane.EXIT else 0.0
	var goal := clampf(0.51*atan2(speed*speed*turning*commanded,9.81),-0.30,0.30)
	lean = lerpf(lean,goal,1-exp(-12.0*dt))
	rig.reset_bone_poses()
	rig.set_bone_pose_position(pelvis_index,Vector3(0.028*sin(beat-0.35),base_height,0))
	rig.set_bone_pose_rotation(pelvis_index,Quaternion(Vector3.UP,0.125*cos(beat)))
	var chest := Basis(Vector3.UP,-0.30*cos(beat-0.3))*Basis(Vector3.BACK,-lean)*Basis(Vector3.RIGHT,0.17+speed*0.018)
	rig.set_bone_pose_rotation(rig.find_bone("chest"),chest.get_rotation_quaternion())
	rig.set_bone_pose_rotation(rig.find_bone("head"),(Basis(Vector3.UP,0.12*cos(beat)+0.36*lean)*Basis(Vector3.RIGHT,-0.17)).get_rotation_quaternion())
	for i in 2:
		var side := float(i*2-1)
		var suffix := "_R" if i==0 else "_L"
		var wave := side*cos(beat-0.21)
		var upper := rig.find_bone("arm"+suffix)
		var lower := rig.find_bone("elbow"+suffix)
		var hand := rig.find_bone("hand"+suffix)
		var arc := (0.72+speed*0.043)*wave-0.12
		var b := Vector3(side*0.18,-cos(arc),sin(arc))
		var c := Vector3(-side*0.26,sin(arc+0.22),cos(arc+0.22))
		var first := TwoBone.swing(rig.get_bone_rest(lower).origin,b)
		var second := TwoBone.swing(rig.get_bone_rest(hand).origin,c)
		rig.set_bone_pose_rotation(upper,first.get_rotation_quaternion())
		rig.set_bone_pose_rotation(lower,(first.inverse()*second).get_rotation_quaternion())
		rig.set_bone_pose_rotation(hand,(second.inverse()*Basis(Vector3.RIGHT,0.3-arc)).get_rotation_quaternion())


func _foot(i: int, rig: Skeleton3D, hop: float) -> void:
	var f := feet[i]
	var part := fposmod(clock-i,2.0)
	var stride_no := floori((clock-i)/2.0)
	var q := clampf((part-stance)/(2.0-stance),0,1)
	var planted := part<stance and hop_remaining<=0.0
	var center := length_m*stance*0.5
	var past := path_s+commanded*(center-part*length_m)
	var future := past+commanded*2.0*length_m
	var previous_contact := f.planted
	if stride_no!=support_id[i] or not initialized:
		var patch := _patch(i,past)
		contact_local[i] = support.affine_inverse()*patch
		support_id[i] = stride_no
	var a: Transform3D = support*contact_local[i]
	var b := _patch(i,future) if not planted else a
	f.anchor = {"position":a.origin,"normal":a.basis.y}
	f.anchor_heading = TwoBone.swing(a.basis.y,Vector3.UP)*a.basis
	f.planted = planted
	f.predicting = not planted
	f.normal = a.basis.y
	f.weight = 1.0
	f.valid = true
	f.path.clear()
	f.progress = smoothstep(0.0,1.0,q)
	f.remaining = (2.0-part)*step_time
	f.lift = 0.0
	f.clearance = 0.0
	f.landing = {}
	var floor_point := a.origin
	f.orientation = a.basis
	if not planted:
		f.landing = {"position":b.origin,"normal":b.basis.y}
		f.clearance = motion.height(f,sole_half_width,terrain.max_step)
		var u := lerpf(f.progress,smoothstep(0.052,0.948,q),smoothstep(0.0,0.07,f.clearance))
		var arch := sin(PI*q)
		# A running foot trails during recovery and folds under the pelvis.
		# Follow the bend laterally without cutting across the inside lane.
		var mid := a.origin.lerp(b.origin,u)
		var nominal: Vector3 = support*lane.edge(lerpf(past,future,u),(2*i-1)*commanded*(0.173+0.026*arch))
		var axis := (b.origin-a.origin).normalized()
		var curve := TwoBone.project_off(nominal-mid,axis)
		floor_point = mid+curve*(4.0*u*(1.0-u))
		f.normal = a.basis.y.slerp(b.basis.y,u)
		var roll := (0.62*sin(TAU*q)+0.25*arch)*arch
		f.orientation = a.basis.slerp(b.basis,u)*Basis(Vector3.RIGHT,roll)
		f.lift = (0.267+0.026*speed_index)*pow(maxf(arch,0),1.58)*(1.0+0.43*cos(PI*q))
		var envelope := smoothstep(0,0.215,minf(q,1.0-q))
		f.lift += f.clearance*envelope
		if f.clearance>0:
			var up := f.normal*f.clearance
			f.path = PackedVector3Array([a.origin,a.origin.lerp(b.origin,0.18)+up,a.origin.lerp(b.origin,0.82)+up,b.origin])
		else:
			f.path = PackedVector3Array([a.origin,b.origin])
		if previous_contact:
			path_builds += 1
	f.target = floor_point + f.normal*f.lift+f.orientation.y*ankle_height
	if hop_remaining>0:
		var from: Transform3D = rig.global_transform*start_relative[i]
		var t := smoothstep(0.0,1.0,hop)
		f.target = from.origin.lerp(f.target,t)
		f.orientation = from.basis.slerp(f.orientation,t)
		f.target.y += 0.19*sin(PI*hop)
		f.planted = false
		f.predicting = false
		f.path.clear()
		f.anchor = {}
		f.landing = {}
		support_id[i] = -9999
	if not f.planted:
		# Analytic projection of the entire rigid outsole onto the local
		# support plane, including the pitch of the recovering foot.
		var p: Vector3 = f.target-f.orientation.y*ankle_height
		var clearance := f.normal.dot(p-a.origin)
		var edge := absf(f.normal.dot(f.orientation.x))*sole_half_width
		var toe := f.normal.dot(f.orientation.z)
		edge += maxf(-toe*toe_length,toe*heel_length)
		f.target += f.normal*maxf(0,edge-clearance)
		_bar_guard(f,launch_gap[i])
	f.hit = _ground(f.target)
	f.initialized = true


# Compute the oriented footprint in the rail frame. Begin the correction
# outside the bar, and let the shoe rise before the last few cm of travel.
func _bar_guard(f: Foot,departure: float) -> void:
	var box: Transform3D = lane.gate.global_transform
	var half: Vector3 = lane.gate.shape.size*0.5
	var local := box.affine_inverse()*Transform3D(f.orientation,f.target)
	var center := local*Vector3(0,-ankle_height,0.5*(toe_length-heel_length))
	var radius := local.basis.x.abs()*sole_half_width + local.basis.z.abs()*(0.5*(toe_length+heel_length))
	var distance := maxf(absf(center.z)-radius.z-half.z,absf(center.x)-radius.x-half.x)
	var needed := half.y+radius.y+0.016-center.y
	if needed<=0 or distance>0.095:
		return
	# When reversing from beside the bar, let the shoe rise before
	# carrying it backwards through the rail. The root may already be
	# running the other way. Do not drag an airborne foot to the near side.
	if hop_remaining>0 and absf(departure)>0.075 and absf(departure)<0.52 and departure*center.z>0:
		var hold := 1.0-smoothstep(0.036,0.083,HOP-hop_remaining)
		var offset := clampf(0.068-distance,0.0,0.098)*smoothstep(0.0,0.075,needed)*hold
		f.target += box.basis.z*signf(departure)*offset
		distance += offset
	var blend := 1.0-smoothstep(0.0,0.095,distance)
	f.target += box.basis.y*needed*blend


func run_tick(s: float,dt: float) -> void:
	var rig := get_skeleton()
	support = lane.deck.global_transform
	# AnimatableBody3D can expose its newly commanded transform while
	# direct_space_state still queries the preceding physics pose.
	var physical: Transform3D = PhysicsServer3D.body_get_state(lane.deck.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM)
	to_query = physical*support.affine_inverse()
	from_query = to_query.affine_inverse()
	terrain.space = rig.get_world_3d().direct_space_state
	terrain.collision_mask = 1
	terrain.queries = 0
	motion.begin_frame()
	motion.track(lane.gate,lane.bar_speed,0.32)
	path_s = s
	var hop := 0.0
	if hop_remaining>0:
		hop_remaining = maxf(0,hop_remaining-dt)
		hop = 1.0-hop_remaining/HOP
		heading_offset = hop_start_yaw+hop_delta*smoothstep(0.0,1.0,hop)
		clock = -hop_remaining/step_time
	else:
		clock += dt/step_time
	var frame: Transform3D = support*lane.pose(s)
	frame.basis *= Basis(Vector3.UP,heading_offset)
	rig.global_transform = frame
	var phase := clock
	if hop_remaining>0:
		phase = lerpf(hop_gait,roundf(hop_gait/2.0)*2.0,smoothstep(0,1,hop))
	_pose_body(rig,phase,dt,hop)
	var limit := 0.0
	for i in 2:
		_foot(i,rig,hop)
		var f := feet[i]
		var hip := frame*rig.get_bone_global_pose(f.hip).origin
		var length := rig.get_bone_rest(f.knee).origin.length()+rig.get_bone_rest(f.tip).origin.length()
		var span := Path.horizontal(f.target-hip).length_squared()
		var vertical := sqrt(maxf(0,length*length-span))
		limit = minf(limit,f.target.y+vertical-hip.y-0.008)
	air = not feet[0].planted and not feet[1].planted
	# Lower immediately if necessary for reach. Rise more gradually as the
	# support leg unloads; never stretch either of the rigid leg links.
	pelvis_offset = minf(limit,move_toward(pelvis_offset,0,dt*1.15)) if initialized else limit
	pivot = frame.origin.y+pelvis_offset
	initialized = true
	prepared = true
	rig.advance(dt if dt>0.0 else 1.0/60)
