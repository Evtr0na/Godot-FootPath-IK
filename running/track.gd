extends Node3D
## A solid inclined running lane. The deck and sliding bar have separate
## physics bodies. Neither the skeleton nor the camera is parented to them.
const Parts = preload("res://demo/parts.gd")
const ENTRY := 0.80
const EXIT := 7.00
const BAR := 4.68
const HALF := 0.865
const ANGLES := [30,60,90,120,150,180]
const PITCH := [8,-12,16,-8,12,-16]
var angle := 0.0
var grade := 0.0
var k := 0.0
var normal := Vector3.UP
var deck := AnimatableBody3D.new()
var rail := AnimatableBody3D.new()
var gate := CollisionShape3D.new()
var floor_shape := CollisionShape3D.new()
var art: Node3D
var towers: Node3D
var kit := Parts.new()
var top := kit.paint("89a6bd",0.06,0.61)
var rim := kit.paint("233950",0.12,0.6)
var mark := kit.paint("435e77",0.08,0.6)
var aqua := kit.paint("45fdd3",0.08,0.53,0.34)
var gold := kit.paint("ff752d",0.05,0.46)
var yellow := kit.paint("ffe9a0",0.07,0.4,0.25)
var world_mark := kit.paint("38516a",0.15,0.67)
var bar_frame := Transform3D.IDENTITY
var bar_speed := Vector3.ZERO
var deck_speed := Vector3.ZERO
var moving := true
var height := 0.0
var shift := 0.0
var visual := false
var phase := 0.0


func build(show_art: bool) -> void:
	visual = show_art
	for body in [deck,rail]:
		body.sync_to_physics = false
		body.collision_mask = 0
		add_child(body)
	deck.collision_layer = 1
	rail.collision_layer = 4
	deck.add_child(floor_shape)
	rail.add_child(gate)
	var box := BoxShape3D.new()
	box.size = Vector3(1.36,0.205,0.078)
	gate.shape = box
	if visual:
		kit.block(rail,Vector3.ZERO,box.size,0.008,gold)
		kit.block(rail,Vector3(0,0.10,0),Vector3(1.16,0.008,0.056),0.002,yellow)
		for x: float in [-0.598,0.598]:
			kit.block(rail,Vector3(x,0,0),Vector3(0.07,0.207,0.080),0.003,rim)


func pose(s: float) -> Transform3D:
	var a := clampf(s-ENTRY,0,EXIT-ENTRY)*k
	var basis := Basis(Vector3.UP,a)
	var p := Vector3((1.0-cos(a))/k,0.0,minf(s,ENTRY)+sin(a)/k)
	p += basis.z * maxf(s-EXIT,0.0)
	p.y = -p.dot(normal)/normal.y
	return Transform3D(basis,p)


func edge(s: float,x: float) -> Vector3:
	var f := pose(s)
	var lateral := f.basis.x*x
	lateral.y = -lateral.dot(normal)/normal.y
	return f.origin+lateral


func configure(yaw_degrees: float, slope_degrees: float) -> void:
	angle = yaw_degrees
	grade = slope_degrees
	k = deg_to_rad(angle)/(EXIT-ENTRY)
	var forward := Basis(Vector3.UP,deg_to_rad(angle)*0.5).z
	normal = (Vector3.UP-forward*tan(deg_to_rad(grade))).normalized()
	var axis := (edge(BAR,1)-edge(BAR,0)).normalized()
	bar_frame = Transform3D(Basis(axis,normal,axis.cross(normal)),edge(BAR,0))
	if visual:
		if art:
			art.free()
			towers.free()
		art = Node3D.new()
		towers = Node3D.new()
		deck.add_child(art)
		add_child(towers)
	var faces := PackedVector3Array()
	var walls := PackedVector3Array()
	var collision := PackedVector3Array()
	for j in range(-16,53):
		var a := j*0.2
		var b := a+0.2
		var p := edge(a,-HALF)
		var q := edge(b,-HALF)
		var r := edge(b,HALF)
		var s := edge(a,HALF)
		faces.append_array([p,r,q,p,s,r])
		# Overlap the physical wedges slightly along shared boundaries.
		var mid := (p+q+r+s)*0.25
		for v: Vector3 in [p,r,q,p,s,r]:
			collision.append(mid+(v-mid)*1.002)
		if visual:
			for side: float in [-1,1]:
				var u := edge(a,side*HALF)
				var v := edge(b,side*HALF)
				if side>0:
					var old := u
					u = v
					v = old
				var h := Vector3.UP*0.28
				walls.append_array([v,u-h,u,v,v-h,u-h])
				kit.tube(art,u-h*0.29,v-h*0.29,0.013,aqua)
				kit.tube(art,u-h*0.59,v-h*0.59,0.025,mark)
				var line := edge(a,side*0.822)+normal*0.003
				kit.tube(art,line,edge(b,side*0.822)+normal*0.003,0.01,rim)
				if j%2==0:
					kit.tube(art,line,edge(a,side*(0.64 if j%4==0 else 0.73))+normal*0.003,0.007,mark)
			if j%3==0:
				kit.tube(art,p.lerp(s,0.5)+normal*0.003,edge(a+0.2,0)+normal*0.003,0.01,mark)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(collision)
	floor_shape.shape = shape
	if visual:
		_mesh(faces,top)
		_mesh(walls,rim)
		for d: float in [BAR-0.061,BAR+0.061]:
			kit.tube(art,edge(d,-HALF)+normal*0.003,edge(d,HALF)+normal*0.003,0.015,rim)
		# Fixed guide posts make the deck's motion visible in world space.
		for i in range(-1,6):
			var p := edge(1.8*i,1.54)
			kit.tube(towers,p-Vector3.UP*2.4,p+Vector3.UP*0.45,0.062,world_mark)
			for tick in range(-3,4):
				var q := p+Vector3.UP*0.13*tick
				kit.tube(towers,q,q+Vector3.UP*0.022,0.070,aqua if tick==0 else mark)
			kit.oval(towers,p+Vector3.UP*0.46,Vector3.ONE*0.068,aqua)


func _mesh(vertices: PackedVector3Array, material: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in vertices:
		surface.add_vertex(v)
	surface.generate_normals()
	kit.instance(art,surface.commit(),Vector3.ZERO,material)


func move_at(t: float) -> void:
	var a := t+phase
	var travel := Vector3(0.44*sin(1.63*a),0.19*sin(2.4*a),0.24*sin(1.8*a))
	var rotation_y := 0.083*sin(1.55*a)
	deck.transform = Transform3D(Basis(Vector3.UP,rotation_y),travel) if moving else Transform3D.IDENTITY
	deck_speed = Vector3(0.44*1.63*cos(1.63*a),0.19*2.4*cos(2.4*a),0.24*1.8*cos(1.8*a)) if moving else Vector3.ZERO
	shift = 0.32*sin(3.25*a)
	height = 0.133+0.058*sin(4.4*a+0.3)
	var gate_world := deck.transform*bar_frame
	rail.transform = gate_world.translated_local(Vector3(shift,height-0.1025,0))
	deck.force_update_transform()
	rail.force_update_transform()
	# The predictor runs in the deck frame, so supply the relative velocity.
	bar_speed = gate_world.basis*Vector3(1.04*cos(3.25*a),0.2552*cos(4.4*a+0.3),0)
