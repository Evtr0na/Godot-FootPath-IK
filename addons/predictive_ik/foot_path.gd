class_name FootPath3D
extends RefCounted
## Y-up, metres. Set space at the beginning of each physics tick.
var space: PhysicsDirectSpaceState3D
var collision_mask := 1
var exclude: Array[RID] = []
var max_step := 0.38
var max_iterations := 8
var edge_margin := 0.205
var min_normal_y := 0.67
var queries := 0
var reason := ""
const LIFT := 0.012
const INSET := 0.009


static func horizontal(p: Vector3) -> Vector3:
	return Vector3(p.x, 0.0, p.z)


static func progress(p: Vector3, a: Vector3, b: Vector3) -> float:
	var axis := horizontal(b - a)
	if axis.length_squared() < 0.000001:
		return 0.0
	return clampf((p - a).dot(axis) / axis.length_squared(), 0, 1)


static func height(path: PackedVector3Array, pos: Vector3) -> float:
	if path.is_empty():
		return -INF
	var u := progress(pos, path[0], path[-1])
	var last := 0.0
	for i in range(1, path.size()):
		var next := progress(path[i], path[0], path[-1])
		if u <= next:
			return lerpf(path[i-1].y, path[i].y, clampf((u - last) / maxf(next - last, 0.000001), 0, 1))
		last = next
	return path[-1].y


func ray(a: Vector3, b: Vector3, mask := 0) -> Dictionary:
	queries += 1
	var params := PhysicsRayQueryParameters3D.create(a, b, collision_mask if mask == 0 else mask, exclude)
	params.hit_from_inside = true
	return space.intersect_ray(params)


func ground(p: Vector3, mask := 0) -> Dictionary:
	var hit := ray(p + Vector3.UP * 0.76, p - Vector3.UP * 1.2, mask)
	if hit.is_empty() or hit.normal.y < min_normal_y:
		return {}
	return hit


static func coplanar(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty():
		return false
	return a.normal.dot(b.normal) > 0.99 and absf((a.position - b.position).dot(a.normal)) <= 0.018


func _fail(why: String) -> PackedVector3Array:
	reason = why
	return PackedVector3Array()


## Front and back are strictly ordered in horizontal projection. The whole
## route is discarded if either end fails to advance or no top surface exists.
func build(start: Vector3, finish: Vector3) -> PackedVector3Array:
	reason = ""
	if not start.is_finite() or not finish.is_finite():
		return _fail("invalid endpoint")
	var flat := horizontal(finish - start)
	if flat.length_squared() < 0.0001:
		return _fail("zero stride")
	var offset := Vector3.UP * LIFT
	if absf(start.y - finish.y) > max_step:
		var s := ground(start)
		var e := ground(finish)
		if not coplanar(s, e) or s.position.distance_to(start) > 0.02 or e.position.distance_to(finish) > 0.02:
			return _fail("step too high")
		if not ray(start + offset, finish + offset).is_empty():
			return _fail("slope obstructed")
		return PackedVector3Array([start, finish])
	var front := PackedVector3Array([start])
	var back := PackedVector3Array([finish])
	var axis := flat.normalized()
	var trace_count := 2 * clampi(max_iterations, 1, 12)
	for k in trace_count + 1:
		var forward := k % 2 == 0
		var a := front[-1] if forward else back[-1]
		var b := back[-1] if forward else front[-1]
		var hit := ray(a + offset, b + offset)
		if hit.is_empty():
			back.reverse()
			front.append_array(back)
			return front
		if k == trace_count or hit.normal.is_zero_approx():
			return _fail("blocked")
		# A descending trace often touches the top we are standing on.
		# Cast from underneath the other end to locate the actual riser.
		if hit.normal.y >= min_normal_y:
			var reverse := ray(b + offset, a + offset)
			if reverse.is_empty() or reverse.normal.is_zero_approx():
				return _fail("ambiguous surface")
			if reverse.normal.y >= min_normal_y:
				# Two different walkable planes at a crest. Intersect their
				# tangents in the vertical plane of travel.
				var span := horizontal(b - a)
				var rise_a: float = -span.dot(hit.normal) / hit.normal.y
				var rise_b: float = -span.dot(reverse.normal) / reverse.normal.y
				if absf(rise_a - rise_b) < 0.00001:
					return _fail("parallel tops")
				var t := (b.y - a.y - rise_b) / (rise_a - rise_b)
				if t <= 0.0001 or t >= 0.9999:
					return _fail("invalid crest")
				var crest := a + span * t + Vector3.UP * rise_a * t
				var test := ground(crest)
				# Adjacent collider edges may leave a sub-millimetre crack.
				if test.is_empty() or absf(test.position.y - crest.y) > 0.02:
					for side in [-1.0, 1.0]:
						test = ground(crest + axis * (0.004 * side))
						if test.is_empty() or absf(test.position.y - crest.y) > 0.02:
							return _fail("missing crest")
				if forward:
					front.append(crest)
				else:
					back.append(crest)
				continue
			forward = not forward
			hit = reverse
		var direction := axis if forward else -axis
		var probe: Vector3 = hit.position + direction * INSET
		probe.y = maxf(maxf(start.y, finish.y), probe.y)
		var top := ground(probe)
		if top.is_empty() or top.position.y > maxf(start.y, finish.y) + max_step:
			return _fail("invalid top")
		var margin := minf(edge_margin, 0.15 * horizontal(a - b).length())
		var point: Vector3 = top.position - direction * margin
		var u := progress(point, start, finish)
		if u <= progress(front[-1], start, finish) + 0.0001 or u >= progress(back[-1], start, finish) - 0.0001:
			return _fail("no progress")
		if forward:
			front.append(point)
		else:
			back.append(point)
	return _fail("iteration limit")
