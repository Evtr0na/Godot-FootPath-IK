extends Node3D
## Six alternating quarter circles with real radial obstacles and wedge treads.
## The route belongs to the character controller, never to the IK solver.
const Parts = preload("res://demo/parts.gd")
const LENGTH := 3.6
const RADIUS := LENGTH / (PI*0.5)
const SECTIONS := [0.0, 3.6, 7.2, 10.8, 14.4, 18.0]
const LABELS := ["左转跨障", "右转跨障", "左转上楼", "右转上楼", "左转下楼", "右转下楼"]
const END := 21.6
const HALF := 0.81
const WALL := 0.42
var kit := Parts.new()
var deck := kit.paint("829bb2", 0.03, 0.74)
var wall := kit.paint("2a405a", 0.11, 0.62)
var orange := kit.paint("ff7937", 0.02, 0.51)
var strip := kit.paint("6cffe1", 0.05, 0.4, 0.45)
var graphics := false


static func section_at(d: float) -> int:
	return clampi(floori(d/LENGTH), 0, 5)


static func curvature(d: float) -> float:
	return (1.0 if section_at(d) % 2 == 0 else -1.0) / RADIUS


static func pose(d: float) -> Transform3D:
	var k := section_at(d)
	var turn := curvature(d)
	var a := PI*0.5 if k % 2 == 1 else 0.0
	var b := a + (d - k*LENGTH) * turn
	var origin := Vector3(k*RADIUS,0,k*RADIUS)
	origin += Vector3(cos(a)-cos(b),0,sin(b)-sin(a)) / turn
	return Transform3D(Basis(Vector3.UP,b), origin)


func build(visual: bool) -> void:
	graphics = visual
	var level := 0.0
	_floor(-1.4,0,level,false)
	for k in 6:
		var s := k * LENGTH
		if k < 2:
			_floor(s,s+LENGTH,level,false)
			for offset: float in [1.29,3.09]:
				_hurdle(s+offset)
		else:
			var cursor := s
			var rise := 0.15 if k < 4 else -0.15
			for i in 4:
				var edge := s+1.28+0.6*i
				_floor(cursor,edge,level,i>0)
				cursor = edge
				level += rise
			_floor(cursor,s+LENGTH,level,true)
	_floor(END,END+1.5,0,false)


func _hurdle(d: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.transform = pose(d)
	add_child(body)
	var box := BoxShape3D.new()
	box.size = Vector3(1.25,0.185,0.08)
	var cs := CollisionShape3D.new()
	cs.position.y = 0.0925
	cs.shape = box
	body.add_child(cs)
	if graphics:
		kit.block(body,cs.position,box.size,0.009,orange)
		for x: float in [-0.535,0.535]:
			kit.block(body, Vector3(x,0.093,0), Vector3(0.056,0.189,0.085), 0.007, wall)


func _floor(s: float, e: float, y: float, step: bool) -> void:
	# Adjacent wedges share the same boundary coordinates and top height.
	var n := ceili((e-s)/0.225)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var faces := PackedVector3Array()
	for j in n:
		var a := pose(lerpf(s,e,float(j)/n))
		var b := pose(lerpf(s,e,float(j+1)/n))
		var top := [a * Vector3(-HALF,y,0), b * Vector3(-HALF,y,0),
			b * Vector3(HALF,y,0), a * Vector3(HALF,y,0)]
		_quad(faces,top[0],top[1],top[2],top[3])
		for i in 4:
			if (i == 1 and j < n-1) or (i == 3 and j > 0):
				continue
			var p: Vector3 = top[i]
			var q: Vector3 = top[(i+1)%4]
			_quad(faces,q,p,p-Vector3.UP*WALL,q-Vector3.UP*WALL)
			if graphics:
				_panel(body,q,p,p-Vector3.UP*WALL,q-Vector3.UP*WALL,wall)
		if not graphics:
			continue
		_panel(body,top[0],top[1],top[2],top[3],deck)
		for side: float in [-1,1]:
			var offset := Vector3(0.785*side,y+0.002,0)
			_line(body,a*offset,b*offset,0.017,wall)
			offset = Vector3(0.812*side,y-0.11,0)
			_line(body,a*offset,b*offset,0.013,strip)
			offset = Vector3(0.812*side,y-0.057,0)
			_line(body,a*offset,b*offset,0.047,deck)
	if graphics:
		var xform := pose(s+0.022)
		_line(body,xform*Vector3(-0.75,y+0.001,0),xform*Vector3(0.75,y+0.001,0),0.022 if step else 0.008,orange if step else wall)
		for i in range(ceili((e-s)/0.30)):
			var t := pose(s+0.08+0.30*i)
			for side: float in [-1,1]:
				_line(body,t*Vector3(0.61*side,y+0.002,0),t*Vector3(0.72*side,y+0.002,0),0.009,wall)
	var geom := ConcavePolygonShape3D.new()
	geom.backface_collision = true
	geom.set_faces(faces)
	var shape := CollisionShape3D.new()
	shape.shape = geom
	body.add_child(shape)


func _quad(out: PackedVector3Array, a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	out.append_array([a,c,b, a,d,c])


func _panel(body: Node3D,a: Vector3,b: Vector3,c: Vector3,d: Vector3,mat: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point: Vector3 in [a,c,b,a,d,c]:
		surface.add_vertex(point)
	surface.generate_normals()
	kit.instance(body,surface.commit(),Vector3.ZERO,mat)


func _line(body: Node3D, a: Vector3,b: Vector3,diameter: float,mat: Material) -> void:
	kit.tube(body,a,b,diameter/2.0,mat)
