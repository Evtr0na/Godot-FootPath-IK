extends SceneTree
## Read both final feet from skeleton_updated. The expected landing comes from
## the controller's future pose, which is NOT accessible to the predictor.
const Scene = preload("res://predictive/turn_lab.tscn")
const Track = preload("res://predictive/turn_course.gd")
var app
var failures := 0
var verbose_frames := false
var samples := 0
var max_report := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	if not ok:
		if failures < 6:
			print("FAIL d=%.4f %s" % [app.distance,label])
		failures += 1


func run() -> void:
	app = Scene.instantiate()
	root.add_child(app)
	verbose_frames = "--detail" in OS.get_cmdline_user_args()
	await physics_frame
	await physics_frame
	for rate: float in [1.0,0.5,1.5,0.25]:
		await traverse(rate)
		if verbose_frames:
			break
	await stop_on_bends()
	print("Total shoe probes: %d, failures: %d" % [samples,failures])
	quit(0 if failures == 0 else 1)


func stop_on_bends() -> void:
	app.rate = 1.0
	var drift := 0.0
	var miss := 0.0
	for section in 6:
		app.jump_to(section)
		# At 0.89 m the right foot is swinging across the first edge.
		for frame in 50:
			await physics_frame
		var swing = app.ik.feet[0]
		var support = app.ik.feet[1]
		check(swing.predicting and support.planted, "turn before stop")
		if not swing.predicting:
			continue
		var fixed: Transform3D = app.actual[support.tip]
		var target: Vector3 = swing.landing.position
		app.toggle_walk()
		for frame in 44:
			await physics_frame
			var stance: Transform3D = app.actual[support.tip]
			drift = maxf(drift,stance.origin.distance_to(fixed.origin))
			check(stance.basis.z.angle_to(fixed.basis.z) < deg_to_rad(0.05), "turn during stop")
			if swing.planted:
				var contact: Vector3 = app.actual[swing.tip] * Vector3(0,-0.115,0)
				miss = maxf(miss,contact.distance_to(target))
		check(not app.walking and swing.planted and support.planted and app.yaw_speed == 0, "turn stop")
		app.toggle_walk()
		for frame in 12:
			await physics_frame
		check(app.walking and support.predicting and swing.planted, "turn restart")
	print("Stop/restart at 1x: 6 sections, support drift %.4f mm, landing error %.4f mm" % [drift*1000,miss*1000])
	check(drift < 0.001 and miss < 0.001, "foot displacement on stop")


