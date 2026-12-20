extends Node3D
## Height fields with solid sides, shared by the player sweep, sole probes,
## rendered meshes and Godot collision shapes. Y is the height at the centre.
const Art = preload("res://park/architecture.gd")
const START := [Vector3(0,0,12.4),Vector3(-10,0,12.4),Vector3(10,0,12.4),
	Vector3(-10,0,-3.6),Vector3(0,0,-3.6),Vector3(10,0,-3.6)]
const TITLES := ["连续低栏","双向楼梯","组合斜坡","错落方块","急转绕桩","移动平台"]
const COLORS := ["ff762b","247df1","05ab93","905de5","e74757","008eae"]
const RADIUS := 0.36
const STEP_UP := 0.28
const LIMIT := 18.0
const BAR_H := 0.26

class Patch:
	var body: PhysicsBody3D
	var half: Vector3
	var slope := 0.0
	var inv: Transform3D
	var frame: Transform3D
	var normal := Vector3.UP
	var moving := false
	var kind: String
	var shape := CollisionShape3D.new()
	var velocity := Vector3.ZERO
	var radius: float

	func update_pose(p: Vector3, yaw: float) -> void:
		frame = Transform3D(Basis(Vector3.UP,yaw),p)
		body.transform = frame
		inv = frame.affine_inverse()
		normal = frame.basis*Vector3(0,1,slope).normalized()

	func inside(v: Vector3) -> bool:
		return absf(v.x)<=half.x+0.00001 and absf(v.z)<=half.z+0.00001

	func top(v: Vector3) -> float:
		return frame.origin.y-slope*v.z

var solids: Array[Patch] = []
var near: Array[Patch] = []
var bars: Array[Patch] = []
var deck: Patch
var slider: Patch
var art: Art
var deck_delta := Transform3D.IDENTITY
var frozen := false
var elapsed := 0.0


func _block(kind: String,p: Vector3,w: float,d: float,zone: int,yaw := 0.0,slope := 0.0) -> Patch:
	var s := Patch.new()
	s.kind = kind
	s.slope = slope
	s.half = Vector3(w*0.5,0,d*0.5)
	s.radius = s.half.length()
	s.moving = kind in ["deck","slider"]
	if s.moving:
		var k := AnimatableBody3D.new()
		k.sync_to_physics = false
		s.body = k
	else:
		s.body = StaticBody3D.new()
	s.body.name = kind.capitalize()
	add_child(s.body,true)
	s.body.collision_mask = 0
	var rail := kind in ["bar","slider"]
	s.body.collision_layer = 4 if rail else (2 if kind=="wall" else 1)
	s.update_pose(p,yaw)
	s.body.add_child(s.shape)
	var h := BAR_H if rail else (0.30 if kind=="deck" else p.y+0.03)
	if is_zero_approx(slope):
		var box := BoxShape3D.new()
		box.size = Vector3(w,h,d)
		s.shape.shape = box
		s.shape.position.y = -h*0.5
	else:
		var wedge := ConvexPolygonShape3D.new()
		var vertices := PackedVector3Array()
		for x: float in [-w*0.5,w*0.5]:
			for z: float in [-d*0.5,d*0.5]:
				vertices.append(Vector3(x,-h,z))
				vertices.append(Vector3(x,-z*slope,z))
		wedge.points = vertices
		wedge.margin = 0.001
		s.shape.shape = wedge
	if rail:
		bars.append(s)
	elif kind!="ground":
		solids.append(s)
	if art:
		art.decorate(s,zone,h)
	return s


