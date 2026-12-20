extends Node3D
## Independent inclined test pads. The controller gets the route, IK sees only
## current motion, a remaining turn command and the moving collider.
const Parts = preload("res://demo/parts.gd")
const LENGTH := 3.6
const END := 21.6
const SECTIONS := [0.0,3.6,7.2,10.8,14.4,18.0]
const LABELS := ["30°", "60°", "90°", "120°", "150°", "180°"]
const ANGLES := [30,60,90,120,150,180]
const GRADES := [8,12,16,-8,-12,-16]
const ENTRY := 0.30
const EXIT := 2.90
const GATE := 1.89
const HALF := 0.659
var kit := Parts.new()
var deck := kit.paint("809cb5",0.04,0.72)
var rim := kit.paint("263e57",0.11,0.6)
var line := kit.paint("64fae3",0.04,0.45,0.38)
var ink := kit.paint("486580",0.10,0.6)
var hot := kit.paint("ff762e",0.03,0.48)
var light := kit.paint("ffdd92",0.05,0.57,0.5)
var gate := AnimatableBody3D.new()
var box := CollisionShape3D.new()
var velocity := Vector3.ZERO
var grade_shift := 0
var mirror := false
var reverse_grade := false
var lift_gate := false
var phase := 0.0
var motion_scale := 1.0
var clock := 0.0
var exposed := 0.0
var offset := 0.0
var visuals := false
var pads := Node3D.new()
var rail: Node3D


func angle(i: int) -> float:
	return float(ANGLES[i]) * (1 if (i % 2 == 0) != mirror else -1)


func grade(i: int) -> float:
	return float(GRADES[(i+grade_shift)%3]) * (1 if (i<3) != reverse_grade else -1)


func curvature(i: int, d: float) -> float:
	return deg_to_rad(angle(i))/(EXIT-ENTRY) if d >= ENTRY and d < EXIT else 0.0


func normal(i: int) -> Vector3:
	var along := Basis(Vector3.UP,deg_to_rad(0.5*angle(i))).z
	return (Vector3.UP - along*tan(deg_to_rad(grade(i)))).normalized()


func on_plane(i: int, p: Vector3) -> Vector3:
	var n := normal(i)
	p.y = -n.dot(Vector3(p.x,0,p.z))/n.y
	return p + Vector3.RIGHT * (i*12.0)


func pose(i: int, d: float) -> Transform3D:
	var k := deg_to_rad(angle(i))/(EXIT-ENTRY)
	var yaw := k * clampf(d-ENTRY,0.0,EXIT-ENTRY)
	var b := Basis(Vector3.UP,yaw)
	var p := Vector3((1.0-cos(yaw))/k,0,minf(d,ENTRY)+sin(yaw)/k)
	p += b.z * maxf(0.0,d-EXIT)
	return Transform3D(b,on_plane(i,p))


func edge(i: int,d: float,x: float) -> Vector3:
	var frame := pose(i,d)
	var delta := frame.basis.x*x
	var n := normal(i)
	return frame.origin + delta - Vector3.UP*delta.dot(n)/n.y


func build(visual: bool) -> void:
	visuals = visual
	add_child(pads)
	for i in 6:
		_pad(i)
	gate.collision_layer = 4
	gate.collision_mask = 0
	gate.sync_to_physics = false
	add_child(gate)
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.10,0.20,0.066)
	box.shape = shape
	gate.add_child(box)
	if visual:
		rail = Node3D.new()
		add_child(rail)
		kit.block(rail,Vector3(0,-0.068,0),Vector3(3.80,0.115,0.165),0.018,rim)
		for side: float in [-1,1]:
			kit.block(rail,Vector3(0,-0.011,side*0.059),Vector3(3.75,0.019,0.016),0.006,line)
			kit.block(rail,Vector3(1.875*side,0,0),Vector3(0.077,0.24,0.19),0.016,rim)
			kit.block(rail,Vector3(1.875*side,0.121,0),Vector3(0.077,0.017,0.17),0.005,hot)
		kit.block(gate,Vector3.ZERO,shape.size,0.007,hot)
		for x: float in [-0.468,0.468]:
			kit.block(gate,Vector3(x,0,0),Vector3(0.066,0.201,0.068),0.004,rim)
			kit.block(gate,Vector3(x,0.047,0),Vector3(0.037,0.033,0.070),0.004,light)
		kit.block(gate,Vector3(0,0.096,0),Vector3(0.855,0.01,0.047),0.004,light)


