extends RefCounted
## Geometry in one orthonormal space. The returned transforms are absolute.
## Only rotations are written back to the skeleton by the modifier.

const EPS := 0.000001

static func project_off(v: Vector3, axis: Vector3) -> Vector3:
	return v - axis * v.dot(axis)


static func perpendicular(axis: Vector3) -> Vector3:
	var seed := Vector3.UP if absf(axis.y) < 0.85 else Vector3.RIGHT
	return project_off(seed, axis).normalized()


static func swing(from: Vector3, to: Vector3) -> Basis:
	var a := from.normalized()
	var b := to.normalized()
	var cross := a.cross(b)
	var dot := clampf(a.dot(b), -1.0, 1.0)
	if cross.length_squared() < EPS * EPS:
		if dot < 0.0:
			return Basis(perpendicular(a), PI)
		return Basis.IDENTITY
	return Basis(cross.normalized(), atan2(cross.length(), dot))


## pole is a direction from the root. A zero pole uses the incoming bend plane.
## A tiny inset at either reach limit keeps the limb away from singularities.
static func solve(a: Transform3D, b: Transform3D, c: Transform3D,
		target: Vector3, pole: Vector3, previous_bend := Vector3.ZERO) -> Array[Transform3D]:
	var upper := b.origin - a.origin
	var lower := c.origin - b.origin
	var l1 := upper.length()
	var l2 := lower.length()
	if minf(l1, l2) < EPS:
		return []
	var delta := target - a.origin
	var direction := delta.normalized()
	if delta.length_squared() < EPS * EPS:
		direction = (c.origin - a.origin).normalized()
		if direction.is_zero_approx():
			direction = upper.normalized()
	var margin := minf(l1, l2) * 0.00001
	var distance := clampf(delta.length(), absf(l1 - l2) + margin, l1 + l2 - margin)
	var bend := project_off(pole, direction)
	if bend.length_squared() < EPS:
		bend = project_off(upper, direction)
	if bend.length_squared() < EPS:
		bend = project_off(previous_bend, direction)
	if bend.length_squared() < EPS:
		bend = perpendicular(direction)
	var along := (l1 * l1 - l2 * l2 + distance * distance) / (2.0 * distance)
	var height := sqrt(maxf(0.0, l1 * l1 - along * along))
	var middle := a.origin + direction * along + bend.normalized() * height
	var end := a.origin + direction * distance
	# Carry twist along with the upper segment, then swing the forearm into place.
	var first := swing(upper, middle - a.origin)
	var second := swing(first * lower, end - middle) * first
	return [Transform3D(first * a.basis, a.origin),
		Transform3D(second * b.basis, middle), Transform3D(c.basis, end)]
