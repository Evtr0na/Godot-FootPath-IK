extends "res://predictive/view.gd"
## Follow the lane, so that a reversal remains visible on screen.
const RunHUD = preload("res://running/hud.gd")


func setup(owner_lab: Node) -> void:
	app = owner_lab
	hud.free()
	hud = RunHUD.new()
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.current = true
	_lighting()
	_contact_shadows()
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	layer.add_child(hud)
	hud.setup(app,self)
	get_viewport().size_changed.connect(_camera)
	reset_camera()


func reset_camera() -> void:
	zoom = 4.8
	pitch = 0.465
	azimuth = 0.36
	_camera()


func _camera() -> void:
	var side := Vector3(-cos(azimuth)*cos(pitch),sin(pitch),sin(azimuth)*cos(pitch))
	var lane: Basis = app.course.pose(app.distance).basis
	var focus: Vector3 = app.bot.global_position
	focus.y = follow_y+0.92
	cam.size = zoom
	cam.position = focus+lane*side*7.0
	cam.look_at(focus)
	hud.layout(get_viewport().get_visible_rect().size)
	hud.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.keycode
		if key>=KEY_1 and key<=KEY_6:
			app.jump_to(key-KEY_1)
		elif key>=KEY_7 and key<=KEY_9:
			app.select_speed(key-KEY_7)
		match key:
			KEY_X: app.turn_back()
			KEY_Z: app.set_reversal_marker()
			KEY_SPACE: app.play = not app.play
			KEY_P: app.option("platform")
			KEY_F: app.option("grade")
			KEY_Q: app.option("mirror")
			KEY_G: app.option("pitch")
			KEY_S: app.slow = not app.slow
			KEY_V: app.auto_reverse = not app.auto_reverse
			KEY_A: app.walk_lab()
			KEY_F1: get_tree().change_scene_to_file.call_deferred("res://park/yard.tscn")
			KEY_D: app.overlay = not app.overlay
			KEY_H: hud.visible = not hud.visible
			KEY_R:
				reset_camera()
				app.jump_to(app.section)
			KEY_RIGHT: app.jump_to((app.section+1)%6)
			KEY_LEFT: app.jump_to((app.section+5)%6)
			KEY_PERIOD:
				app.play = false
				app.step_frame = true
		hud.sync()
	else:
		super._unhandled_input(event)
