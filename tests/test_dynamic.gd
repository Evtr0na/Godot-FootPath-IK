extends SceneTree
## Independent geometric checks against the final animated shoe rectangle.
const Scene = preload("res://predictive/dynamic_lab.tscn")
const Corners := [Vector3(-0.114,-0.115,-0.143),Vector3(0.114,-0.115,-0.143),
	Vector3(0.114,-0.115,0.251),Vector3(-0.114,-0.115,0.251)]
var app
var failures := 0
var frames := 0
var cases := 0
var verbose := false
var baseline := false
var brief := false
var events := 0
var stop_test := false


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	verbose = "--detail" in args
	baseline = "--baseline" in args
	stop_test = "--stop" in args
	brief = "--smoke" in args or stop_test
	app = Scene.instantiate()
	app.adaptive = not baseline
	app.gate_mode = -1
	root.add_child(app)
	await physics_frame
	await physics_frame
	print("case angle grade gate rate phase frames overlaps min_gap_mm hit_frames floor_mm slip_mm twist_deg reach_mm dy_mm rejects swings status step_mm spin_deg peak_deg_s")
	var all_grades := "--matrix" in args
	for shift in (3 if all_grades else 1):
		app.course.grade_shift = shift
		await test_batch(all_grades)
	print("Dynamic IK: %d cases, %d frames, %d failed cases" % [cases,frames,failures])
	quit(0 if failures == 0 else 1)

func test_batch(all_grades: bool) -> void:
	var speeds := [1.0,0.5,1.5,0.25] if all_grades else [1.0,0.5,1.5]
	for mirror in [false,true]:
		for reverse in [false,true]:
			app.course.mirror = mirror
			app.course.reverse_grade = reverse
			app.play = false
			app.course.rebuild()
			await physics_frame
			await physics_frame
			for lift in [false,true]:
				app.course.lift_gate = lift
				for rate: float in speeds:
					for phase: float in [0.0,-0.09,0.09]:
						app.rate = rate
						app.course.phase = phase
						for i in 6:
							await exercise(i)
						if brief:
							break
					if brief:
						break
			if brief:
				break
		if brief:
			break


# Clip the world-space sole polygon in the bar's local frame. Even a tiny
# intersection at a corner or between two ray samples counts.
func clip(poly: Array, axis: int, sign_axis: float, bound: float) -> Array:
	if poly.is_empty():
		return []
	var out := []
	var a: Vector3 = poly[-1]
	var da: float = sign_axis*a[axis]-bound
	for b: Vector3 in poly:
		var db: float = sign_axis*b[axis]-bound
		if (da <= 0) != (db <= 0):
			out.append(a.lerp(b,da/(da-db)))
		if db <= 0:
			out.append(b)
		a = b
		da = db
	return out