func build(visual: bool) -> void:
	if visual:
		art = Art.new()
		add_child(art)
		art.setup(COLORS,START,TITLES)
	_block("ground",Vector3.ZERO,36,36,-1)
	for i in 3:
		_block("bar",Vector3(0,0.10+i*0.06,8.8-i*2.5),4.6,0.15,0)
	# Six risers at both ends with a 1.6 m landing.
	for j: float in [-1,1]:
		for i in 6:
			_block("step",Vector3(-10,0.16*(i+1),5+j*(3.44-i*0.48)),4.8,0.48,1)
	_block("step",Vector3(-10,0.96,5),4.8,1.6,1)
	# A shallow approach, level crest and a steeper descent.
	var rise := tan(deg_to_rad(12.0))*4.0
	var runout := rise/tan(deg_to_rad(20.0))
	_block("ramp",Vector3(10,rise*0.5,7),4.8,4.0,2,0,rise/4.0)
	_block("step",Vector3(10,rise,4.15),4.8,1.7,2)
	_block("ramp",Vector3(10,rise*0.5,3.3-runout*0.5),4.8,runout,2,0,-rise/runout)
	for j in 6:
		for i in 5:
			var h := 0.055+0.042*((i*3+j*2+i*j)%5)
			_block("pad",Vector3(-10+(i-2)*1.18,h,-7.5-j*1.22),1.05,1.04,3)
	for j in 4:
		var side := -1.0 if j%2==0 else 1.0
		_block("wall",Vector3(side*1.25,1.38+0.13*(j%2),-7.6-j*2.25),3.9,0.54,4,side*0.18)
	deck = _block("deck",Vector3(10,0.165,-10.2),5,5,5)
	slider = _block("slider",Vector3(10,0.30,-10.2),3.7,0.125,5)
	# Extra challenges along the outside return lanes.
	for side: float in [-1,1]:
		_block("beam",Vector3(side*15.4,0.21,5.2),0.62,6.8,2,side*0.17)
		for i in 3:
			_block("wall",Vector3(side*(14.8+i%2),0.48+0.32*i,-6-i*3.2),1.25,1.25,4,0.4*i)
	advance(0.0)


func advance(dt: float) -> void:
	if not frozen:
		elapsed += dt
	var t := elapsed
	var old := deck.frame
	deck.update_pose(Vector3(10+1.24*sin(t*1.17),0.165+0.074*sin(t*1.56),-10.2+0.45*sin(t*0.91)),0.165*sin(t))
	deck_delta = deck.frame*old.affine_inverse()
	var start := slider.frame.origin
	slider.update_pose(deck.frame*Vector3(0.35*sin(2.2*t),0.14+0.069*sin(3.1*t),0.40*sin(1.6*t)),0.165*sin(t))
	slider.velocity = (slider.frame.origin-start)/dt if dt>0 else Vector3.ZERO
	deck.body.force_update_transform()
	slider.body.force_update_transform()


func gather(p: Vector3) -> void:
	near.clear()
	for s in solids:
		if (s.frame.origin-p).length_squared()<pow(s.radius+4.0,2):
			near.append(s)


func sample(p: Vector3,ceiling := INF) -> Dictionary:
	var best := 0.0
	var patch: Patch
	for s in near:
		if s.kind=="wall":
			continue
		var local := s.inv*p
		if not s.inside(local):
			continue
		var h := s.top(local)
		if h>best and h<=ceiling:
			best = h
			patch = s
	return {"position":Vector3(p.x,best,p.z),"normal":patch.normal if patch else Vector3.UP,"patch":patch}


# The side of a high stair or ramp also blocks entry. Keep tangential motion
# when sliding along walls. Displacement per tick is < 0.09 m at full speed.
func slide(p: Vector3) -> Vector3:
	for pass_id in 3:
		for s in near:
			var v := s.inv*p
			if absf(v.x)>s.half.x+RADIUS or absf(v.z)>s.half.z+RADIUS:
				continue
			var q := Vector3(clampf(v.x,-s.half.x,s.half.x),0,clampf(v.z,-s.half.z,s.half.z))
			if s.kind!="wall" and s.top(q)<=p.y+STEP_UP:
				continue
			var edge := Vector3(v.x,0,v.z)-q
			var dist := edge.length()
			if dist>0.00001 and dist<RADIUS:
				p += s.frame.basis*edge*(RADIUS/dist-1.0)
	var bound := LIMIT-RADIUS
	return p.clamp(Vector3(-bound,-1,-bound),Vector3(bound,4,bound))


func zone_at(p: Vector3) -> int:
	var i := 0 if absf(p.x)<5 else (1 if p.x<0 else 2)
	if p.z< -1.5:
		i = [4,3,5][i]
	return i


# Keep the oriented toes on the player's side of tall blockers. Use the
# radius along each local wall axis, so glancing approaches can slide.
func wall_offset(sole: Transform3D,root: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for s in near:
		if s.kind!="wall":
			continue
		var shoe := s.inv.basis*sole.basis
		var radius := shoe.x.abs()*0.114+shoe.z.abs()*0.197
		var center := s.inv*(sole*Vector3(0,0,0.054)+push)
		var extent := s.half+radius+Vector3(0.012,0,0.012)
		if absf(center.x)>=extent.x or absf(center.z)>=extent.z:
			continue
		var v := s.inv*root
		if absf(v.x)-s.half.x>absf(v.z)-s.half.z:
			push += s.frame.basis.x*(signf(v.x)*extent.x-center.x)
		else:
			push += s.frame.basis.z*(signf(v.z)*extent.z-center.z)
	return push
