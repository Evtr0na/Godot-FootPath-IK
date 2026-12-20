extends "res://addons/predictive_ik/predictive_foot_ik.gd"
## Online gait for a freely steered rig. No path parameter or waypoint list.
var field
var anchors := [Transform3D.IDENTITY,Transform3D.IDENTITY]
var on_deck := [false,false]
var airborne := false
var clock := 0.0
var effort := 0.0
var bank := 0.0
var stride := 0.0
var stance := 1.0
var period := 0.4
var velocity := Vector3.ZERO
var just_left := [0.0,0.0]
var energy := 0.0
var speed := 0.0
var moving := false
var forward := Basis.IDENTITY
var pivot_time := 0.0
var total_time := 0.0
var last_dir := Vector3.ZERO


func setup(world) -> void:
	field = world
	motion = Motion.new()
	toe_length = 0.251
	reset_state()
	clock = 0
	effort = 0
	bank = 0
	moving = false
	pivot_time = 0
	airborne = false
	last_dir = Vector3.ZERO
	velocity = Vector3.ZERO
	on_deck = [false,false]


func _torso(rig: Skeleton3D,dt: float,yaw_rate: float) -> void:
	var beat := PI*clock
	var amount := effort
	var run := smoothstep(1.3,3.6,speed)
	var step := fposmod(clock,1)
	var compression := sin(PI*minf(step/stance,1.0))
	var height := 0.977+0.006*sin(total_time*2.8)
	height = lerpf(height,0.958-0.052*compression+0.018*run*sin(PI*smoothstep(stance,1.0,step)),amount) if stance<1 else lerpf(height,0.957-0.023*compression,amount)
	if airborne:
		height = 0.94
	height += 0.062*sin(PI*pivot_time/0.26)
	bank = lerpf(bank,clampf(yaw_rate*speed*0.035,-0.32,0.32),1-exp(-dt*10))
	rig.reset_bone_poses()
	rig.set_bone_pose_position(pelvis_index,Vector3(0.032*sin(beat-0.5)*amount,height,0))
	rig.set_bone_pose_rotation(pelvis_index,Quaternion(Vector3.UP,0.12*cos(beat)*amount))
	var pitch := 0.025+amount*(0.08+run*0.135)
	var chest := Basis(Vector3.UP,-0.29*cos(beat-0.27)*amount)*Basis(Vector3.BACK,-bank)*Basis(Vector3.RIGHT,pitch)
	rig.set_bone_pose_rotation(rig.find_bone("chest"),chest.get_rotation_quaternion())
	rig.set_bone_pose_rotation(rig.find_bone("head"),(Basis(Vector3.UP,amount*0.12*cos(beat)+0.36*bank)*Basis(Vector3.RIGHT,-pitch*0.75)).get_rotation_quaternion())
	for i in 2:
		var side := float(2*i-1)
		var suffix := "_R" if i==0 else "_L"
		var upper := rig.find_bone("arm"+suffix)
		var lower := rig.find_bone("elbow"+suffix)
		var hand := rig.find_bone("hand"+suffix)
		var arc := side*cos(beat-0.2)*(0.52+run*0.34)*amount-0.12
		var flex := 0.42+amount*(0.4+0.88*run)
		var b := Vector3(side*(0.23+0.45*float(airborne)),-cos(arc),sin(arc))
		var c := Vector3(-side*0.16,-cos(arc+flex),sin(arc+flex))
		var first := TwoBone.swing(rig.get_bone_rest(lower).origin,b)
		var second := TwoBone.swing(rig.get_bone_rest(hand).origin,c)
		rig.set_bone_pose_rotation(upper,first.get_rotation_quaternion())
		rig.set_bone_pose_rotation(lower,(first.inverse()*second).get_rotation_quaternion())


# Probe both edges on stairs and at transitions, including heel and toe.
func _protect(f: Foot,root_y: float) -> void:
	var center := f.target-f.orientation.y*ankle_height
	var offset: Vector3 = field.wall_offset(Transform3D(f.orientation,center),get_skeleton().global_position)
	center += offset
	f.target += offset
	var lift := 0.0
	for x: float in [-sole_half_width,0,sole_half_width]:
		for z: float in [-heel_length,0.05,toe_length]:
			var p := center+f.orientation.x*x+f.orientation.z*z
			var h: float = field.sample(p,root_y+0.54).position.y
			lift = maxf(lift,h-p.y)
	f.target.y += lift
	motion.protect(f,heel_length,toe_length,sole_half_width,ankle_height,0.55)


