extends "res://tests/test_controls.gd"


func run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	lab = load("res://running/lab.tscn").instantiate()
	root.add_child(lab)
	current_scene = lab
	for i in 4:
		await process_frame
	await click("v2")
	check(not lab.auto_speed and lab.ik.speed==4.8,"sprint selection")
	await press(KEY_6)
	check(lab.section==5 and lab.ik.speed==4.8,"speed retained")
	await click("platform")
	check(not lab.course.moving,"static deck")
	await press(KEY_P)
	check(lab.course.moving,"moving deck")
	await press(KEY_Q)
	await click("grade")
	await click("pitch")
	check(lab.course.angle==180 and lab.course.grade==8,"turn grade controls")
	await press(KEY_8)
	check(lab.ik.speed==3.6,"speed hotkey")
	await click("marker")
	check(lab.return_at==4.91 and lab.auto_reverse,"near-bar reversal")
	await press(KEY_Z)
	check(lab.return_at==7.65,"end of course reversal")
	await click("slow")
	await press(KEY_D)
	check(lab.slow and not lab.overlay,"slow and debug")
	await press(KEY_SPACE)
	var d: float = lab.distance
	var deck: Transform3D = lab.course.deck.global_transform
	await process_frame
	check(lab.distance==d and deck==lab.course.deck.global_transform,"pause")
	await press(KEY_PERIOD)
	check(absf(lab.distance-d-3.6*0.35/60)<0.0001,"single step")
	await click("auto_flip")
	check(not lab.auto_reverse,"auto turn control")
	d = lab.distance
	await press(KEY_X)
	await press(KEY_PERIOD)
	check(lab.distance<d and lab.ik.hop_remaining>0,"instant reversal on step")
	await click("auto")
	await press(KEY_1)
	check(lab.ik.speed==2.4 and lab.auto_speed and lab.play,"auto speed")
	await click("walker")
	await process_frame
	lab = current_scene
	check(lab.dynamic_course,"walk link")
	await click("runner")
	await process_frame
	lab = current_scene
	check(lab.ik.speed==2.4,"run link")
	print("Running controls: %d failures" % failures)
	quit(0 if failures==0 else 1)
