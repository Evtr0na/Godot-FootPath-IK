extends SceneTree
## Sample actual bone poses after the engine has applied modifier influences.
const Scene = preload("res://demo/main.tscn")
var errors := 0
var frames := 0
var full := 0
var free := 0
var limits := 0
var worst_reach := 0.0
var worst_length := 0.0
var worst_contact := 0.0


func _initialize() -> void:
	call_deferred("run")


func check(test: bool, what: String) -> void:
	if not test:
		if errors < 8:
			push_error(what)
		errors += 1


func run() -> void:
	var app = Scene.instantiate()
	root.add_child(app)
	app.paused = true
	await process_frame
	await process_frame
	for shape in 3:
		app.stage.set_shape(shape, 0.26)
		for frame in 144:
			app.t = frame / 20.0
			await process_frame
			frames += 1
			for ik in app.bot.hands + app.bot.feet:
				var tip: int = app.bot.joints[ik.end_bone]
				var c: Vector3 = app.pose_points[ik.end_bone]
				var b: Vector3 = app.pose_points[app.bot.get_bone_name(tip - 1)]
				var a: Vector3 = app.pose_points[app.bot.get_bone_name(tip - 2)]
				var l1: float = app.bot.get_bone_rest(tip - 1).origin.length()
				var l2: float = app.bot.get_bone_rest(tip).origin.length()
				worst_length = maxf(worst_length, maxf(absf(a.distance_to(b) - l1), absf(b.distance_to(c) - l2)))
				check(c.is_finite() and b.is_finite() and a.is_finite(), "Invalid pose")
				check(c.distance_to(ik.solved_position) < 0.00005, "Readback")
				if ik.weight > 0.99999:
					var reach: float = a.distance_to(ik.target_position) - l1 - l2
					if reach > 0.0:
						limits += 1
						worst_reach = maxf(worst_reach, reach)
					else:
						var surface = ik.source.sample(c)
						worst_contact = maxf(worst_contact, absf(surface.distance - ik.probe_radius))
						full += 1
				if ik.weight == 0:
					check(c.distance_to(ik.fk_position) < 0.00002, "Incomplete release")
					free += 1
	check(full > 700 and free > 0, "Expected contact and release")
	check(worst_length < 0.0001, "Bone stretch")
	check(worst_contact < 0.0002, "Contact drift")
	app.set_ik(false)
	await process_frame
	for ik in app.bot.hands + app.bot.feet:
		check(app.pose_points[ik.end_bone].distance_to(ik.fk_position) < 0.00002, "Bypass mismatch")
	print("%d frames / %d contacts / %d releases / %d reach limits, max %.6f m" % [
		frames, full, free, limits, worst_reach])
	print("Max length error %.8f m, max full contact surface error %.8f m, %d failures" % [
		worst_length, worst_contact, errors])
	quit(0 if errors == 0 else 1)
