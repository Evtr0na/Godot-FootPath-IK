extends Skeleton3D
## The demo constructs a real Skeleton3D with rigid shell pieces attached to
## bones. Animation drives the base pose only. Contact is handled by modifiers.

const Parts = preload("res://demo/parts.gd")
const IK = preload("res://addons/envelope_ik/envelope_ik_3d.gd")
const Envelope = preload("res://addons/envelope_ik/envelope_3d.gd")
var p := Parts.new()
var pearl := p.paint("d1dbe6", 0.07, 0.4)
var dark := p.paint("1b283d", 0.36, 0.3)
var edge := p.paint("52677b", 0.49, 0.32)
var orange := p.paint("ff6b23", 0.13, 0.29)
var glass := p.paint("09192a", 0.46, 0.18)
var cyan := p.paint("4dfff0", 0.0, 0.3, 1.4)
var hands: Array[IK] = []
var feet: Array[IK] = []
var eyes: Array[MeshInstance3D] = []
var joints := {}
var rest_positions := {}


func _bone(label: String, parent_label: String, rest: Vector3) -> BoneAttachment3D:
	var id := add_bone(label)
	joints[label] = id
	rest_positions[label] = rest
	var offset := rest
	if parent_label != "":
		set_bone_parent(id, joints[parent_label])
		offset -= rest_positions[parent_label]
	set_bone_rest(id, Transform3D(Basis.IDENTITY, offset))
	reset_bone_pose(id)
	var shell := BoneAttachment3D.new()
	shell.name = "Shell_" + label
	add_child(shell)
	shell.bone_name = label
	return shell


func setup(ball: Envelope, pads: Array[Envelope]) -> void:
	build_shell()
	for index in 2:
		var sign_x := float(2 * index - 1)
		var suffix := "_L" if index == 1 else "_R"
		var wrist := _chain("hand" + suffix, ball, Vector3(sign_x, -1.15, -0.65), 0.083)
		wrist.normal_axis = Vector3.RIGHT * sign_x
		wrist.full_distance = 0.035
		wrist.fade_distance = 0.19
		hands.append(wrist)
		var foot := _chain("foot" + suffix, pads[index], Vector3(0.11 * sign_x, 0, 1), 0.115)
		foot.normal_axis = Vector3.UP
		foot.pin_distance = 0.12
		foot.full_distance = 0.03
		feet.append(foot)


func build_shell() -> void:
	var hip := _bone("pelvis", "", Vector3(0, 1.035, 0))
	p.block(hip, Vector3.ZERO, Vector3(0.48, 0.22, 0.294), 0.088, dark)
	p.block(hip, Vector3(0, 0.005, 0.046), Vector3(0.415, 0.218, 0.252), 0.078, pearl)
	p.tube(hip, Vector3.UP * 0.08, Vector3.UP * 0.37, 0.145, edge, 0.175)
	for i in 4:
		p.ring(hip, Vector3.UP * (0.13 + 0.037 * i), 0.15, 0.016, dark)
	var body := _bone("chest", "pelvis", Vector3(0, 1.483, 0))
	p.block(body, Vector3.ZERO, Vector3(0.535, 0.437, 0.365), 0.133, pearl)
	p.block(body, Vector3(0, 0.078, 0.0), Vector3(0.635, 0.285, 0.322), 0.104, pearl)
	p.block(body, Vector3(0, 0.055, 0.173), Vector3(0.29, 0.1, 0.053), 0.026, dark)
	for i in 3:
		p.block(body, Vector3(0.052 * (i - 1), 0.055, 0.203), Vector3(0.034, 0.042, 0.009), 0.004, cyan)
	p.tube(body, Vector3.UP * 0.17, Vector3.UP * 0.335, 0.114, dark)
	p.ring(body, Vector3.UP * 0.258, 0.108, 0.011, orange)
	_head(_bone("head", "chest", Vector3(0, 1.997, 0.023)))
	for index in 2:
		var sign_x := float(2 * index - 1)
		var suffix := "_L" if index == 1 else "_R"
		_arm(sign_x, suffix)
		_leg(sign_x, suffix)


func _chain(tip: String, surface: Envelope, pole: Vector3, radius: float) -> IK:
	var ik := IK.new()
	ik.name = "Envelope_" + tip
	ik.end_bone = tip
	ik.envelopes.append(surface)
	ik.pole_direction = pole
	ik.probe_radius = radius
	add_child(ik)
	return ik


func _head(h: Node3D) -> void:
	p.block(h, Vector3.ZERO, Vector3(0.567, 0.439, 0.471), 0.16, pearl)
	p.block(h, Vector3(0, -0.005, 0.145), Vector3(0.548, 0.335, 0.264), 0.129, dark)
	p.block(h, Vector3(0, -0.006, 0.168), Vector3(0.523, 0.301, 0.237), 0.117, glass)
	for s: float in [-1, 1]:
		eyes.append(p.block(h, Vector3(s * 0.096, 0.003, 0.287), Vector3(0.041, 0.107, 0.017), 0.008, cyan))
		var ear := Vector3(s * 0.268, 0, -0.015)
		p.tube(h, ear, ear + Vector3.RIGHT * s * 0.044, 0.108, dark)
		p.tube(h, ear, ear + Vector3.RIGHT * s * 0.055, 0.087, orange)
		p.tube(h, ear, ear + Vector3.RIGHT * s * 0.058, 0.05, pearl)
		for i in 3:
			p.block(h, Vector3(s * 0.08, 0.219, -0.05 + i * 0.03), Vector3(0.062, 0.006, 0.012), 0.002, edge)


