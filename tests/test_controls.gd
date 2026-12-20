extends SceneTree
## Run in a graphical session. Exercise project controls through Godot input.
var lab
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func click(id: String) -> void:
	var button: Button = lab.view.hud.buttons[id]
	var point := button.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = point
	root.push_input(move, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = point
		root.push_input(e, true)
	await process_frame
	await process_frame


func press(code: Key) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = down
		root.push_input(e, true)
	await process_frame
	await process_frame


func run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Use a graphical display for test_controls")
		quit(2)
		return
	lab = load("res://predictive/lab.tscn").instantiate()
	root.add_child(lab)
	current_scene = lab
	await process_frame
	await process_frame
	await click("play")
	var initial: float = lab.distance
	await process_frame
	check(not lab.play and lab.distance == initial, "pause")
	await press(KEY_PERIOD)
	check(not lab.play and absf(lab.distance - initial - 1.2/66.0) < 0.0001, "single step")
	await click("speed")
	check(lab.rate == 1.5, "speed")
	await click("debug")
	check(not lab.overlay, "traces")
	await press(KEY_D)
	check(lab.overlay, "debug key")
	await click("m2")
	check(lab.mode == 2 and lab.ik.influence == 0, "FK")
	await click("m1")
	check(lab.mode == 1 and not lab.ik.predict, "ground")
	await press(KEY_I)
	check(lab.mode == 2, "mode cycle")
	await click("m0")
	check(lab.mode == 0 and lab.ik.predict and lab.ik.influence == 1, "prediction")
	for i in [1, 2, 3, 4, 5, 0]:
		await click("s"+str(i))
		check(lab.section == i and lab.play, "route "+str(i))
	await press(KEY_SPACE)
	check(not lab.play, "space")
	await press(KEY_H)
	check(not lab.view.hud.visible, "hide")
	await press(KEY_H)
	await click("reset")
	check(lab.play and lab.distance < 0.2, "replay")
	await press(KEY_T)
	await process_frame
	lab = current_scene
	check(lab != null and lab.turns, "T switches to curves")
	if lab and lab.turns:
		for i in [1,2,3,4,5,0]:
			await click("s"+str(i))
			check(lab.section == i and lab.play, "turn section "+str(i))
			check(lab.yaw_speed * (1 if i % 2 == 0 else -1) > 0, "signed angular velocity")
		await press(KEY_SPACE)
		initial = lab.distance
		await press(KEY_PERIOD)
		check(not lab.play and absf(lab.distance - initial - 1.2/66.0) < 0.0001, "turn single step")
		await click("route")
		await process_frame
		lab = current_scene
		check(lab != null and not lab.turns, "route button returns to straight")
	await click("lab")
	await process_frame
	lab = current_scene
	check(lab != null and lab.dynamic_course, "open dynamic slope lab")
	if lab and lab.dynamic_course:
		await press(KEY_6)
		check(lab.section == 5 and lab.course.lift_gate, "U-turn and lifting barrier")
		await click("mirror")
		check(lab.course.angle(5) == 180, "reverse 180-degree turn")
		await press(KEY_F)
		check(lab.course.grade(5) == 16, "reverse slope")
		await click("pitch")
		check(lab.course.grade(5) == 8, "cycle slope")
		await press(KEY_M)
		check(not lab.course.lift_gate, "switch to sliding barrier")
		await click("play")
		var time: float = lab.course.clock
		await process_frame
		check(not lab.play and lab.course.clock == time, "pause freezes obstacle")
		await press(KEY_PERIOD)
		check(absf(lab.course.clock-time-1.0/60.0) < 0.0001, "step advances obstacle")
		await press(KEY_A)
		await process_frame
		lab = current_scene
		check(lab.turns and not lab.dynamic_course, "return to stair tests")
	print("Graphical controls: %d failed." % failures)
	quit(0 if failures == 0 else 1)
