extends Node3D

const Parts = preload("res://demo/parts.gd")
const Envelope = preload("res://addons/envelope_ik/envelope_3d.gd")
var p := Parts.new()
var pads: Array[Envelope] = []
var ball: Envelope
var trim := p.paint("34485e", 0.31)
var light := p.paint("50efd2", 0.05, 0.3, 0.5)
var coral := p.paint("ff7629", 0.11, 0.29)
var object_mesh: Node3D
var radius := 0.26
var shape_type := 0


func build() -> void:
	_lighting()
	_floor()
	_platform()
	for i in 2:
		var pad := Envelope.new()
		pad.name = "Pad" + str(i)
		var box := BoxShape3D.new()
		box.size = Vector3(0.43, 0.345, 0.615)
		pad.shape = box
		add_child(pad)
		pads.append(pad)
		p.block(pad, Vector3.ZERO, box.size, 0.052, trim)
		p.block(pad, Vector3.UP * 0.114, Vector3(0.431, 0.045, 0.616), 0.02, light)
		p.block(pad, Vector3.UP * 0.146, Vector3(0.434, 0.053, 0.619), 0.024, p.paint("728392", 0.1, 0.68))
		for j in 6:
			p.block(pad, Vector3(0, 0.173, j * 0.063 - 0.155), Vector3(0.365, 0.002, 0.008), 0.001, trim)
	ball = Envelope.new()
	ball.name = "GripSurface"
	add_child(ball)
	set_shape(0, radius)


func _lighting() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("d9e4ed")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("dfeaff")
	env.environment.ambient_light_energy = 0.37
	add_child(env)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.position = Vector3(-3.5, 6, 4.5)
	sun.look_at(Vector3.ZERO)
	sun.light_color = Color("fff3df")
	sun.light_energy = 0.73
	sun.shadow_enabled = true
	sun.shadow_blur = 2.4
	sun.directional_shadow_max_distance = 14.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	var rim := DirectionalLight3D.new()
	add_child(rim)
	rim.position = Vector3(2, 3, -4)
	rim.look_at(Vector3.ZERO)
	rim.light_color = Color("ccedff")
	rim.light_energy = 0.33


func _floor() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
render_mode unshaded;
varying vec2 pos;
void vertex() { pos = VERTEX.xz; }
void fragment() {
	vec2 grid = pos * 2.0;
	vec2 lines = abs(fract(grid - 0.5) - 0.5) / max(fwidth(grid), vec2(0.00001));
	float line = 1.0 - min(1.0, min(lines.x, lines.y));
	float fade = 1.0 - smoothstep(1.3, 5.7, length(pos));
	vec3 bg = mix(vec3(0.835,0.882,0.917),vec3(0.674,0.763,0.812),SCREEN_UV.y);
	bg -= 0.055 * line * fade;
	bg *= 0.71 + 0.29 * smoothstep(0.96, 1.53, length(pos - vec2(0.1, -0.08)));
	ALBEDO = OUTPUT_IS_SRGB ? sqrt(bg) : bg;
}
"""
	p.instance(self, plane, Vector3.DOWN * 0.206, mat)


func _platform() -> void:
	p.tube(self, Vector3.DOWN * 0.204, Vector3.DOWN * 0.10, 1.165, trim, 1.19)
	p.tube(self, Vector3.DOWN * 0.13, Vector3.DOWN * 0.058, 1.196, p.paint("202d43", 0.32))
	p.ring(self, Vector3.DOWN * 0.116, 1.195, 0.006, light)
	p.tube(self, Vector3.DOWN * 0.065, Vector3.DOWN * 0.034, 1.197, trim, 1.163)
	p.tube(self, Vector3.DOWN * 0.034, Vector3.DOWN * 0.03, 1.155, p.paint("405369", 0.09, 0.82))
	for r: float in [0.74, 1.028, 1.132]:
		p.ring(self, Vector3.DOWN * 0.029, r, 0.0028, p.paint("8295a8"))
	for i in 96:
		var a := TAU * i / 96.0
		var major := i % 8 == 0
		var mark := p.block(self, Vector3(sin(a) * 1.08, -0.026, cos(a) * 1.08),
			Vector3(0.012 if major else 0.006, 0.003, 0.063 if major else 0.022),
			0.001, light if major else p.paint("859aaa"))
		mark.rotation.y = a


func set_shape(kind: int, r: float) -> void:
	radius = r
	shape_type = kind
	if object_mesh:
		object_mesh.queue_free()
	object_mesh = Node3D.new()
	ball.add_child(object_mesh)
	var line := p.paint("ffcc8c", 0.12, 0.38)
	match kind:
		0:
			var shape := SphereShape3D.new()
			shape.radius = r
			ball.shape = shape
			p.oval(object_mesh, Vector3.ZERO, Vector3.ONE * r, coral)
			for sign_y: float in [-1, 1]:
				p.ring(object_mesh, Vector3.UP * sign_y * 0.52 * r, 0.853 * r, 0.0035, line)
		1:
			var shape := CapsuleShape3D.new()
			shape.radius = 0.85 * r
			shape.height = 2.8 * r
			ball.shape = shape
			var m := CapsuleMesh.new()
			m.radius = shape.radius
			m.height = shape.height
			p.instance(object_mesh, m, Vector3.ZERO, coral)
			for sign_y: float in [-1, 1]:
				p.ring(object_mesh, Vector3.UP * sign_y * r * 0.55, shape.radius, 0.005, line)
		2:
			var shape := BoxShape3D.new()
			shape.size = Vector3(2, 1.64, 1.6) * r
			ball.shape = shape
			p.block(object_mesh, Vector3.ZERO, shape.size, 0.036, coral)
			for sign_y: float in [-1, 1]:
				p.block(object_mesh, Vector3.UP * sign_y * r * 0.52,
					Vector3(2.002, 0.032, 1.602) * r, 0.003, line)


func animate(t: float, lift: float) -> void:
	for i in 2:
		var phase := t * 1.5 + PI * i + 0.45
		var h := lift * (0.5 + 0.5 * sin(phase))
		pads[i].rotation = Vector3(0.75 * h * cos(phase), 0.0, (1.0 - 2.0 * i) * h * 0.55)
		pads[i].position = Vector3(-0.25 + 0.5 * i, -0.165 + h, 0.042)
