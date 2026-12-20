class_name FootGait
extends RefCounted
## Sample an in-place looping Animation on a temporary, unmodified skeleton.
## Stores one table per foot. The landing time and reference always come
## from exactly the same sample. No scene or running AnimationPlayer is sought.

class Track:
	var heights := PackedFloat32Array()
	var until_landing := PackedFloat32Array()
	var landmarks := PackedVector3Array()
	var floor_y := INF
	var valid := false
	var events := PackedInt32Array()

	func bake(points: PackedVector3Array, length: float, height_tolerance: float) -> void:
		var n := points.size()
		for p in points:
			floor_y = minf(floor_y, p.y)
		for p in points:
			heights.append(p.y - floor_y)
		# Require a sustained near-floor interval after a downward crossing.
		for i in n:
			if heights[i] <= height_tolerance and heights[(i+n-1) % n] > height_tolerance:
				if heights[(i+1) % n] <= height_tolerance:
					events.append(i)
		if events.is_empty():
			return
		for i in n:
			var next := events[0] + n
			for e in events:
				if e >= i:
					next = e
					break
			until_landing.append((next - i) * length / n)
			landmarks.append(points[next % n])
		valid = true

var clip: Animation
var feet: Array[Track] = []
var samples := 0
var _bindings: Array[Vector3i] = [] # track, bone, type


func bake(rig: Skeleton3D, animation: Animation, tips: Array, sample_count := 240,
		contact_tolerance := 0.00005) -> bool:
	feet.clear()
	_bindings.clear()
	clip = animation
	samples = maxi(32, sample_count)
	if not clip or clip.length <= 0 or tips.size() != 2:
		return false
	var temp := Skeleton3D.new()
	for i in rig.get_bone_count():
		temp.add_bone(rig.get_bone_name(i))
		temp.set_bone_parent(i, rig.get_bone_parent(i))
		temp.set_bone_rest(i, rig.get_bone_rest(i))
	temp.reset_bone_poses()
	var ids := [rig.find_bone(tips[0]), rig.find_bone(tips[1])]
	if -1 in ids:
		temp.free()
		return false
	for tr in clip.get_track_count():
		var path := clip.track_get_path(tr)
		if not clip.track_is_enabled(tr) or path.get_subname_count() != 1 or clip.track_get_key_count(tr) == 0:
			continue
		var bone := rig.find_bone(path.get_subname(0))
		if bone >= 0:
			_bindings.append(Vector3i(tr, bone, clip.track_get_type(tr)))
	var points: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	for i in samples:
		apply(temp, i * clip.length / samples)
		for j in 2:
			var idx: int = ids[j]
			var fk := Transform3D.IDENTITY
			while idx >= 0:
				fk = temp.get_bone_pose(idx) * fk
				idx = temp.get_bone_parent(idx)
			points[j].append(fk.origin)
	temp.free()
	for j in 2:
		var track := Track.new()
		track.bake(points[j], clip.length, contact_tolerance)
		feet.append(track)
	return feet[0].valid and feet[1].valid


## Optional playback helper for a single in-place clip. With an AnimationTree
## let the tree supply the pose and pass its corresponding time to read().
func apply(rig: Skeleton3D, time: float) -> void:
	var t := fposmod(time, clip.length)
	for b in _bindings:
		match b.z:
			Animation.TYPE_POSITION_3D:
				rig.set_bone_pose_position(b.y, clip.position_track_interpolate(b.x, t))
			Animation.TYPE_ROTATION_3D:
				rig.set_bone_pose_rotation(b.y, clip.rotation_track_interpolate(b.x, t))
			Animation.TYPE_SCALE_3D:
				rig.set_bone_pose_scale(b.y, clip.scale_track_interpolate(b.x, t))


func read(foot: int, time: float, rate: float) -> Dictionary:
	if not clip or foot >= feet.size() or not feet[foot].valid or rate < 0.001:
		return {}
	var track := feet[foot]
	var frame := fposmod(time, clip.length) * samples / clip.length
	var i := floori(frame) % samples
	var j := (i + 1) % samples
	var frac := frame - floorf(frame)
	var height := lerpf(track.heights[i], track.heights[j], frac)
	# Don't interpolate across the countdown's wrap at touchdown.
	var next := j if track.until_landing[i] == 0.0 and frac > 0.0 else i
	var dt := track.until_landing[next] + ((1.0 if next == j else 0.0) - frac) * clip.length / samples
	return {"lift": height, "remaining": maxf(0.0, dt) / rate, "reference": track.landmarks[next]}