func _landing(point: Vector3,heading: Basis,side: float,root_y: float) -> Transform3D:
	var patch: Dictionary = field.sample(point,root_y+0.55)
	# Fit the full shoe on wider treads whenever the step would slice
	# through the riser. Preserve the stance width when sidestepping.
	if patch.patch and patch.patch.kind=="step":
		var s = patch.patch
		var local: Vector3 = s.inv*patch.position
		var b: Basis = s.inv.basis*heading
		var hz := absf(b.x.z)*sole_half_width+absf(b.z.z)*(toe_length+heel_length)*0.5
		var cz := local.z+b.z.z*(toe_length-heel_length)*0.5
		var space := maxf(0,s.half.z-hz-0.004)
		patch.position += s.frame.basis.z*clampf(clampf(cz,-space,space)-cz,-0.16,0.16)
	for bar in field.bars:
		var v: Vector3 = bar.inv*patch.position
		if absf(v.x)>bar.half.x+0.26 or absf(v.z)>0.42:
			continue
		var shoe: Basis = bar.inv.basis*heading
		var center := v.z+shoe.z.z*0.054
		var extent: float = bar.half.z+absf(shoe.z.z)*0.197+absf(shoe.x.z)*sole_half_width+0.022
		if absf(center)<extent:
			var dir := signf(center) if absf(center)>0.001 else side
			var shift: Vector3 = bar.frame.basis.z*(dir*extent-center)
			if shift.dot(side*heading.x)<-0.1:
				shift = bar.frame.basis.z*side*signf(shoe.x.z)*extent
			var alt: Dictionary = field.sample(patch.position+shift,root_y+0.55)
			if alt.patch==patch.patch:
				patch = alt
	return Transform3D(TwoBone.swing(Vector3.UP,patch.normal)*heading,patch.position)


func _foot_tick(i: int,root: Transform3D,dt: float,turning: bool) -> void:
	var f := feet[i]
	var old := f.target
	var old_basis := f.orientation
	var side := float(2*i-1)
	var part := fposmod(clock-i,2.0)
	var q := clampf((part-stance)/(2.0-stance),0,1)
	var stance_center := stride*stance*0.5
	var support := (part<stance or not moving) and not airborne and not turning and pivot_time<=0
	var base := root.origin+forward.x*side*0.186
	var rest := base+forward.z*(stance_center if moving else 0.0)
	if not f.initialized or not f.planted:
		var point := _landing(rest,forward,side,root.origin.y)
		if support or not f.initialized:
			anchors[i] = point
			on_deck[i] = field.sample(point.origin).patch==field.deck
			if on_deck[i]:
				anchors[i] = field.deck.inv*point
	var a: Transform3D = field.deck.frame*anchors[i] if on_deck[i] else anchors[i]
	# On a deck boundary one shoe can change supports before the other.
	# Drop that anchor when the moving deck passes under or leaves the shoe.
	if f.planted and ((field.sample(a.origin).patch==field.deck)!=on_deck[i]):
		support = false
	if f.planted and (Path.horizontal(a.origin-base).length()>0.57 or absf(a.origin.y-root.origin.y)>0.39 or (a.origin-base).dot(side*forward.x)<-0.105):
		support = false
	f.anchor = {"position":a.origin,"normal":a.basis.y}
	f.path.clear()
	f.landing = {}
	f.remaining = (2-part)*period
	f.lift = 0
	f.clearance = 0
	f.orientation = a.basis
	var p := a.origin
	if not support:
		if airborne or turning or pivot_time>0:
			var raised := 0.13+0.085*sin(clock*PI)*side
			p = base+forward.z*side*0.135*cos(clock*PI)+Vector3.UP*raised
			f.orientation = forward*Basis(Vector3.RIGHT,raised*1.2)
			# Restart from under the hips rather than the abandoned contact.
			anchors[i] = _landing(base,forward,side,root.origin.y)
			on_deck[i] = false
		else:
			var dest := rest+velocity*minf(0.58,f.remaining)
			var b := _landing(dest,forward,side,root.origin.y)
			f.landing = {"position":b.origin,"normal":b.basis.y}
			f.clearance = motion.height(f,sole_half_width,0.36)
			# Re-evaluate the unseen arc on every change of direction.
			for k in range(1,8):
				var probe := a.origin.lerp(b.origin,k/8.0)
				var hit: Dictionary = field.sample(probe,root.origin.y+0.54)
				f.clearance = maxf(f.clearance,hit.position.y-probe.y)
			f.clearance = minf(f.clearance,0.32)
			var arch := maxf(0,sin(PI*q))
			var u := smoothstep(0.015,0.985,q)
			p = a.origin.lerp(b.origin,u)
			var roll := (0.49*sin(TAU*q)+0.15*arch)*arch*energy
			f.orientation = a.basis.slerp(b.basis,u)*Basis(Vector3.RIGHT,roll)
			f.lift = (0.099+0.18*energy)*pow(arch,1.38)*(1.0+0.37*cos(PI*q))
			f.lift += (f.clearance+0.32*absf(b.origin.y-a.origin.y))*smoothstep(0,0.23,minf(q,1-q))
			p.y += f.lift
			var up := Vector3.UP*(f.clearance+0.016)
			f.path = PackedVector3Array([a.origin,a.origin.lerp(b.origin,0.2)+up,a.origin.lerp(b.origin,0.8)+up,b.origin])
		just_left[i] = 0.0
	if support and not f.planted and f.initialized:
		just_left[i] = 0.1
	f.target = p+f.orientation.y*ankle_height
	if initialized and dt>0:
		# Limit changes when an input switches a foot from a high swing to
		# an idle pose. Do not filter an established support lock.
		if not support or just_left[i]>0:
			f.target = old.move_toward(f.target,dt*(8.4+speed))
			f.orientation = old_basis.slerp(f.orientation,minf(1,dt*25))
			just_left[i] = maxf(0,just_left[i]-dt)
	_protect(f,root.origin.y)
	f.hit = field.sample(f.target)
	f.normal = f.hit.normal
	f.planted = support
	f.predicting = not f.landing.is_empty()
	f.weight = 1
	f.valid = true
	f.initialized = true