func exercise(i: int) -> void:
	app.jump_to(i)
	var start_tick: int = app.tick
	await physics_frame
	var c = app.course
	var normal: Vector3 = c.normal(i)
	var zero: Vector3 = c.pose(i,0).origin
	var extent: Vector3 = c.box.shape.size * 0.5
	var last := [Transform3D.IDENTITY,Transform3D.IDENTITY]
	var locked := [false,false]
	var anchors := [Transform3D.IDENTITY,Transform3D.IDENTITY]
	var floor_depth := 0.0
	var min_gap := INF
	var hits := 0
	var overlaps := 0
	var slip := 0.0
	var twist := 0.0
	var reach := 0.0
	var dy := 0.0
	var jump := 0.0
	var spin := 0.0
	var swings := 0
	var n := 0
	var yaw := 0.0
	var rejects: int = app.ik.path_failures
	var moving_frames := 0
	var active := false
	var enabled_during_swing := false
	var grade_verified := true
	var turning_in_swing := false
	var leaving_in_swing := false
	var was_turning := false
	var peak := 0.0
	var stop_requested := false
	var resumed := false
	var idle := 0
	var stale := false
	var gate_at_stop := Vector3.ZERO
	var moved := false
	while app.section == i and n < 860:
		if stop_test:
			if not stop_requested and app.local_d >= 1.42:
				stop_requested = true
				app.toggle_walk()
			if not app.walking:
				if idle == 0:
					gate_at_stop = c.box.global_position
				idle += 1
				if idle == 65:
					moved = gate_at_stop.distance_to(c.box.global_position)>0.10
					resumed = true
					app.toggle_walk()
		var inverse: Transform3D = c.box.global_transform.affine_inverse()
		var gap := INF
		yaw = rad_to_deg(app.bot.rotation.y)
		var rotating: bool = absf(app.yaw_speed)>0.001
		peak = maxf(peak,absf(app.yaw_speed))
		if rotating != was_turning and not (app.ik.feet[0].planted and app.ik.feet[1].planted):
			if rotating:
				turning_in_swing = true
			else:
				leaving_in_swing = true
		was_turning = rotating
		if c.velocity.length() > 0.001:
			moving_frames += 1
			if rotating and (app.ik.feet[0].predicting or app.ik.feet[1].predicting):
				enabled_during_swing = true
		if absf(normal.dot(app.bot.position-zero))>0.001:
			grade_verified = false
		for side in 2:
			var f = app.ik.feet[side]
			var pose: Transform3D = app.actual[f.tip]
			if resumed and f.clearance>0.001:
				stale = true
			if not pose.is_finite() or not f.valid:
				if verbose: print("missing ", i, " ",side, " ", app.local_d," ", f.reference.origin)
				reach = INF
			reach = maxf(reach,pose.origin.distance_to(f.target))
			if n > 0:
				var mag: float = pose.origin.distance_to(last[side].origin)
				jump = maxf(jump,mag)
				spin = maxf(spin,rad_to_deg(pose.basis.z.angle_to(last[side].basis.z)))
				if verbose and events < 120 and (mag>0.13*app.rate or absf(pose.origin.y-last[side].origin.y)>0.08*app.rate):
					events += 1
					print("move ",i," ",side," d%.3f u%.3f lift%.3f c%.3f y%.4f delta " % [app.local_d,f.progress,f.lift,f.clearance,pose.origin.y],pose.origin-last[side].origin)
				dy = maxf(dy,absf(pose.origin.y-last[side].origin.y))
			if f.planted:
				if not locked[side]:
					anchors[side] = pose
				else:
					slip = maxf(slip,pose.origin.distance_to(anchors[side].origin))
					twist = maxf(twist,rad_to_deg(pose.basis.z.angle_to(anchors[side].basis.z)))
			elif locked[side] and f.predicting:
				swings += 1
			last[side] = pose
			locked[side] = f.planted
			var poly := []
			for corner: Vector3 in Corners:
				var p: Vector3 = pose*corner
				floor_depth = maxf(floor_depth,normal.dot(zero-p))
				poly.append(inverse*p)
			for axis in [0,2]:
				poly = clip(poly,axis,1.0,extent[axis])
				poly = clip(poly,axis,-1.0,extent[axis])
			for p: Vector3 in poly:
				gap = minf(gap,p.y-extent.y)
			if verbose and events < 120 and (gap < -0.001 or f.reach_error > 0.001 or (not f.predicting and not f.planted)):
				print("trace %d d%.3f side%d planted%s gap%.4f reach%.4f planned%s err%s" % [i,app.local_d,side,f.planted,gap,f.reach_error,f.predicting,f.path_error])
				events += 1
		if gap < INF and c.exposed > 0.01:
			min_gap = minf(min_gap,gap)
			overlaps += 1
			if gap < -0.001:
				hits += 1
			if absf(app.yaw_speed)>0.001:
				active = true
		n += 1
		await physics_frame
	rejects = app.ik.path_failures - rejects
	var ok: bool = app.tick-start_tick==n+1 and active and turning_in_swing and leaving_in_swing and hits==0 and floor_depth<0.001 and slip<0.001 and twist<0.05 and reach<0.001 and rejects==0 and swings==6 and moving_frames>0
	ok = ok and enabled_during_swing and grade_verified and absf(rad_to_deg(normal.angle_to(Vector3.UP))-absf(c.grade(i)))<0.01
	if stop_test:
		ok = ok and resumed and moved and not stale and idle==65
	ok = ok and absf(wrapf(yaw-c.angle(i),-180,180)) < 0.05
	print("row %d %d %s %.2f %.2f %d %d %.3f %d %.3f %.3f %.4f %.3f %.2f %d %d %s %.2f %.2f %.2f" % [c.angle(i),c.grade(i),"lift" if c.lift_gate else "slide",app.rate,c.phase,n,overlaps,1000*min_gap,hits,1000*floor_depth,1000*slip,twist,1000*reach,1000*dy,rejects,swings,"ok" if ok else "failed",jump*1000,spin,rad_to_deg(peak)])
	cases += 1
	frames += n
	if not ok:
		failures += 1
