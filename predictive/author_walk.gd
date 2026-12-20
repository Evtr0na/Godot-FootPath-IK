extends SceneTree
## Regenerate the bundled, terrain-independent keyframed walk cycle.
## godot --headless --script res://predictive/author_walk.gd
const Robot = preload("res://demo/robot.gd")
const IK = preload("res://addons/envelope_ik/two_bone.gd")
const LENGTH := 1.10
const KEYS := 120
var player_clip := Animation.new()
var tracks := {}
var rig := Robot.new()


func key(name: String, type: int, t: float, value: Variant) -> void:
	var id := name + str(type)
	if not tracks.has(id):
		var track := player_clip.add_track(type)
		player_clip.track_set_path(track, NodePath("Walker:" + name))
		tracks[id] = track
	player_clip.track_insert_key(tracks[id], t, value)


func _initialize() -> void:
	call_deferred("write_walk")


func write_walk() -> void:
	root.add_child(rig)
	rig.build_shell()
	player_clip.length = LENGTH
	player_clip.loop_mode = Animation.LOOP_LINEAR
	player_clip.resource_name = "Forward"
	for i in KEYS + 1:
		var u := float(i) / KEYS
		var t := u * LENGTH
		var a := TAU * u
		var hip := Vector3(0.033 * sin(a - 0.14), 0.957 - 0.024 * cos(a * 2.0 - 0.6), 0)
		var pelvis := Basis(Vector3.UP, 0.082 * cos(a))
		key("pelvis", Animation.TYPE_POSITION_3D, t, hip)
		key("pelvis", Animation.TYPE_ROTATION_3D, t, pelvis.get_rotation_quaternion())
		var torso := Basis(Vector3.UP, -0.221 * cos(a)) * Basis(Vector3.RIGHT, 0.092)
		key("chest", Animation.TYPE_ROTATION_3D, t, torso.get_rotation_quaternion())
		key("head", Animation.TYPE_ROTATION_3D, t, Quaternion(Vector3.UP, 0.12 * cos(a)))
		for j in 2:
			var phase := fposmod(u + 0.5 * j, 1.0)
			var sign_x := 2.0 * j - 1.0
			var suffix := "_R" if j == 0 else "_L"
			var q := clampf((phase - 0.56) / 0.44, 0.0, 1.0)
			var lift := 0.132 * pow(sin(PI * q), 2.0) * (1.0 + 0.34 * cos(PI * q))
			var forward := 0.336 - 1.2 * phase + 1.2 * smoothstep(0, 1, q)
			var point := Vector3(sign_x * (0.173 + 0.026 * sin(PI * q)), 0.115 + lift, forward)
			var upper := rig.get_bone_global_rest(rig.joints["thigh"+suffix])
			var middle := rig.get_bone_global_rest(rig.joints["knee"+suffix])
			var tip := rig.get_bone_global_rest(rig.joints["foot"+suffix])
			var offset: Vector3 = hip + pelvis * (upper.origin - rig.rest_positions["pelvis"]) - upper.origin
			var target := IK.solve(upper, middle, tip, point - offset, Vector3(sign_x * 0.15, 0, 1))
			var roll := Basis(Vector3.RIGHT, 0.24 * sin(TAU * q) * sin(PI * q))
			key("thigh"+suffix, Animation.TYPE_ROTATION_3D, t, (pelvis.inverse()*target[0].basis).get_rotation_quaternion())
			key("knee"+suffix, Animation.TYPE_ROTATION_3D, t, (target[0].basis.inverse()*target[1].basis).get_rotation_quaternion())
			key("foot"+suffix, Animation.TYPE_ROTATION_3D, t, (target[1].basis.inverse()*roll).get_rotation_quaternion())
			var wave := cos(TAU * phase - 0.14)
			var shoulder := rig.get_bone_rest(rig.joints["elbow"+suffix]).origin
			var forearm := rig.get_bone_rest(rig.joints["hand"+suffix]).origin
			var first := IK.swing(shoulder, Vector3(sign_x*0.08, -1, -0.44 * wave - 0.09))
			var second := IK.swing(forearm, Vector3(-sign_x*0.08, -0.95, 0.41 - 0.45 * wave))
			key("arm"+suffix, Animation.TYPE_ROTATION_3D, t, first.get_rotation_quaternion())
			key("elbow"+suffix, Animation.TYPE_ROTATION_3D, t, (first.inverse()*second).get_rotation_quaternion())
			key("hand"+suffix, Animation.TYPE_ROTATION_3D, t, (second.inverse()*Basis(Vector3.RIGHT, 1.28+0.24*wave)).get_rotation_quaternion())
	var err := ResourceSaver.save(player_clip, "res://predictive/walk.tres")
	print("Walk clip: ", player_clip.get_track_count(), " tracks, ", error_string(err))
	quit(err)