func rebuild() -> void:
	remove_child(pads)
	pads.queue_free()
	pads = Node3D.new()
	add_child(pads)
	for i in 6:
		_pad(i)


func advance_gate(i: int, dt: float, rate: float) -> void:
	# Its clock continues even if the walker stops. Pause freezes both.
	clock += dt*rate*motion_scale
	var t := clock+phase
	var frame := pose(i,GATE)
	var up := normal(i)
	var x := (frame.basis.x - Vector3.UP*frame.basis.x.dot(up)/up.y).normalized()
	var axes := Basis(x,up,x.cross(up))
	if visuals:
		rail.visible = not lift_gate
		rail.transform = Transform3D(axes,frame.origin)
		for j in pads.get_child_count():
			pads.get_child(j).visible = i == j
	var speed := Vector3.ZERO
	if lift_gate:
		offset = 0.0
		var rise := (t-1.10)*0.74
		var fall := (2.33-t)*0.74
		exposed = clampf(minf(rise,fall),-0.015,0.185)
		if exposed > -0.015 and exposed < 0.185:
			speed.y = 0.74 if rise < fall else -0.74
	else:
		exposed = 0.185
		offset = clampf((1.676-t)*1.58,-1.28,1.28)
		if absf(offset) < 1.28:
			speed.x = -1.58
	velocity = axes * speed * rate*motion_scale
	gate.transform = Transform3D(axes,frame.origin + axes*Vector3(offset,exposed-0.10,0))


func _pad(i: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	pads.add_child(body)
	var faces := PackedVector3Array()
	var wall := PackedVector3Array()
	var n := normal(i)
	for j in range(-8,32):
		var a := j*0.15
		var b := a+0.15
		var p := edge(i,a,-HALF)
		var q := edge(i,b,-HALF)
		var r := edge(i,b,HALF)
		var s := edge(i,a,HALF)
		faces.append_array([p,r,q,p,s,r])
		if not visuals:
			continue
		for side: float in [-1,1]:
			var v := edge(i,a,side*HALF)
			var w := edge(i,b,side*HALF)
			if side > 0:
				var tmp := w
				w = v
				v = tmp
			var h := Vector3.UP*0.31
			wall.append_array([w,v-h,v,w,w-h,v-h])
			kit.tube(body,v-Vector3.UP*0.069,w-Vector3.UP*0.069,0.009,line)
			var e := edge(i,a,side*0.625)+n*0.002
			kit.tube(body,e,edge(i,b,side*0.625)+n*0.002,0.009,rim)
			if j%2 == 0:
				kit.tube(body,e,edge(i,a,side*0.52)+n*0.002,0.006,ink)
		if j%2 == 0:
			kit.tube(body,edge(i,a,0)+n*0.003,edge(i,a+0.09,0)+n*0.003,0.009,ink)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	# Slightly overlap coplanar collision patches across seams. The visual
	# triangles share exact edges. Raycasts on a common edge can miss both
	# triangles at large world coordinates due to floating point roundoff.
	var collision := PackedVector3Array()
	for j in range(0,faces.size(),3):
		var center := (faces[j]+faces[j+1]+faces[j+2])/3.0
		for k in 3:
			collision.append(center+(faces[j+k]-center)*1.002)
	shape.set_faces(collision)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	if visuals:
		_mesh(body,faces,deck)
		_mesh(body,wall,rim)
		for d: float in [ENTRY,EXIT]:
			for side: float in [-1,1]:
				kit.tube(body,edge(i,d,0.63*side)+0.004*n,edge(i,d,0.38*side)+0.004*n,0.015,line)
		for d: float in [GATE-0.05,GATE+0.05]:
			kit.tube(body,edge(i,d,-0.649)+n*0.003,edge(i,d,0.649)+n*0.003,0.012,rim)


func _mesh(body: Node3D,vertices: PackedVector3Array,mat: Material) -> void:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in vertices:
		s.add_vertex(p)
	s.generate_normals()
	kit.instance(body,s.commit(),Vector3.ZERO,mat)
