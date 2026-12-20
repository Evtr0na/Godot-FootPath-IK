class_name MotionEnvelope3D
extends RefCounted
## Optional motion input for PredictiveFootIK. Only current transforms, measured
## world velocities and remaining steering commands are consumed here.
var turn_seconds := INF
var boxes := {}
var rate := 1.0


# Feed only the shapes still present in the current physics frame. A removed
# or disabled barrier should leave no cached collision in the next frame.
func begin_frame(remaining_turn_seconds := INF) -> void:
	boxes.clear()
	turn_seconds = maxf(0.0,remaining_turn_seconds)


func track(shape: CollisionShape3D, velocity: Vector3, lateral_travel := 0.0) -> void:
	if not shape or shape.disabled or not shape.shape is BoxShape3D or not velocity.is_finite():
		return
	var world := shape.global_transform
	var scale := world.basis.get_scale().abs()
	world.basis = world.basis.orthonormalized()
	var half: Vector3 = shape.shape.size*scale*0.5
	# Lateral rail travel also reserves space for a supporting toe before
	# the bar starts sliding. It is not used to raise a swinging foot.
	boxes[shape.get_instance_id()] = {"inv":world.affine_inverse(),"half":half,
		"speed":world.basis.transposed()*velocity,"travel":maxf(0,lateral_travel)}


# Integrate the velocity during the commanded arc and its tangent afterwards.
# Walk the forward part of the landing offset along that same curve, with the
# lateral part applied at the resulting heading.
func forecast(frame: Transform3D, v: Vector3, yaw: float, seconds: float) -> Transform3D:
	var t := minf(seconds,maxf(0,turn_seconds))
	var angle := yaw*t
	var half := 0.5*angle
	var sinc := sin(half)/half if absf(half)>0.00001 else 1.0
	var delta := Basis(Vector3.UP,angle)
	var move := Basis(Vector3.UP,half)*v*t*sinc + delta*v*(seconds-t)
	return Transform3D(delta*frame.basis,frame.origin+move)


# Reserve a horizontal landing patch outside the bar's swept strip, including
# the actual heel and toe corners. Use a new ground trace after a shift.
func reserve(hit: Dictionary, heading: Basis, heel: float, toe: float, width: float, terrain) -> Dictionary:
	for box: Dictionary in boxes.values():
		if hit.is_empty():
			break
		var inv: Transform3D = box.inv
		var p: Vector3 = inv*hit.position
		var h: Vector3 = box.half
		if absf(p.z)>h.z+toe+width+0.12 or absf(p.x)>h.x+width+box.travel+0.25 or absf(p.y)>h.y+0.38:
			continue
		var aligned: Basis = Basis(Quaternion(Vector3.UP,hit.normal))*heading
		var sole := inv.basis*aligned
		var sign_z := 1.0 if p.z>0 else -1.0
		var end := heel if sign_z*sole.z.z>0 else toe
		var margin := h.z + absf(sole.x.z)*width + absf(sole.z.z)*end + 0.095
		var shift := margin-absf(p.z)
		if shift <= 0:
			continue
		var along := aligned.z
		if absf(sole.z.z)<0.25:
			continue
		var dest: Vector3 = hit.position+along*clampf(sign_z*shift/sole.z.z,-0.145,0.145)
		var next: Dictionary = terrain.ground(dest)
		if not next.is_empty() and terrain.coplanar(hit,next):
			hit = next
	return hit


# Recheck the swept interval every tick, independently of the static path
# cache. The forecast only needs to cover the unplayed part of this step.
func height(f, half_width: float, max_step: float) -> float:
	var result := 0.0
	for box: Dictionary in boxes.values():
		var inv: Transform3D = box.inv
		var a: Vector3 = inv*f.anchor.position
		var b: Vector3 = inv*f.landing.position
		var h: Vector3 = box.half
		var velocity: Vector3 = box.speed
		var delta: Vector3 = velocity*f.remaining
		var span := b.z-a.z
		if absf(span)<0.001:
			continue
		var at := -a.z/span
		if at < -0.01 or at > 1.01:
			continue
		var p := a.lerp(b,at)
		var left := minf(0,delta.x)-h.x-half_width-0.10
		var right := maxf(0,delta.x)+h.x+half_width+0.10
		if p.x < left or p.x > right:
			continue
		var rise := h.y-p.y+maxf(0,delta.y)
		if rise>0 and h.y-p.y<=max_step:
			# Retracting plungers can't raise their tops above their full
			# height when their bases stay below the support plane.
			if velocity.y>0:
				rise = minf(rise,2.0*h.y)
			result = maxf(result,minf(rise,max_step))
	return result


# Conservative final check in collider space. Projects a full rigid shoe,
# covering the gaps between the discrete ground probes.
func protect(f, heel: float, toe: float, width: float, ankle: float, limit: float) -> void:
	for box: Dictionary in boxes.values():
		var inv: Transform3D = box.inv
		var p := inv*Transform3D(f.orientation,f.target)
		var h: Vector3 = box.half
		var center := p*Vector3(0,-ankle,0.5*(toe-heel))
		var radius := p.basis.x.abs()*width + p.basis.z.abs()*(0.5*(toe+heel))
		if absf(center.x)>h.x+radius.x+0.003 or absf(center.z)>h.z+radius.z+0.003:
			continue
		var rise := h.y+radius.y-center.y
		if rise>0 and rise<=limit:
			f.target.y += (rise+0.004)/maxf(inv.basis.y.y,0.65)
