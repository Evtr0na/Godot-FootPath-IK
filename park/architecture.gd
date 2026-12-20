extends Node3D
const Parts = preload("res://demo/parts.gd")
var p := Parts.new()
var ink := p.paint("273c56",0,0.78)
var white := p.paint("e5ebf1",0,0.69)
var face := p.paint("c5cfdd",0,0.65)
var cool := p.paint("9aacbf",0,0.7)
var mats := []
var font: Font
var grid := ShaderMaterial.new()


func setup(colors: Array,starts: Array,titles: Array) -> void:
	font = load("res://park/lettering.otf") if ResourceLoader.exists("res://park/lettering.otf") else ThemeDB.fallback_font
	for c in colors:
		mats.append(p.paint(c,0,0.5))
	grid.shader = Shader.new()
	grid.shader.code = """
shader_type spatial;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec2 xy=world.xz;
	vec2 aa=max(fwidth(xy),vec2(0.001));
	vec2 g=abs(fract(xy-0.5)-0.5);
	vec2 line=1.-smoothstep(vec2(0.0),aa*1.1+0.010,g);
	vec2 bold=abs(fract(xy/5.0-0.5)-0.5)*5.;
	vec2 tick=1.-smoothstep(vec2(0.01),aa+0.02,bold);
	float a=max(line.x,line.y)*0.19+max(tick.x,tick.y)*0.13;
	float crosshair=max(tick.x*step(bold.y,0.13),tick.y*step(bold.x,0.13));
	vec3 col=mix(vec3(0.73,0.78,0.84),vec3(0.18,0.29,0.46),a+crosshair*0.47);
	float rim=max(abs(xy.x),abs(xy.y));
	ALBEDO=col*(1.-smoothstep(17.6,18.,rim)*0.25);
	ROUGHNESS=0.83;
}"""
	for n in 6:
		var start: Vector3 = starts[n]
		var c: Material = mats[n]
		var b := Node3D.new()
		add_child(b)
		b.position = start
		var d := 10.3 if n<3 else 10.8
		for sign_x: float in [-1,1]:
			var x := sign_x*3.33
			p.block(b,Vector3(x,0.006,-d/2),Vector3(0.045,0.009,d),0,c)
			for z in 11:
				p.block(b,Vector3(x-0.09*sign_x,0.007,-z),Vector3(0.21,0.01,0.04),0,c)
			for j in 3:
				var stripe := p.block(b,Vector3(0.245*sign_x,0.006,-1.50-0.31*j),Vector3(0.54,0.01,0.12),0,c)
				stripe.rotation.y = -sign_x*0.45
		_mark(b,"%02d" % (n+1),Vector3(-2.50,0.013,-1.12),0.014,c.albedo_color)
		_mark(b,titles[n],Vector3(2.19,0.012,-1.21),0.0047,ink.albedo_color)
		p.block(b,Vector3(2.19,0.008,-0.76),Vector3(1.75,0.009,0.065),0,c)
		p.ring(b,Vector3(0,0.005,0),0.94,0.024,c)
	# Perimeter parapet and raised modular backdrop, outside the play area.
	for side in 4:
		var parent := Node3D.new()
		add_child(parent)
		parent.rotation.y = PI/2*side
		p.block(parent,Vector3(0,0.45,-18.14),Vector3(36.3,0.9,0.28),0.02,face)
		p.block(parent,Vector3(0,0.89,-18.14),Vector3(36.3,0.08,0.29),0.012,ink)
		for i in range(-4,5):
			var h := 2.45+0.64*cos(i*4.3+side)
			p.block(parent,Vector3(i*4.0,h*0.5,-19.35),Vector3(3.94,h,1.8),0.018,white)
			p.block(parent,Vector3(i*4.0,0.41,-17.995),Vector3(0.48,0.065,0.02),0,cool)
			var city := 4.0+5.0*absf(sin(i*2.54+side*0.37))
			if not OS.has_feature("web") or i%2==0:
				p.block(parent,Vector3(i*7.0,0,-30+sin(i)*2.0),Vector3(6,city*1.4,5),0,face).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var wall := Vector3(0,2.32,-18.62)
		p.block(parent,wall,Vector3(9.4,2.54,0.54),0.016,white)
		_mark(parent,"F O O T P A T H    /    0%d" % (side+1),wall+Vector3(0,0.15,0.285),0.007,ink.albedo_color,false)
		p.block(parent,wall+Vector3(0,-0.58,0.277),Vector3(7.5,0.065,0.02),0,mats[side])