func _link(node: Node3D, v: Vector3, r: float, r2: float, trim: Material) -> void:
	p.tube(node, v * 0.09, v * 0.95, r * 0.63, dark)
	p.tube(node, v * 0.18, v * 0.77, r, pearl, r2)
	p.tube(node, v * 0.14, v * 0.21, r * 0.95, edge, r)
	p.tube(node, v * 0.74, v * 0.8, r2 * 1.015, trim, r2)
	p.tube(node, v * 0.8, v * 0.86, r2 * 0.94, edge, r2 * 0.79)


func _hinge(node: Node3D, s: float, r: float) -> void:
	p.oval(node, Vector3.ZERO, Vector3.ONE * r, dark)
	var end := Vector3.RIGHT * r * s
	p.tube(node, end * 0.54, end * 1.03, r * 0.77, edge)
	p.tube(node, end * 0.88, end * 1.07, r * 0.58, dark)
	p.tube(node, end * 0.94, end * 1.095, r * 0.31, orange)


func _arm(s: float, suffix: String) -> void:
	var a := Vector3(0.369 * s, 1.604, 0.0)
	var b := Vector3(0.565 * s, 1.244, 0.173)
	var c := Vector3(0.235 * s, 1.374, 0.561)
	var upper := _bone("arm" + suffix, "chest", a)
	var lower := _bone("elbow" + suffix, "arm" + suffix, b)
	var hand := _bone("hand" + suffix, "elbow" + suffix, c)
	_link(upper, b - a, 0.094, 0.076, edge)
	_hinge(upper, s, 0.128)
	p.oval(upper, Vector3(0.002 * s, 0.037, -0.007), Vector3(0.136, 0.117, 0.15), orange)
	_hinge(lower, s, 0.087)
	_link(lower, c - b, 0.096, 0.069, orange)
	p.block(hand, Vector3.ZERO, Vector3(0.144, 0.186, 0.156), 0.064, dark)
	p.block(hand, Vector3(s * 0.045, 0, -0.005), Vector3(0.091, 0.16, 0.142), 0.044, pearl)
	for i in 3:
		var finger := p.block(hand, Vector3(-s * 0.011, (i - 1) * 0.054, 0.091),
			Vector3(0.087, 0.049, 0.112), 0.024, edge)
		finger.rotation.y = -s * 0.39
	p.oval(hand, Vector3(-s * 0.022, 0.094, -0.014), Vector3(0.043, 0.035, 0.078), edge)


func _leg(s: float, suffix: String) -> void:
	var a := Vector3(0.164 * s, 1.035, 0)
	var b := Vector3(0.238 * s, 0.562, 0.133)
	var c := Vector3(0.25 * s, 0.115, -0.015)
	var upper := _bone("thigh" + suffix, "pelvis", a)
	var lower := _bone("knee" + suffix, "thigh" + suffix, b)
	var foot := _bone("foot" + suffix, "knee" + suffix, c)
	_hinge(upper, s, 0.101)
	_link(upper, b - a, 0.125, 0.098, dark)
	_hinge(lower, s, 0.107)
	_link(lower, c - b, 0.104, 0.079, orange)
	p.block(lower, Vector3(0, -0.025, 0.089), Vector3(0.151, 0.161, 0.077), 0.038, pearl)
	p.oval(foot, Vector3.ZERO, Vector3.ONE * 0.081, dark)
	p.block(foot, Vector3(0, -0.081, 0.054), Vector3(0.228, 0.068, 0.394), 0.028, dark)
	p.block(foot, Vector3(0, -0.025, 0.066), Vector3(0.221, 0.112, 0.377), 0.054, pearl)
	p.block(foot, Vector3(0, -0.053, 0.252), Vector3(0.099, 0.02, 0.01), 0.004, orange)


func animate(t: float, look: Vector3) -> void:
	var hip: int = joints["pelvis"]
	var breathe := sin(t * 2.3)
	set_bone_pose_position(hip, get_bone_rest(hip).origin + Vector3(0.016 * sin(t), 0.012 * breathe, 0))
	set_bone_pose_rotation(joints["chest"], Quaternion(Vector3.UP, sin(t * 0.89) * 0.06))
	var head := Basis(Vector3.UP, clampf(look.x * 0.65, -0.5, 0.5))
	head *= Basis(Vector3.RIGHT, clampf((2.0 - look.y) * 0.47, -0.2, 0.46))
	set_bone_pose_rotation(joints["head"], head.get_rotation_quaternion())
	for eye in eyes:
		eye.scale.y = 1.0 - 0.91 * pow(maxf(cos(t * 1.7 + 2.3), 0.0), 240)