func traverse(rate: float) -> void:
	app.rate = rate
	app.jump_to(0)
	await physics_frame
	var rows := []
	for i in 6:
		rows.append({"steps":0,"slip":0.0,"twist":0.0,"early":0.0,"land":0.0,"depth":0.0,
			"reach":0.0,"bad_frames":0,"heights":0,"first_y":-INF,"turn":0.0,"frames":0,
			"hurdles":{},"clearance":INF,"levels":{}})
	# Independent top-down probes cover both collision layers even if the
	# modifier is configured incorrectly or skips an obstacle.
	var space: PhysicsDirectSpaceState3D = app.get_world_3d().direct_space_state
	var probe := PhysicsRayQueryParameters3D.create(Vector3.UP*3,Vector3.DOWN,3)
	var initial_failures: int = app.ik.path_failures
	var initial_builds: int = app.ik.path_builds
	var fixed := [Transform3D.IDENTITY,Transform3D.IDENTITY]
	var supporting := [false,false]
	var in_swing := [false,false]
	var expected := [Vector3.ZERO,Vector3.ZERO]
	var last_d := -1.0
	var prev_yaw: float = app.bot.rotation.y
	var frames := 0
	while app.distance >= last_d and frames < 5100:
		last_d = app.distance
		frames += 1
		var section: int = app.section
		var r: Dictionary = rows[section]
		r.frames += 1
		r.turn += rad_to_deg(wrapf(app.bot.rotation.y - prev_yaw,-PI,PI))
		prev_yaw = app.bot.rotation.y
		if r.first_y == -INF:
			r.first_y = app.bot.position.y
		r.heights = app.bot.position.y - r.first_y
		r.levels[roundi(app.bot.position.y*1000.0)] = true
		var deepest := 0.0
		for i in 2:
			var f = app.ik.feet[i]
			var ankle: Transform3D = app.actual[f.tip]
			check(ankle.is_finite() and f.valid, "invalid pose")
			check(ankle.origin.distance_to(f.solved) < 0.0001, "solver did not reach skeleton")
			r.reach = maxf(r.reach,ankle.origin.distance_to(f.target))
			if f.predicting and not in_swing[i]:
				var next_step := (floorf(app.distance / 0.6) + 1.0)*0.6
				var fk_at_contact := Vector3(-0.173 if i == 0 else 0.173,0,0.336)
				var ideal := Track.pose(next_step) * fk_at_contact
				var surface: Dictionary = app.ik.terrain.ground(ideal+Vector3.UP*app.bot.position.y)
				check(not surface.is_empty(), "no future surface")
				if not surface.is_empty():
					expected[i] = surface.position
					r.early = maxf(r.early, f.landing.position.distance_to(surface.position))
				r.steps += 1
			if f.planted:
				if not supporting[i]:
					fixed[i] = ankle
					if in_swing[i]:
						var contact := ankle * Vector3(0,-0.115,0)
						r.land = maxf(r.land,contact.distance_to(expected[i]))
				else:
					var origin: Transform3D = fixed[i]
					r.slip = maxf(r.slip,origin.origin.distance_to(ankle.origin))
					r.twist = maxf(r.twist,rad_to_deg(origin.basis.z.angle_to(ankle.basis.z)))
			in_swing[i] = f.predicting
			supporting[i] = f.planted
			var worst := Vector3.ZERO
			var depth := 0.0
			for x: float in [-0.11,0.0,0.11]:
				for z: float in [-0.14,-0.095,-0.045,0,0.05,0.10,0.15,0.20,0.248]:
					var p := ankle * Vector3(x,-0.115,z)
					probe.from = Vector3(p.x,3.0,p.z)
					probe.to = Vector3(p.x,-0.5,p.z)
					var g := space.intersect_ray(probe)
					samples += 1
					check(not g.is_empty(), "missing surface below sole")
					if not g.is_empty() and g.collider.collision_layer == 2:
						r.hurdles[g.rid] = true
						r.clearance = minf(r.clearance,p.y-g.position.y)
					if not g.is_empty() and g.position.y - p.y > depth:
						depth = g.position.y - p.y
						worst = Vector3(x,depth,z)
			deepest = maxf(deepest,depth)
			if verbose_frames and (depth > 0.001 or f.reach_error > 0.001) and max_report < 120:
				print("%.4f foot%d planted=%s toe=%s reach=%.4f prog=%.3f path=%d" % [app.distance,i,f.planted,worst,f.reach_error,f.progress,f.path.size()])
				max_report += 1
		if deepest > 0.001:
			r.bad_frames += 1
		r.depth = maxf(r.depth,deepest)
		await physics_frame
	var failed: int = app.ik.path_failures - initial_failures
	print("speed %.2f frames %d paths %d failed %d" % [rate,frames,app.ik.path_builds-initial_builds,failed])
	print("case yaw_deg rise_m steps launch_mm land_mm slide_mm twist_deg depth_mm reach_mm bad_frames")
	for j in 6:
		var r: Dictionary = rows[j]
		print("%s %+.2f %+.3f %d %.4f %.4f %.4f %.5f %.4f %.4f %d" % [Track.LABELS[j],r.turn,r.heights,r.steps,1000*r.early,1000*r.land,1000*r.slip,r.twist,1000*r.depth,1000*r.reach,r.bad_frames])
		check(absf(r.turn - (90 if j%2==0 else -90)) < 1.6, "turn angle")
		check(absf(r.heights - [0.0,0.0,0.6,0.6,-0.6,-0.6][j]) < 0.001, "step height")
		if j < 2:
			check(r.hurdles.size() == 2, "did not cross both obstacles")
		else:
			check(r.levels.size() == 5, "did not traverse all four steps")
		check(r.steps == 6, "six swings")
		check(r.early < 0.001 and r.land < 0.001, "foot placement")
		check(r.slip < 0.001 and r.twist < 0.05, "contact lock")
		check(r.depth < 0.001 and r.reach < 0.001, "clearance and reach")
	check(failed == 0, "planning failure")
	print("Min sole height above hurdles (mm): left %.3f, right %.3f" % [1000*rows[0].clearance,1000*rows[1].clearance])
