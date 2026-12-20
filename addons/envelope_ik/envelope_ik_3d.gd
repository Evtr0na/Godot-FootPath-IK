@tool
class_name EnvelopeIK3D
extends SkeletonModifier3D
## Put one modifier per limb under Skeleton3D. The end bone's two parents are
## inferred. Input is the current animation pose, before this modifier runs.

const Envelope = preload("res://addons/envelope_ik/envelope_3d.gd")
const TwoBone = preload("res://addons/envelope_ik/two_bone.gd")

@export var end_bone: StringName
@export var envelopes: Array[Envelope] = []
## Bend direction in skeleton space. Zero follows the animated bend.
@export var pole_direction := Vector3.ZERO
## Optional world-space pole marker overrides pole_direction.
@export var pole_target: Node3D

@export_group("Contact")
## The end bone acts as a spherical probe. This is its world radius.
@export_range(0.0, 1.0, 0.001, "or_greater", "suffix:m") var probe_radius := 0.07
@export_range(0.0, 1.0, 0.001, "or_greater", "suffix:m") var full_distance := 0.025
@export_range(0.001, 2.0, 0.001, "or_greater", "suffix:m") var fade_distance := 0.22
## Zero disables pinning. The anchor follows the surface until the original
## pose drifts tangentially by this much. Lift-off is controlled by distance.
@export_range(0.0, 1.0, 0.001, "or_greater", "suffix:m") var pin_distance := 0.0
@export_range(0.0, 0.2, 0.001, "suffix:m") var switch_margin := 0.012
@export_range(0.0, 1.0, 0.001, "suffix:s") var response_time := 0.035
## Direction from the contacting surface into the limb, in end-bone space.
## Use UP for a foot whose local Y points up. Zero preserves FK orientation.
@export var normal_axis := Vector3.ZERO
@export var push_only := false

## Diagnostics are in world space, before Godot applies the global influence.
var source: Envelope
var weight := 0.0
var gap := INF
var fk_position := Vector3.ZERO
var target_position := Vector3.ZERO
var solved_position := Vector3.ZERO
var contact_normal := Vector3.UP
var pinned := false
var _anchor := Vector3.ZERO
var _bend := Vector3.ZERO
var _start := true


func reset_contact() -> void:
	source = null
	weight = 0.0
	gap = INF
	pinned = false
	_bend = Vector3.ZERO
	_start = true


func _choose(position: Vector3) -> Envelope.Sample:
	var chosen: Envelope
	var best: Envelope.Sample
	var score := INF
	for e in envelopes:
		if not is_instance_valid(e) or not e.is_inside_tree():
			continue
		var hit := e.sample(position, contact_normal if e == source else Vector3.RIGHT)
		if not hit:
			continue
		var rank := hit.distance - probe_radius
		if e == source and weight > 0.0:
			rank -= switch_margin
		if rank < score:
			score = rank
			best = hit
			chosen = e
	if chosen != source:
		pinned = false
	source = chosen
	return best


func _target(hit: Envelope.Sample, delta: float) -> void:
	gap = hit.distance - probe_radius
	contact_normal = hit.normal
	var outer := maxf(full_distance + 0.00001, fade_distance)
	var strength := 1.0 - smoothstep(full_distance, outer, gap)
	if push_only:
		strength = 1.0 if gap < 0.0 else 0.0
	var factor := 1.0 if _start or response_time <= 0.0 else 1.0 - exp(-maxf(delta, 0.0) / response_time)
	weight = lerpf(weight, strength, factor)
	# A delayed push-out leaves the probe inside a moving object.
	if gap <= 0.0:
		weight = 1.0
	if push_only:
		weight = strength
	if weight < 0.0001:
		weight = 0.0
	_start = false
	target_position = hit.point + hit.normal * probe_radius
	if push_only or pin_distance <= 0.0 or gap > full_distance + switch_margin:
		pinned = false
		return
	var frame := source.surface_transform()
	if pinned:
		var saved := frame * _anchor
		if saved.distance_to(hit.point) < pin_distance:
			var locked := source.sample(saved, contact_normal)
			if locked:
				contact_normal = locked.normal
				target_position = locked.point + locked.normal * probe_radius
				return
		pinned = false
	if gap <= full_distance:
		_anchor = frame.affine_inverse() * hit.point
		pinned = true


func _process_modification_with_delta(delta: float) -> void:
	var rig := get_skeleton()
	if not rig or end_bone == &"":
		reset_contact()
		return
	var tip := rig.find_bone(end_bone)
	var mid := rig.get_bone_parent(tip) if tip >= 0 else -1
	var root := rig.get_bone_parent(mid) if mid >= 0 else -1
	if root < 0:
		reset_contact()
		return
	var frame := rig.global_transform
	var a := frame * rig.get_bone_global_pose(root)
	var b := frame * rig.get_bone_global_pose(mid)
	var c := frame * rig.get_bone_global_pose(tip)
	fk_position = c.origin
	solved_position = c.origin
	target_position = c.origin
	var hit := _choose(c.origin)
	if not hit:
		reset_contact()
		return
	_target(hit, delta)
	if weight == 0.0:
		return
	var pole := frame.basis * pole_direction
	if is_instance_valid(pole_target):
		pole = pole_target.global_position - a.origin
	var result := TwoBone.solve(a, b, c, target_position, pole, _bend)
	if result.is_empty():
		return
	_bend = TwoBone.project_off(result[1].origin - a.origin,
		(result[2].origin - a.origin).normalized()).normalized()
	# Interpolate local rotations, never positions. This also blends away pole
	# corrections as the wrist leaves the envelope, even with a moving base.
	var parent := rig.get_bone_parent(root)
	var base := frame.basis
	if parent >= 0:
		base *= rig.get_bone_global_pose(parent).basis
	var q0 := _local_rotation(base, result[0].basis)
	var q1 := _local_rotation(result[0].basis, result[1].basis)
	rig.set_bone_pose_rotation(root, rig.get_bone_pose_rotation(root).slerp(q0, weight))
	rig.set_bone_pose_rotation(mid, rig.get_bone_pose_rotation(mid).slerp(q1, weight))
	var desired := c.basis.orthonormalized()
	if not normal_axis.is_zero_approx():
		var align := TwoBone.swing(desired * normal_axis, contact_normal)
		desired = Basis.IDENTITY.slerp(align, weight) * desired
	var forearm := frame * rig.get_bone_global_pose(mid)
	rig.set_bone_pose_rotation(tip, _local_rotation(forearm.basis, desired))
	solved_position = frame * rig.get_bone_global_pose(tip).origin


static func _local_rotation(parent: Basis, child: Basis) -> Quaternion:
	return (parent.orthonormalized().transposed() * child.orthonormalized()).get_rotation_quaternion()