func _mark(parent: Node3D,value: String,pos: Vector3,pixel: float,color: Color,flat := true) -> void:
	var label := Label3D.new()
	label.font = font
	label.font_size = 86
	label.pixel_size = pixel
	label.outline_size = 0
	label.text = value
	label.modulate = color
	label.position = pos
	label.rotation.x = -PI*0.5 if flat else 0.0
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	parent.add_child(label)


func decorate(s,zone: int,h: float) -> void:
	var b: Node3D = s.body
	var w: float = s.half.x*2
	var d: float = s.half.z*2
	var c: Material = mats[zone]
	if s.kind=="ground":
		p.block(b,Vector3.DOWN*0.015,Vector3(w,h,d),0,grid).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	if s.kind in ["bar","slider"]:
		p.block(b,Vector3.DOWN*h*0.5,Vector3(w,h,d),0.014,mats[0])
		for side: float in [-1,1]:
			p.block(b,Vector3(side*(w*0.5-0.12),-h*0.5,0),Vector3(0.245,h+0.006,d+0.006),0.01,ink)
			for j in 3:
				p.block(b,Vector3(side*(w*0.5-0.35-j*0.18),-h*0.5,0),Vector3(0.088,h+0.004,d+0.004),0.003,white)
		if s.kind=="bar":
			_mark(b,"%d cm" % roundi(s.frame.origin.y*100),Vector3(-2.77,-s.frame.origin.y+0.013,0),0.0032,ink.albedo_color)
		return
	if s.kind=="ramp":
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		var v := PackedVector3Array()
		for x: float in [-w/2,w/2]:
			for z: float in [-d/2,d/2]:
				v.append(Vector3(x,-h,z))
				v.append(Vector3(x,-s.slope*z,z))
		for i in [1,5,7,1,7,3, 0,1,3,0,3,2, 4,6,7,4,7,5, 0,4,5,0,5,1, 2,3,7,2,7,6]:
			surface.add_vertex(v[i])
		surface.generate_normals()
		p.instance(b,surface.commit(),Vector3.ZERO,white)
		var trim := Node3D.new()
		b.add_child(trim)
		trim.rotation.x = atan(s.slope)
		var length := d/cos(trim.rotation.x)
		for side: float in [-1,1]:
			p.block(trim,Vector3(side*(w/2-0.145),0.002,0),Vector3(0.165,0.008,length),0,c)
		_mark(trim,"%d°" % roundi(absf(rad_to_deg(trim.rotation.x))),Vector3(0,0.014,0),0.010,c.albedo_color)
		return
	p.block(b,Vector3.DOWN*h*0.5,Vector3(w,h,d),0.014,white if s.kind!="wall" else face)
	match s.kind:
		"step":
			for edge: float in [-1,1]:
				p.block(b,Vector3(0,0.002,edge*(d*0.5-0.025)),Vector3(w-0.04,0.008,0.045),0,c)
				p.block(b,Vector3(edge*(w*0.5-0.125),0.003,0),Vector3(0.2,0.009,d-0.024),0,c)
		"pad":
			p.block(b,Vector3(-0.295,0.002,-0.39),Vector3(0.27,0.006,0.07),0,c)
			p.block(b,Vector3(0,-0.024,0),Vector3(w+0.003,0.032,d+0.003),0.006,c)
		"beam","deck":
			for side: float in [-1,1]:
				p.block(b,Vector3(side*(w*0.5-0.06),0.004,0),Vector3(0.08,0.007,d-0.04),0,c)
				p.block(b,Vector3(0,0.004,side*(d*0.5-0.06)),Vector3(w-0.04,0.007,0.08),0,c)
			p.block(b,Vector3.DOWN*0.067,Vector3(w+0.009,0.054,d+0.009),0.01,c)
			if s.kind=="deck":
				p.ring(b,Vector3.UP*0.005,1.77,0.024,c)
				p.ring(b,Vector3.UP*0.005,0.6,0.02,c)
		"wall":
			p.block(b,Vector3(0,-0.135,0),Vector3(w+0.008,0.161,d+0.008),0.014,c)
			for side: float in [-1,1]:
				p.block(b,Vector3(side*(w/2-0.1),-h*0.5,0),Vector3(0.124,h+0.007,d+0.015),0.01,c)
