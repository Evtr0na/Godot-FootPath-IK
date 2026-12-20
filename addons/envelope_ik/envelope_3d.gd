@tool
class_name IKEnvelope3D
extends Node3D
## Analytic contact surface, in metres. No physics server or collision layer needed.
## Attach to a prop, or place under Skeleton3D and specify a bone-local offset.

@export var shape: Shape3D
@export var enabled := true
@export var follow_bone: StringName = &""


class Sample:
	var point: Vector3
	var normal: Vector3
	var distance: float

	func _init(p: Vector3, n: Vector3, d: float) -> void:
		point = p
		normal = n
		distance = d


func surface_transform() -> Transform3D:
	if follow_bone != &"" and get_parent() is Skeleton3D:
		var rig := get_parent() as Skeleton3D
		var index := rig.find_bone(follow_bone)
		if index >= 0:
			return rig.global_transform * rig.get_bone_global_pose(index) * transform
	return global_transform


## Signed distance and nearest point in world space. Nonuniform scales would
## turn spheres into ellipsoids and invalidate the local-space projection.
func sample(world_point: Vector3, fallback := Vector3.RIGHT) -> Sample:
	if not enabled or not shape:
		return null
	if follow_bone != &"":
		var rig := get_parent() as Skeleton3D
		if not rig or rig.find_bone(follow_bone) < 0:
			return null
	var frame := surface_transform()
	var scale3 := frame.basis.get_scale().abs()
	var unit := scale3.x
	if unit < 0.000001 or not scale3.is_equal_approx(Vector3.ONE * unit):
		return null
	var local := frame.affine_inverse() * world_point
	var n := Vector3.ZERO
	var d := 0.0
	if shape is SphereShape3D or shape is CapsuleShape3D:
		var sphere := shape as SphereShape3D
		var capsule := shape as CapsuleShape3D
		var r := sphere.radius if sphere else capsule.radius
		var half := maxf(0.0, capsule.height * 0.5 - r) if capsule else 0.0
		var radial := local - Vector3.UP * clampf(local.y, -half, half)
		d = radial.length() - r
		n = radial.normalized()
		if radial.length_squared() < 1e-12:
			n = frame.basis.inverse() * fallback
			if half > 0.0:
				n.y = 0.0
			n = Vector3.RIGHT if n.is_zero_approx() else n.normalized()
	elif shape is BoxShape3D:
		var half := (shape as BoxShape3D).size * 0.5
		var outside := local - local.clamp(-half, half)
		if outside.length_squared() > 1e-12:
			n = outside.normalized()
			d = outside.length()
		else:
			var clearance := half - local.abs()
			var axis := clearance.min_axis_index()
			n[axis] = 1.0 if local[axis] >= 0.0 else -1.0
			d = -clearance[axis]
	elif shape is WorldBoundaryShape3D:
		var plane := (shape as WorldBoundaryShape3D).plane.normalized()
		n = plane.normal
		d = plane.distance_to(local)
	else:
		return null
	var normal := (frame.basis * n).normalized()
	var distance := d * unit
	return Sample.new(world_point - normal * distance, normal, distance)
