extends Node3D

const Stage = preload("res://demo/stage.gd")
const Robot = preload("res://demo/robot.gd")
const HUD = preload("res://demo/hud.gd")
var stage := Stage.new()
var bot := Robot.new()
var camera := Camera3D.new()
var hud := HUD.new()
var t := 0.0
var paused := false
var enabled := true
var overlay := true
var automatic := true
var lift := 0.18
var fade := 0.19
var yaw := -0.43
var pitch := 0.277
var zoom := 3.24
var dragging := false
var orbiting := false
var previous := Vector2.ZERO
var pose_points := {}


func _ready() -> void:
	add_child(stage)
	stage.build()
	add_child(bot)
	bot.setup(stage.ball, stage.pads)
	bot.skeleton_updated.connect(_cache_pose)
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	add_child(hud)
	hud.setup(self)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_process(0.0)


func _cache_pose() -> void:
	for label in bot.joints:
		pose_points[label] = bot.to_global(bot.get_bone_global_pose(bot.joints[label]).origin)


func _layout() -> void:
	var size := get_viewport().get_visible_rect().size
	var direction := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.size = zoom
	var focus := Vector3(0, 1.01, 0.11)
	if hud.visible:
		focus += Vector3(cos(yaw), 0.0, -sin(yaw)) * (158.0 * zoom / size.y)
	camera.position = focus + direction * 6.5
	camera.look_at(focus)
	hud.layout(size)


func _process(delta: float) -> void:
	if not paused:
		t += delta
	stage.animate(t, lift)
	if automatic:
		var away := pow(0.5 - 0.5 * cos(t * 0.87), 2.3)
		stage.ball.position = Vector3(0.097 * sin(t * 1.65), 1.365 + 0.098 * sin(t * 1.86), 0.588 + 0.416 * away)
	bot.animate(t, stage.ball.position)
	hud.queue_redraw()


func set_ik(on: bool) -> void:
	enabled = on
	for ik in bot.hands + bot.feet:
		ik.influence = 1.0 if on else 0.0
		if on:
			ik.reset_contact()


func set_fade(metres: float) -> void:
	fade = metres
	for ik in bot.hands + bot.feet:
		ik.fade_distance = fade


func reset() -> void:
	yaw = -0.43
	pitch = 0.277
	zoom = 3.24
	t = 0.0
	lift = 0.18
	set_fade(0.19)
	paused = false
	overlay = true
	automatic = true
	stage.set_shape(0, 0.26)
	set_ik(true)
	hud.sync()
	_layout()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_SPACE: paused = not paused
			KEY_I: set_ik(not enabled)
			KEY_D: overlay = not overlay
			KEY_A: automatic = not automatic
			KEY_R: reset()
			KEY_H:
				hud.visible = not hud.visible
				_layout()
			KEY_F9:
				await RenderingServer.frame_post_draw
				var path := "res://captures/envelope_ik_%d.png" % int(Time.get_unix_time_from_system())
				var error := get_viewport().get_texture().get_image().save_png(path)
				print("Capture ", ProjectSettings.globalize_path(path), " ", error_string(error))
		hud.sync()
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			dragging = e.pressed
			if dragging:
				automatic = false
				hud.sync()
			previous = e.position
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			orbiting = e.pressed
			previous = e.position
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var direction := 1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			if e.shift_pressed or dragging:
				automatic = false
				stage.ball.position.z = clampf(stage.ball.position.z + direction * 0.04, 0.31, 1.25)
				hud.sync()
			else:
				zoom = clampf(zoom - direction * 0.18, 2.24, 4.9)
				_layout()
	if e is InputEventMouseMotion:
		var diff: Vector2 = e.position - previous
		previous = e.position
		if dragging and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var move := (camera.basis.x * diff.x - camera.basis.y * diff.y) * zoom / get_viewport().get_visible_rect().size.y
			stage.ball.position = (stage.ball.position + move).clamp(
				Vector3(-1.28, 0.4, 0.31), Vector3(1.28, 2.38, 1.25))
		if orbiting and e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw -= diff.x * 0.009
			pitch = clampf(pitch + diff.y * 0.006, 0.08, 1.21)
			_layout()
