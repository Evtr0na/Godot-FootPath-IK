extends "res://tests/test_controls.gd"


func mouse(pos: Vector2,b: MouseButton,down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = pos
	e.button_index = b
	e.pressed = down
	root.push_input(e,true)


func tap(k) -> void:
	var center: Vector2 = lab.view.hud.areas[k].get_center()
	mouse(center,MOUSE_BUTTON_LEFT,true)
	mouse(center,MOUSE_BUTTON_LEFT,false)
	await physics_frame
	await physics_frame


func button(b: JoyButton,down := true) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 1
	e.button_index = b
	e.pressed = down
	root.push_input(e,true)


func axis(a: JoyAxis,v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = 1
	e.axis = a
	e.axis_value = v
	root.push_input(e,true)


func run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	lab = load("res://park/yard.tscn").instantiate()
	root.add_child(lab)
	current_scene = lab
	for i in 4:
		await process_frame
	for i in [1,2,3,4,5,0]:
		await tap(i)
		check(lab.station==i and not lab.has_aim,"warp "+str(i))
	await tap("pace")
	await tap("ik")
	await tap("slow")
	await tap("freeze")
	check(lab.speed_index==3 and lab.overlay and lab.slow and lab.ground.frozen,"HUD modes")
	await tap("slow")
	await tap("help")
	check(lab.view.hud.help_open,"open help")
	await tap("close")
	check(not lab.view.hud.help_open,"close help")
	var from: Vector3 = lab.player
	var aim := from+Vector3(0.9,0,-1.15)
	var screen: Vector2 = lab.view.cam.unproject_position(aim)
	mouse(screen,MOUSE_BUTTON_LEFT,true)
	mouse(screen,MOUSE_BUTTON_LEFT,false)
	for j in 21:
		await physics_frame
	check(aim.distance_to(lab.player)<0.05 and not lab.has_aim,"click target and stop "+str(lab.player))
	mouse(Vector2(440,320),MOUSE_BUTTON_RIGHT,true)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(480,350)
	motion.relative = Vector2(40,30)
	root.push_input(motion,true)
	mouse(motion.position,MOUSE_BUTTON_RIGHT,false)
	mouse(motion.position,MOUSE_BUTTON_WHEEL_UP,true)
	check(lab.camera_angle<0 and lab.elevation>0.43 and lab.distance<6.8,"orbit and zoom")
	aim = lab.player+Vector3(1.2,0,-2)
	screen = lab.view.cam.unproject_position(aim)
	mouse(screen,MOUSE_BUTTON_LEFT,true)
	var before: Vector3 = lab.player
	for j in 5:
		await physics_frame
	mouse(screen,MOUSE_BUTTON_LEFT,false)
	check(lab.player.distance_to(before)>0.2 and not lab.mouse_held,"hold to steer")
	mouse(screen,MOUSE_BUTTON_RIGHT,true)
	mouse(screen,MOUSE_BUTTON_RIGHT,false)
	check(not lab.has_aim,"right click stop")
	mouse(screen,MOUSE_BUTTON_LEFT,true)
	mouse(screen,MOUSE_BUTTON_LEFT,false)
	await physics_frame
	await physics_frame
	button(JOY_BUTTON_B)
	check(not lab.has_aim,"B stop")
	button(JOY_BUTTON_DPAD_RIGHT)
	button(JOY_BUTTON_DPAD_DOWN)
	check(lab.station==1 and lab.speed_index==2,"D-pad")
	axis(JOY_AXIS_LEFT_Y,-0.1)
	check(lab.command(1.0/60).length()==0,"dead zone")
	axis(JOY_AXIS_LEFT_Y,-0.62)
	check(lab.command(1.0/60).length()>1.0 and lab.command(1.0/60).length()<3.0,"analog")
	axis(JOY_AXIS_LEFT_Y,-1.0)
	axis(JOY_AXIS_TRIGGER_RIGHT,0.99)
	await physics_frame
	await physics_frame
	check(lab.ik.speed>4.79,"trigger sprint")
	button(JOY_BUTTON_LEFT_SHOULDER)
	check(absf(lab.command(1.0/60).length()-1.35)<0.01,"LB walk")
	button(JOY_BUTTON_LEFT_SHOULDER,false)
	axis(JOY_AXIS_RIGHT_X,1)
	axis(JOY_AXIS_RIGHT_Y,1)
	button(JOY_BUTTON_A)
	await physics_frame
	await physics_frame
	check(not lab.grounded and lab.camera_angle<0 and lab.elevation>0.43,"jump and orbit")
	button(JOY_BUTTON_Y)
	button(JOY_BUTTON_RIGHT_SHOULDER)
	check(not lab.overlay and lab.slow,"overlay and slow motion")
	button(JOY_BUTTON_X)
	lab._device(1,false)
	check(lab.stick==Vector2.ZERO and not lab.use_pad and lab.grounded,"reset and disconnect")
	await press(KEY_F1)
	await process_frame
	check(current_scene.has_method("turn_back"),"enter demo")
	await press(KEY_F1)
	await process_frame
	check(current_scene.has_method("warp"),"return to yard")
	print("Free input failures: ",failures)
	quit(0 if failures==0 else 1)