func tick(root: Transform3D,v: Vector3,dt: float,yaw_rate: float,in_air: bool) -> void:
	var rig := get_skeleton()
	rig.global_transform = root
	forward = root.basis
	total_time += dt
	speed = v.length()
	velocity = v
	airborne = in_air
	var active_step := speed>0.055
	if active_step and moving and v.normalized().dot(last_dir)< -0.55 and not airborne:
		pivot_time = 0.26
	if active_step:
		last_dir = v.normalized()
	pivot_time = maxf(0,pivot_time-dt)
	energy = smoothstep(1.3,4.8,speed)
	var hz := lerpf(1.75,3.0,smoothstep(0.1,2.4,speed))+maxf(0,speed-2.4)*0.445
	period = 1.0/hz
	stance = lerpf(1.12,0.72,smoothstep(1.25,2.4,speed))-0.20*energy
	stride = speed*period
	if active_step and not moving:
		clock = 0
		for f in feet:
			f.planted = false
	if not active_step and moving:
		for f in feet:
			f.planted = false
	moving = active_step
	if moving:
		clock += dt/period
	effort = move_toward(effort,smoothstep(0.0,1.28,speed),dt*6)
	_torso(rig,dt,yaw_rate)
	motion.begin_frame()
	for bar in field.bars:
		motion.track(bar.shape,bar.velocity)
	var limit := 0.0
	for i in 2:
		_foot_tick(i,root,dt,moving and v.normalized().dot(forward.z)<0.72)
		var f := feet[i]
		var hip := root*rig.get_bone_global_pose(f.hip).origin
		var reach := rig.get_bone_rest(f.knee).origin.length()+rig.get_bone_rest(f.tip).origin.length()
		var offset := Path.horizontal(f.target-hip)
		var planar := offset.limit_length(reach*0.79)
		if offset.length_squared()>planar.length_squared()+0.00001:
			f.target += planar-offset
			_protect(f,root.origin.y)
		limit = minf(limit,f.target.y+sqrt(maxf(0.0,reach*reach-planar.length_squared()))-hip.y-0.008)
	# Smooth world height across risers while always respecting reach.
	var goal := root.origin.y
	pivot = minf(goal+limit,move_toward(pivot,goal,dt*1.45)) if initialized and not airborne else goal+limit
	pelvis_offset = pivot-goal
	initialized = true
	prepared = true
	rig.advance(dt if dt>0 else 1.0/60)
