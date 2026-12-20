extends SceneTree
## godot --headless --fixed-fps 60 --script res://tests/test_predictive.gd
## Validate the poses that Skeleton3D actually emits, not just planned points.
const Lab = preload("res://predictive/lab.tscn")
const Path = preload("res://addons/predictive_ik/foot_path.gd")
const Gait = preload("res://addons/predictive_ik/gait.gd")
const TOL := 0.0001
var app
var failures := 0
var checks := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		if failures < 12:
			push_error(message + " at d=%.4f" % app.distance)
		failures += 1


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	app = Lab.instantiate()
	root.add_child(app)
	await physics_frame
	await physics_frame
	test_curves()
	test_path()
	for rate: float in [1.0, 0.5, 1.5, 0.25]:
		await traverse(rate)
	await test_states()
	print("PredictiveFootIK: %d checks, %d failures." % [checks, failures])
	quit(0 if failures == 0 else 1)


func test_curves() -> void:
	var gait = app.ik.gait
	check(gait.feet[0].events == PackedInt32Array([0]), "right touchdown")
	check(gait.feet[1].events == PackedInt32Array([120]), "left touchdown")
	for i in 2:
		var t: float = gait.clip.length * (0.8 - 0.5*i)
		var x: Dictionary = gait.read(i, t, 1.0)
		var y: Dictionary = gait.read(i, t, 0.5)
		check(absf(x.remaining * 2 - y.remaining) < TOL, "play rate")
		check(absf(x.reference.z - 0.336) < TOL and x.lift > 0.1, "reference phase")
		check(gait.read(i, t, 0.0).is_empty(), "zero rate")
		check(absf(gait.read(i, t+gait.clip.length, 1.0).remaining - x.remaining) < TOL, "loop")
	var invalid := Gait.new()
	check(not invalid.bake(app.bot, Animation.new(), ["foot_R","foot_L"]), "no contact events")
	check(invalid.read(0,0,1).is_empty(), "invalid clip data")


func test_path() -> void:
	var path = app.ik.terrain
	var a := Vector3(0,0,0.30)
	var b := Vector3(0,0,1.50)
	var points: PackedVector3Array = path.build(a,b)
	check(points.size() == 4, "two-ended clearance path")
	check(Path.height(points, Vector3(0,0,0.9)) >= 0.184, "obstacle height")
	check(Path.height(points, Vector3(0,0,0.7)) > 0.12, "early lift")
	check(path.build(a,a).is_empty(), "zero-length path")
	check(path.build(a,b + Vector3.UP * 3).is_empty(), "unreachable landing")
	var s: Vector3 = path.ground(Vector3(0,0,12.6)).position
	var e: Vector3 = path.ground(Vector3(0,0.8,15.0)).position
	check(absf(e.y-s.y) > path.max_step and path.build(s,e).size() == 2, "walkable long slope")
	check(path.build(Vector3(0,0,3),Vector3(0,0.75,7)).is_empty(), "reject tall staircase")
	check(path.ground(Vector3(5,0,0)).is_empty(), "no ground")
	path.max_step = 0.1
	check(path.build(a,b).is_empty(), "too tall, no partial output")
	path.max_step = 0.38


