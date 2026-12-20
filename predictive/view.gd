extends Node3D
## Orbit camera and telemetry. Never feeds data to the IK solver.
const Overlay = preload("res://predictive/overlay.gd")
var app
var cam := Camera3D.new()
var hud := Overlay.new()
var azimuth := 0.40
var pitch := 0.235
var zoom := 3.92
var follow_y := 0.0
var traces: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
var last_swing := [false, false]
var sky_layer := CanvasLayer.new()
var drag := false
var shadows: Array[MeshInstance3D] = []


func setup(owner_lab: Node) -> void:
	app = owner_lab
	if app.turns:
		pitch = 0.61 if app.dynamic_course else 0.52
		zoom = 4.40 if app.dynamic_course else 4.25
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.current = true
	_lighting()
	_contact_shadows()
	var top_layer := CanvasLayer.new()
	top_layer.layer = 10
	add_child(top_layer)
	top_layer.add_child(hud)
	hud.setup(app, self)
	get_viewport().size_changed.connect(_camera)
	_camera()


func _lighting() -> void:
	add_child(sky_layer)
	sky_layer.layer = -10
	var bg := ColorRect.new()
	sky_layer.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 u = SCREEN_UV;
	vec2 p = (u - vec2(0.44,0.53)) * vec2(1.2, 1.0);
	vec3 base = mix(vec3(0.044,0.081,0.14),vec3(0.18,0.275,0.36), exp(-5.6*dot(p,p)));
	vec2 g = abs(fract(FRAGCOORD.xy/40.0 - 0.5) - 0.5)*40.0;
	float mark = 1.0-smoothstep(0.0,1.3,length(g));
	float noise = fract(sin(dot(FRAGCOORD.xy,vec2(12.9898,78.233)))*43758.5453);
	COLOR = vec4(base+mark*0.099+noise*0.005,1.0);
}
"""
	bg.material = material
	var world := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CANVAS
	e.background_canvas_max_layer = -5
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("d7e7ff")
	e.ambient_light_energy = 0.31
	world.environment = e
	add_child(world)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.position = Vector3(-4, 7, 3)
	sun.look_at(Vector3.ZERO)
	sun.light_color = Color("fff2de")
	sun.light_energy = 0.60
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 12.0
	var rim := DirectionalLight3D.new()
	add_child(rim)
	rim.position = Vector3(3, 2, -2.5)
	rim.look_at(Vector3.ZERO)
	rim.light_color = Color("b4e1ff")
	rim.light_energy = 0.37


func _contact_shadows() -> void:
	var shade := Shader.new()
	shade.code = """
shader_type spatial;
render_mode unshaded, depth_draw_never;
uniform float density;
void fragment() {
	float d = length((UV-vec2(0.5))*2.0);
	ALBEDO = vec3(0.025,0.06,0.12);
	ALPHA = (1.0-smoothstep(0.32,1.0,d))*density;
}
"""
	for i in 2:
		var shadow := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(0.52, 0.61)
		shadow.mesh = plane
		var material := ShaderMaterial.new()
		material.shader = shade
		shadow.material_override = material
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shadow)
		shadows.append(shadow)


func _camera() -> void:
	var size := get_viewport().get_visible_rect().size
	var dir := Vector3(-cos(azimuth)*cos(pitch), sin(pitch), sin(azimuth)*cos(pitch))
	var focus := Vector3(0, follow_y + 0.94, app.bot.position.z + 0.31)
	if app.turns:
		var frame: Basis = app.bot.global_basis
		dir = frame * dir
		focus = app.bot.position + frame.z * 0.22
		focus.y = follow_y + 0.95
	cam.size = zoom
	cam.position = focus + dir * 6.2
	cam.look_at(focus)
	hud.layout(size)
	hud.queue_redraw()


func update_view(dt: float, jump: bool) -> void:
	var y: float = app.bot.position.y
	follow_y = y if jump else lerpf(follow_y, y, 1.0 - exp(-6.5 * dt))
	for i in 2:
		var f = app.ik.feet[i]
		var floor_hit: Dictionary = f.anchor if f.planted else f.hit
		var shadow := shadows[i]
		shadow.visible = not floor_hit.is_empty()
		if shadow.visible:
			shadow.basis = Basis(Quaternion(Vector3.UP, floor_hit.normal)) * (f.anchor_heading if f.planted else app.bot.global_basis)
			shadow.position = floor_hit.position + shadow.basis * Vector3(0, 0.004, 0.042)
			var separation: float = (f.target - floor_hit.position).dot(floor_hit.normal) - app.ik.ankle_height
			shadow.material_override.set_shader_parameter("density", 0.44 * exp(-10.0 * maxf(separation,0)))
		if jump or (not last_swing[i] and f.predicting):
			traces[i].clear()
		if f.predicting or last_swing[i]:
			if app.actual.has(f.tip) and not jump:
				traces[i].append(app.actual[f.tip].origin)
		last_swing[i] = f.predicting
	_camera()


func reset_camera() -> void:
	zoom = 4.40 if app.dynamic_course else (4.25 if app.turns else 3.92)
	azimuth = 0.40
	pitch = 0.61 if app.dynamic_course else (0.52 if app.turns else 0.235)
	_camera()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_6:
			app.jump_to(event.keycode - KEY_1)
		match event.keycode:
			KEY_SPACE: app.play = not app.play
			KEY_W: app.toggle_walk()
			KEY_T: app.swap_course()
			KEY_A: app.swap_lab()
			KEY_B: app.run_lab()
			KEY_F1: get_tree().change_scene_to_file.call_deferred("res://park/yard.tscn")
			KEY_M: app.change_challenge("motion")
			KEY_Q: app.change_challenge("mirror")
			KEY_F: app.change_challenge("grade")
			KEY_G: app.change_challenge("pitch")
			KEY_D: app.overlay = not app.overlay
			KEY_I: app.set_mode((app.mode + 1) % 3)
			KEY_H: hud.visible = not hud.visible
			KEY_R:
				reset_camera()
				app.jump_to(app.section)
			KEY_RIGHT: app.jump_to((app.section+1) % 6)
			KEY_LEFT: app.jump_to((app.section+5) % 6)
			KEY_PERIOD:
				app.play = false
				app.frame_step = true
		hud.sync()
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			drag = event.pressed
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom + (-0.18 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.18), 2.2, 6.2)
			_camera()
	if event is InputEventMouseMotion and drag and event.button_mask != 0:
		azimuth -= event.relative.x * 0.006
		pitch = clampf(pitch + event.relative.y * 0.004, 0.035, 1.15)
		_camera()
