extends Node3D
const Ground = preload("res://park/ground.gd")
const Solver = preload("res://addons/predictive_ik/free_ik.gd")
const Robot = preload("res://demo/robot.gd")
const PACES := [1.35,2.4,3.6,4.8]
@onready var bot: Robot = $Walker
@onready var ik: Solver = $Walker/FreeFootIK
var ground := Ground.new()
var view
var player := Vector3.ZERO
var yaw := PI
var grounded := true
var riding := false
var vy := 0.0
var speed_index := 2
var mode := 0
var station := 0
var manual := false
var slow := false
var overlay := false
var jump_request := false
var aim := Vector3.ZERO
var aim_local := false
var has_aim := false
var blocked := 0.0
var mouse_held := false
var pick := false
var orbiting := false
var drag_pixels := 0.0
var cursor := Vector2.ZERO
var use_pad := false
var pad := -1
var stick := Vector2.ZERO
var camera_stick := Vector2.ZERO
var throttle := 0.0
var brake := false
var camera_angle := 0.0
var elevation := 0.43
var distance := 6.8
var resetting := false


func _ready() -> void:
	var show_art := DisplayServer.get_name()!="headless"
	add_child(ground)
	ground.build(show_art)
	bot.build_shell()
	if show_art:
		view = load("res://park/view.gd").new()
		add_child(view)
		view.setup(self)
	Input.joy_connection_changed.connect(_device)
	warp(0)


func warp(n: int) -> void:
	stop()
	station = posmod(n,6)
	player = Ground.START[station]
	yaw = PI
	camera_angle = 0.0
	elevation = 0.43
	distance = 6.8
	grounded = true
	riding = false
	vy = 0
	jump_request = false
	ground.gather(player)
	ik.setup(ground)
	resetting = true


func stop() -> void:
	has_aim = false
	pick = false
	mouse_held = false
	orbiting = false
	blocked = 0


func _device(id: int,connected: bool) -> void:
	if not connected and pad==id:
		_clear_pad()


func _clear_pad() -> void:
	stick = Vector2.ZERO
	camera_stick = Vector2.ZERO
	brake = false
	throttle = 0
	use_pad = false
	pad = -1


func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		stop()
		_clear_pad()


func _input(e: InputEvent) -> void:
	# Releases must also be seen when the pointer is over a HUD button.
	if e is InputEventMouseButton and not e.pressed:
		if e.button_index==MOUSE_BUTTON_LEFT:
			mouse_held = false
		if e.button_index==MOUSE_BUTTON_RIGHT:
			if orbiting and drag_pixels<4.0:
				stop()
			orbiting = false
	if e is InputEventMouseMotion:
		cursor = e.position
		if orbiting:
			drag_pixels += e.relative.length()
			camera_angle -= e.relative.x*0.005
			elevation = clampf(elevation+e.relative.y*0.004,0.12,1.29)
	if e is InputEventJoypadMotion or e is InputEventJoypadButton:
		if pad!=e.device:
			_clear_pad()
			pad = e.device
		if e is InputEventJoypadMotion:
			match e.axis:
				JOY_AXIS_LEFT_X: stick.x = e.axis_value
				JOY_AXIS_LEFT_Y: stick.y = e.axis_value
				JOY_AXIS_RIGHT_X: camera_stick.x = e.axis_value
				JOY_AXIS_RIGHT_Y: camera_stick.y = e.axis_value
				JOY_AXIS_TRIGGER_RIGHT: throttle = e.axis_value
			if stick.length()>0.19 or camera_stick.length()>0.19:
				use_pad = true
		else:
			use_pad = true
			if e.button_index==JOY_BUTTON_LEFT_SHOULDER:
				brake = e.pressed
			if e.pressed:
				match e.button_index:
					JOY_BUTTON_A: jump_request = true
					JOY_BUTTON_B: stop()
					JOY_BUTTON_X: warp(station)
					JOY_BUTTON_Y: overlay = not overlay
					JOY_BUTTON_DPAD_LEFT: warp(station-1)
					JOY_BUTTON_DPAD_RIGHT: warp(station+1)
					JOY_BUTTON_DPAD_UP: speed_index = mini(3,speed_index+1)
					JOY_BUTTON_DPAD_DOWN: speed_index = maxi(0,speed_index-1)
					JOY_BUTTON_RIGHT_SHOULDER: slow = not slow
					JOY_BUTTON_RIGHT_STICK: camera_angle = yaw-PI
					JOY_BUTTON_START:
						if view: view.hud.toggle_help()
		get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		use_pad = false
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				cursor = e.position
				mouse_held = true
				pick = true
				blocked = 0
			MOUSE_BUTTON_RIGHT:
				orbiting = true
				drag_pixels = 0.0
			MOUSE_BUTTON_MIDDLE: jump_request = true
			MOUSE_BUTTON_WHEEL_DOWN: distance = minf(11.0,distance+0.5)
			MOUSE_BUTTON_WHEEL_UP: distance = maxf(3.45,distance-0.5)
	if e is InputEventKey and e.pressed and not e.echo:
		use_pad = false
		var k: Key = e.keycode
		if k>=KEY_1 and k<=KEY_6:
			warp(k-KEY_1)
		match k:
			KEY_R: warp(station)
			KEY_ESCAPE:
				stop()
				if view: view.hud.help_open = false
			KEY_SPACE: jump_request = true
			KEY_V: speed_index = (speed_index+1)%4
			KEY_I: overlay = not overlay
			KEY_P: ground.frozen = not ground.frozen
			KEY_T: slow = not slow
			KEY_H:
				if view: view.hud.visible = not view.hud.visible
			KEY_F1: get_tree().change_scene_to_file.call_deferred("res://running/lab.tscn")
			KEY_SLASH:
				if view: view.hud.toggle_help()