func traverse(rate: float) -> void:
	app.rate = rate
	app.jump_to(0)
	var start_builds: int = app.ik.path_builds
	var start_fails: int = app.ik.path_failures
	var last := [Vector3.ZERO, Vector3.ZERO]
	var locks := [false,false]
	var worst_lock := 0.0
	var worst_reach := 0.0
	var max_drop := 0.0
	var worst_penetration := 0.0
	var max_length_error := 0.0
	var landed := 0
	var readback := 0
	var rays := 0
	var peak_rays := 0
	var sample_count := 0
	var was_predicting := [false,false]
	var prev_pivot := 0.0
	var zones := {}
	var crossed := 0
	var frame_count := 0
	await physics_frame
	while app.distance < 23.23 and frame_count < 5500:
		frame_count += 1
		zones[app.section] = true
		var ik = app.ik
		rays += ik.terrain.queries
		peak_rays = maxi(peak_rays, ik.terrain.queries)
		max_drop = maxf(max_drop, absf(ik.pivot-prev_pivot))
		prev_pivot = ik.pivot
		for i in 2:
			var foot = ik.feet[i]
			var pose: Transform3D = app.actual[foot.tip]
			var a: Vector3 = app.actual[foot.hip].origin
			var b: Vector3 = app.actual[foot.knee].origin
			var c := pose.origin
			check(pose.is_finite() and foot.valid, "invalid foot")
			check(c.distance_to(foot.solved) < TOL, "actual pose differs from solved pose")
			readback += 1
			var length_error: float = absf(a.distance_to(b) - app.bot.get_bone_rest(foot.knee).origin.length())
			max_length_error = maxf(max_length_error,maxf(length_error,
				absf(b.distance_to(c) - app.bot.get_bone_rest(foot.tip).origin.length())))
			worst_reach = maxf(worst_reach,foot.reach_error)
			if foot.predicting:
				check(not foot.planted and foot.path.size() >= 2, "missing swing path")
				check(foot.path[0].distance_to(foot.anchor.position) < TOL, "wrong lift-off point")
				check(foot.path[-1].distance_to(foot.landing.position) < 0.0121, "stale end")
				var u := -1.0
				for point in foot.path:
					var next := Path.progress(point,foot.path[0],foot.path[-1])
					check(next > u, "non-monotonic path")
					u = next
				var dz: float = foot.landing.position.z + 0.045
				check(absf(dz - snappedf(dz,0.6)) < 0.0002, "predicted landing drift")
				if app.distance < 3.5 and foot.path.size() == 4 and not was_predicting[i]:
					crossed += 1
			if foot.planted:
				if was_predicting[i]:
					landed += 1
				if locks[i]:
					worst_lock = maxf(worst_lock,last[i].distance_to(c))
				check(pose.basis.y.dot(foot.anchor.normal) > 0.9999, "sole misalignment")
			last[i] = c
			locks[i] = foot.planted
			was_predicting[i] = foot.predicting
			# Independent probes along the underside of the visual foot.
			for dz: float in [-0.14,-0.09,0.0,0.06,0.12,0.18,0.248]:
				var point := pose * Vector3(0,-0.115,dz)
				var hit: Dictionary = ik.terrain.ground(point)
				if not hit.is_empty():
					worst_penetration = maxf(worst_penetration,hit.position.y - point.y)
					sample_count += 1
		await physics_frame
	var built: int = app.ik.path_builds - start_builds
	var rejected: int = app.ik.path_failures - start_fails
	print("rate %.2fx | frames %d | poses %d | probes %d | paths %d | rejected %d | landings %d | hurdles %d" % [
		rate,frame_count,readback,sample_count,built,rejected,landed,crossed])
	print("peak mm: slide %.4f, penetration %.4f, bone length %.4f, reach %.4f, pivot per frame %.2f | rays avg %.2f peak %d" % [
		1000*worst_lock,1000*worst_penetration,1000*max_length_error,1000*worst_reach,1000*max_drop,float(rays)/frame_count,peak_rays])
	check(zones.size() == 6 and landed >= 38 and crossed == 4, "incomplete route")
	check(rejected == 0, "rejected planned step")
	check(worst_lock < 0.001, "support sliding")
	check(worst_penetration < 0.001, "sole penetration")
	check(max_length_error < 0.0001, "stretch")
	check(worst_reach < 0.001, "unreachable step")
	check(max_drop < 0.05, "pivot discontinuity")


func test_states() -> void:
	app.rate = 1.0
	app.jump_to(0)
	for i in 17:
		await physics_frame
	check(app.ik.feet[1].predicting, "swing before stopping")
	app.toggle_walk()
	await physics_frame
	check(app.ik.feet[1].predicting and app.stopping, "pending stop")
	for i in 45:
		await physics_frame
	check(not app.walking and app.ik.feet[0].planted and app.ik.feet[1].planted, "idle")
	var d: float = app.distance
	for i in 5:
		await physics_frame
	check(d == app.distance, "idle movement")
	app.toggle_walk()
	for i in 12:
		await physics_frame
	check(app.walking and app.ik.feet[0].predicting, "restart")
	app.set_mode(1)
	await physics_frame
	check(not app.ik.feet[0].predicting, "ground fallback")
	app.set_mode(2)
	await physics_frame
	for f in app.ik.feet:
		check(f.reference.origin.distance_to(app.actual[f.tip].origin) < TOL, "FK bypass")
	app.set_mode(0)
	app.jump_to(0)
	app.ik.terrain.max_step = 0.09
	# The first (left) step ends BEFORE the barrier. It is the next
	# right swing that must reject the 18.5 cm obstacle.
	var previous_fails: int = app.ik.path_failures
	for i in 49:
		await physics_frame
	var right = app.ik.feet[0]
	check(app.ik.path_failures == previous_fails+1 and right.path_error == "invalid top", "path rejection")
	check(not right.predicting and right.valid, "failed path fallback")
	check(right.path.is_empty() and right.landing.is_empty(), "stale failure")
	app.ik.terrain.max_step = 0.38
	app.manual = true
	for i in 12:
		app.ik.prepare(1.0/60,0,1,Vector3.ZERO,false,false)
		app.bot.advance(1.0/60)
		await physics_frame
	check(app.ik.feet[1].weight == 0.0 and app.ik.feet[1].anchor.is_empty(), "air fade")
