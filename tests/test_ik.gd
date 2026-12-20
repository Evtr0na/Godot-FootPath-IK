extends SceneTree

const Envelope = preload("res://addons/envelope_ik/envelope_3d.gd")
const IK = preload("res://addons/envelope_ik/envelope_ik_3d.gd")
const Geometry = preload("res://addons/envelope_ik/two_bone.gd")
var failures := 0
var checks := 0
var pose: Array[Transform3D] = []
var peak_error := 0.0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 12:
			push_error(message)


func run() -> void:
	test_geometry()
	test_surfaces()
	await test_modifier()
	print("%d checks, %d failed. Peak endpoint error against reachable projection: %.8f m" % [
		checks, failures, peak_error])
	quit(0 if failures == 0 else 1)


func test_geometry() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 407
	for i in 1000:
		var a := Transform3D(Basis.IDENTITY, Vector3(0.2, -0.45, 0.85))
		var b := a.translated(Vector3.RIGHT * rng.randf_range(0.1, 1.0))
		var c := b.translated(Vector3.RIGHT * rng.randf_range(0.1, 1.0))
		var goal := Vector3(rng.randf_range(-1, 1), rng.randf(), rng.randf_range(-1, 1))
		if i % 20 == 0:
			goal = a.origin
		if i % 20 == 1:
			goal = a.origin - Vector3.RIGHT * 5.0
		var sol := Geometry.solve(a, b, c, goal, Vector3.RIGHT)
		var x := b.origin.distance_to(a.origin)
		var y := c.origin.distance_to(b.origin)
		var dist := clampf(goal.distance_to(a.origin), absf(x - y), x + y)
		var error := absf(sol[2].origin.distance_to(a.origin) - dist)
		peak_error = maxf(error, peak_error)
		check(error < 0.00003, "Reach projection")
		check((sol[0] * (b.origin - a.origin)).distance_to(sol[1].origin) < 0.00004,
			"Upper rotation changed length or direction")
		check((sol[1] * (c.origin - b.origin)).distance_to(sol[2].origin) < 0.00004,
			"Lower rotation changed length or direction")
		if dist > 0.0 and goal != a.origin:
			var expected := a.origin + a.origin.direction_to(goal) * dist
			check(expected.distance_to(sol[2].origin) < 0.00003, "Wrong target direction")
	var t := Transform3D.IDENTITY
	check(Geometry.solve(t, t, t, Vector3.UP, Vector3.RIGHT).is_empty(), "Degenerate chain")
	var same := Geometry.solve(t, t.translated(Vector3.UP), t, Vector3.ZERO, Vector3.UP)
	check(same[0].is_finite() and same[1].is_finite(), "Folded chain produced NaN")


func test_surfaces() -> void:
	var e := Envelope.new()
	root.add_child(e)
	var sphere := SphereShape3D.new()
	sphere.radius = 0.5
	e.shape = sphere
	e.position = Vector3(1, 2, 3)
	e.scale = Vector3.ONE * 2
	var hit := e.sample(e.position, Vector3.UP)
	check(hit.point.is_equal_approx(e.position + Vector3.UP), "Sphere centre fallback")
	check(is_equal_approx(hit.distance, -1.0), "Signed inside distance")
	e.transform = Transform3D.IDENTITY
	var cap := CapsuleShape3D.new()
	cap.radius = 0.25
	cap.height = 2
	e.shape = cap
	check(is_equal_approx(e.sample(Vector3.UP * 2).distance, 1), "Capsule tip")
	check(is_equal_approx(e.sample(Vector3.RIGHT).distance, 0.75), "Capsule side")
	check(e.sample(Vector3.ZERO, Vector3.UP).normal.is_equal_approx(Vector3.RIGHT), "On axis")
	var box := BoxShape3D.new()
	box.size = Vector3(2, 1, 1.5)
	e.shape = box
	e.rotation.z = 0.4
	hit = e.sample(e.to_global(Vector3(0, -0.4, 0)))
	check(is_equal_approx(hit.distance, -0.1) and hit.normal.is_equal_approx(-e.basis.y), "Box inside")
	check(e.sample(e.to_global(Vector3(3, 2, 0))).point.is_equal_approx(e.to_global(Vector3(1, 0.5, 0))), "Box corner")
	e.shape = WorldBoundaryShape3D.new()
	check(is_equal_approx(e.sample(e.to_global(Vector3.DOWN)).distance, -1.0), "Plane")
	e.scale = Vector3(1, 0.5, 1)
	check(e.sample(Vector3.ZERO) == null, "Reject nonuniform scale")
	e.free()


func test_modifier() -> void:
	var rig := Skeleton3D.new()
	rig.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	root.add_child(rig)
	rig.global_transform = Transform3D(Basis(Vector3.UP, 0.64), Vector3(4, 1, 3))
	for i in 4:
		rig.add_bone(["spine", "hip", "knee", "foot"][i])
		if i > 0:
			rig.set_bone_parent(i, i - 1)
		if i > 1:
			rig.set_bone_rest(i, Transform3D(Basis.IDENTITY, Vector3.DOWN * 0.5))
	rig.reset_bone_poses()
	var floor_env := Envelope.new()
	floor_env.shape = WorldBoundaryShape3D.new()
	root.add_child(floor_env)
	floor_env.position = Vector3(4, 0.1, 3)
	var ik := IK.new()
	ik.end_bone = &"foot"
	ik.envelopes.append(floor_env)
	ik.normal_axis = Vector3.UP
	ik.pole_direction = Vector3.BACK
	ik.probe_radius = 0.1
	ik.pin_distance = 0.15
	ik.response_time = 0
	rig.add_child(ik)
	rig.skeleton_updated.connect(func():
		pose.clear()
		for i in 4:
			pose.append(rig.global_transform * rig.get_bone_global_pose(i)))
	await step(rig)
	check(pose.size() == 4 and ik.pinned, "Modifier never ran or did not pin")
	if pose.size() == 4:
		check(pose[3].origin.is_equal_approx(Vector3(4, 0.2, 3)), "Push-out %s" % pose[3].origin)
		check(pose[2].origin.is_equal_approx(rig.to_global(Vector3(0, -0.4, 0.3))), "Pole / rig space")
		check(rig.get_bone_global_pose(3).origin.is_equal_approx(Vector3.DOWN), "FK accumulated")
		floor_env.position.x += 0.04
		await step(rig)
		check(pose[3].origin.is_equal_approx(Vector3(4.04, 0.2, 3)), "Moving anchor")
		floor_env.rotation.z = 0.35
		await step(rig)
		check(pose[3].basis.y.is_equal_approx(floor_env.basis.y), "Foot normal alignment")
		floor_env.rotation.z = 0
		floor_env.position.y = -0.2
		await step(rig)
		check(0 < ik.weight and ik.weight < 1 and not ik.pinned, "Falloff and release")
		floor_env.position.y = -0.8
		await step(rig)
		check(ik.weight == 0.0 and pose[3].origin.is_equal_approx(Vector3(4, 0, 3)), "FK recovery")
		floor_env.position.y = 0.2
		ik.influence = 0
		await step(rig)
		check(pose[3].origin.is_equal_approx(Vector3(4, 0, 3)), "Native influence")
		ik.influence = 1
		floor_env.free()
		await step(rig)
		check(ik.weight == 0.0, "Deleted envelope")
	else:
		floor_env.free()
	rig.free()


func step(rig: Skeleton3D) -> void:
	# Manual advance queues the pose update. Sample the skeleton_updated signal
	# and allow Godot to restore the base pose before checking for drift.
	rig.advance(0.016)
	await process_frame
	await process_frame