func target() -> Vector3:
	return ground.deck.frame*aim if aim_local else aim


func _aim_at(screen: Vector2) -> void:
	var cam: Camera3D = view.cam
	var a := cam.project_ray_origin(screen)
	var b := a+cam.project_ray_normal(screen)*100.0
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,7))
	if hit.is_empty():
		if b.y>=a.y:
			return
		aim = a.lerp(b,clampf(-a.y/(b.y-a.y),0,1))
	else:
		aim = hit.position
		if hit.normal.y<0.25:
			aim += hit.normal*(Ground.RADIUS+0.06)
	aim = aim.clamp(Vector3(-17.58,0,-17.58),Vector3(17.58,2,17.58))
	aim_local = ground.deck.inside(ground.deck.inv*aim)
	if aim_local:
		aim = ground.deck.inv*aim
	has_aim = true


func _dead(raw: Vector2) -> Vector2:
	var strength := clampf((raw.length()-0.18)/0.82,0,1)
	return raw.normalized()*strength


func command(dt: float) -> Vector3:
	var right := _dead(camera_stick)
	camera_angle -= right.x*dt*2.68
	elevation = clampf(elevation+right.y*dt*1.95,0.12,1.29)
	if (pick or mouse_held) and view and not orbiting:
		_aim_at(cursor)
		pick = false
	var keys := Vector2(int(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))-int(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		int(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))-int(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
	var axis := _dead(stick)
	if not keys.is_zero_approx():
		axis = keys.normalized()
		use_pad = false
	mode = speed_index
	if Input.is_key_pressed(KEY_SHIFT) or throttle>0.4:
		mode = 3
	if brake or Input.is_key_pressed(KEY_CTRL):
		mode = 0
	if not axis.is_zero_approx():
		has_aim = false
		mouse_held = false
		return Basis(Vector3.UP,camera_angle)*Vector3(axis.x,0,axis.y)*PACES[mode]
	if has_aim:
		var diff := target()-player
		diff.y = 0
		if diff.length()<0.045 or blocked>0.4:
			has_aim = false
			blocked = 0
		else:
			return diff.normalized()*minf(PACES[mode],diff.length()/dt)
	return Vector3.ZERO


func _physics_process(dt: float) -> void:
	if manual:
		return
	var seconds := dt*(0.33 if slow else 1.0)
	step(command(seconds),seconds)


func step(request: Vector3,dt: float) -> void:
	ground.advance(dt)
	if riding:
		player = ground.deck_delta*player
		yaw += ground.deck_delta.basis.get_euler().y
	if jump_request and grounded:
		vy = 4.1
		grounded = false
		riding = false
	jump_request = false
	var before := player
	var desired := request.limit_length(4.8)
	desired.y = 0
	player = ground.slide(player+desired*dt)
	var v := (player-before)/dt
	if has_aim and v.length()<0.1:
		blocked += dt
	else:
		blocked = 0
	var turn := 0.0
	if desired.length()>0.055:
		var facing := atan2(desired.x,desired.z)
		turn = clampf(wrapf(facing-yaw,-PI,PI),-dt*12.8,dt*12.8)
		yaw = wrapf(yaw+turn,-PI,PI)
	ground.gather(player)
	var hit := ground.sample(player)
	var h: float = hit.position.y
	if grounded and h<player.y-0.285:
		grounded = false
	if not grounded:
		vy -= 12.5*dt
		player.y += vy*dt
		if player.y<=h and vy<=0:
			grounded = true
			vy = 0
	if grounded:
		player.y = h
	riding = grounded and hit.patch==ground.deck
	var frame := Transform3D(Basis(Vector3.UP,yaw),player)
	ik.tick(frame,v,dt,turn/dt,not grounded)
	if view:
		view.update_view(dt,resetting)
	resetting = false
