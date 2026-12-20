extends Node3D
const HUD = preload("res://park/hud.gd")
const Parts = preload("res://demo/parts.gd")
var app
var cam := Camera3D.new()
var hud := HUD.new()
var follow := Vector3.ZERO
var marker := Node3D.new()
var shadows: Array[MeshInstance3D] = []
var traces: Array[PackedVector3Array] = [PackedVector3Array(),PackedVector3Array()]


func setup(lab: Node) -> void:
	app = lab
	add_child(cam)
	cam.current = true
	cam.fov = 48
	cam.near = 0.055
	cam.far = 95
	var world := WorldEnvironment.new()
	add_child(world)
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_horizon_color = Color("ecf6ff")
	sky.sky_top_color = Color("468dd1")
	sky.sky_curve = 0.26
	sky.sky_energy_multiplier = 1.0
	sky.sun_angle_max = 0
	e.sky.sky_material = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("cadaf0")
	e.ambient_light_energy = 0.38
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.fog_enabled = true
	e.fog_light_color = Color("bcd7f3")
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_depth_begin = 12
	e.fog_depth_end = 58
	e.fog_depth_curve = 1.22
	e.fog_density = 0.59
	world.environment = e
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.position = Vector3(-5.4,8,3.3)
	sun.look_at(Vector3.ZERO)
	sun.light_color = Color("fff3df")
	sun.light_energy = 0.42
	sun.shadow_enabled = true
	sun.shadow_blur = 1.4
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 18 if OS.has_feature("web") else 34
	sun.directional_shadow_split_1 = 0.35
	sun.shadow_normal_bias = 1.35
	sun.shadow_bias = 0.096
	var rim := DirectionalLight3D.new()
	add_child(rim)
	rim.position = Vector3(3,4,-6)
	rim.look_at(Vector3.ZERO)
	rim.light_color = Color("dfecff")
	rim.light_energy = 0.12
	var kit := Parts.new()
	add_child(marker)
	var accent := kit.paint("ff641d",0,0.4,0.24)
	kit.ring(marker,Vector3.UP*0.025,0.26,0.026,accent)
	kit.ring(marker,Vector3.UP*0.028,0.205,0.014,kit.paint("12233e"))
	kit.oval(marker,Vector3.UP*0.025,Vector3(0.052,0.027,0.052),accent)
	marker.visible = false
	var shade := Shader.new()
	shade.code = """
shader_type spatial;
render_mode unshaded, depth_draw_never;
uniform float density;
void fragment() {
	float d=length((UV-vec2(0.5))*2.0);
	ALBEDO=vec3(0.035,0.069,0.14);
	ALPHA=(1.-smoothstep(0.25,1.,d))*density;
}"""
	for i in 2:
		var shadow := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(0.57,0.72)
		shadow.mesh = plane
		var material := ShaderMaterial.new()
		material.shader = shade
		shadow.material_override = material
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shadow)
		shadows.append(shadow)
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(hud)
	hud.setup(app,self)


func update_view(dt: float,reset: bool) -> void:
	var eye: Vector3 = app.player+Vector3.UP*1.07
	var a: Basis = Basis(Vector3.UP,app.camera_angle)
	var f: float = app.elevation
	var dir := a*Vector3(0,sin(f),cos(f))
	var focus: Vector3 = eye-a.z*minf(0.67,app.distance*0.105)
	follow = focus if reset else follow.lerp(focus,1.0-exp(-dt*15.0))
	var dest: Vector3 = follow+dir*app.distance
	# Keep the camera inside the perimeter and above obstacles near its line of sight.
	for axis in [0,2]:
		if absf(dest[axis])>17.83:
			var ratio := (signf(dest[axis])*17.83-eye[axis])/(dest[axis]-eye[axis])
			dest = eye.lerp(dest,clampf(ratio,0,1))
	var camera_hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye,dest,3))
	if not camera_hit.is_empty():
		dest = camera_hit.position-dir*0.12
	if dest.distance_to(eye)<2.18:
		dest.y = maxf(dest.y,eye.y+2.6)
	cam.position = dest
	var center := follow
	if dest.distance_to(follow)<3.9:
		center = eye
	if absf((dest-center).normalized().y)>0.999:
		dest += a.z*0.16
		cam.position = dest
	cam.look_at(center)
	marker.visible = app.has_aim
	if marker.visible:
		marker.position = app.target()
		marker.scale = Vector3.ONE*(1.0+0.12*sin(app.ik.total_time*8.0))
	for i in 2:
		var leg = app.ik.feet[i]
		var hit: Dictionary = leg.hit
		var shadow := shadows[i]
		shadow.basis = Basis(Quaternion(Vector3.UP,hit.normal))*app.bot.global_basis
		shadow.position = hit.position+shadow.basis*Vector3(0,0.013,0.046)
		var gap: float = leg.target.y-hit.position.y-0.115
		shadow.material_override.set_shader_parameter("density",0.42*exp(-maxf(0,gap)*6))
		if reset or leg.planted or not app.overlay:
			traces[i].clear()
		elif app.overlay:
			traces[i].append(leg.solved)
			if traces[i].size()>50:
				traces[i].remove_at(0)
	hud.refresh()
