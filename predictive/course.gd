extends Node3D
## The controller knows the route, but the IK module only sees physics.
const Parts = preload("res://demo/parts.gd")
const SECTIONS := [0.0, 3.30, 7.50, 11.70, 16.50, 20.75]
const LABELS := ["跨越障碍", "上楼梯", "下楼梯", "上斜坡", "下斜坡", "平地行走"]
const END := 23.32
var kit := Parts.new()
var deck := kit.paint("8196ad", 0.03, 0.74)
var wall := kit.paint("314359", 0.11, 0.62)
var edging := kit.paint("536d86", 0.10, 0.7)
var orange := kit.paint("ff7937", 0.02, 0.51)
var seam := kit.paint("9dc2d0", 0.15, 0.51)
var strip := kit.paint("6cffe1", 0.05, 0.4, 0.45)
var blocks: Array[StaticBody3D] = []
var graphics := true


func build(visual: bool) -> void:
	graphics = visual
	_slab(-6, 3.9, 0, 0)
	for z: float in [0.9, 2.7]:
		blocks.append(_slab(z - 0.055, z + 0.055, 0.185, 0.185, true))
	for i in 5:
		var h := (i+1) * 0.15
		_slab(3.9 + i*0.6, 4.5 + i*0.6, h, h)
	_slab(6.9, 8.1, 0.75, 0.75)
	for i in 5:
		var h := (4-i) * 0.15
		_slab(8.1 + i*0.6, 8.7 + i*0.6, h, h)
	_slab(11.1, 12.3, 0, 0)
	_slab(12.3, 15.3, 0, 0.81)
	_slab(15.3, 17.1, 0.81, 0.81)
	_slab(17.1, 20.1, 0.81, 0)
	_slab(20.1, 28.5, 0, 0)


func _slab(start: float, finish: float, low: float, high: float, hurdle := false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 2 if hurdle else 1
	body.collision_mask = 0
	var thickness := low if hurdle else 0.43
	var width := 1.16 if hurdle else 1.62
	var size := Vector3(width, thickness, Vector2(finish - start, high - low).length())
	body.position = Vector3(0, (low + high)*0.5, (start + finish)*0.5)
	body.rotation.x = -atan2(high - low, finish - start)
	add_child(body)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position.y = -0.5 * thickness
	body.add_child(collision)
	if not graphics:
		return body
	if hurdle:
		kit.block(body, collision.position, size, 0.012, orange)
		for x: float in [-0.5, 0.5]:
			kit.block(body, Vector3(x, -0.5 * thickness, 0), Vector3(0.068, thickness+0.008, size.z+0.005), 0.007, wall)
		return body
	var span := size.z
	kit.block(body, Vector3(0,-0.235,0), Vector3(width-0.045, 0.39, span-0.006), 0.024, wall)
	kit.block(body, Vector3(0,-0.037,0), Vector3(width,0.074,span-0.003), 0.012, deck)
	for side: float in [-1,1]:
		kit.block(body, Vector3(0.771*side,0.001,0), Vector3(0.035,0.002,span-0.03), 0.0009, edging)
		kit.block(body, Vector3(0.788*side,-0.11,0), Vector3(0.006,0.012,span-0.046), 0.002, strip)
		kit.block(body, Vector3(0.786*side,-0.368,0), Vector3(0.007,0.031,span-0.04), 0.003, edging)
	var count := maxi(1, roundi(span / 0.6))
	for k in count:
		var z := (float(k)/count-0.5)*span
		if k > 0:
			kit.block(body, Vector3(0, 0.0005, z), Vector3(1.54,0.001,0.006), 0.0004, edging)
		for sign_x: float in [-1, 1]:
			kit.block(body, Vector3(0.668*sign_x, 0.001,z+0.06), Vector3(0.103,0.002,0.016), 0.0008, edging)
			kit.block(body, Vector3(0.789*sign_x,-0.238,z+0.105), Vector3(0.014,0.115,0.023),0.005, seam)
	if span < 0.65:
		kit.block(body, Vector3(0,0.001, -span * 0.5+0.024), Vector3(1.5,0.003,0.035), 0.001, orange)
	return body
