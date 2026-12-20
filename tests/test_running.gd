extends SceneTree
## Read poses from the actual modified skeleton, not the planned targets.
const Scene = preload("res://running/lab.tscn")
const Corners := [Vector3(-0.114,-0.115,-0.143),Vector3(0.114,-0.115,-0.143),
	Vector3(0.114,-0.115,0.251),Vector3(-0.114,-0.115,0.251)]
var app
var cases := 0
var failed := 0
var frames := 0
var trace := false
var extra := false
var logs := 0


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	trace = "--trace" in args
	extra = "--extra" in args
	var quick := "--quick" in args
	app = Scene.instantiate()
	app.manual = false
	root.add_child(app)
	await physics_frame
	print("case yaw pitch speed moving flip_at frames flight contacts overlaps gap_mm hits floor_mm support_mm drift_mm twist_deg reach_mm platform_mm peak_dy_mm peak_move_mm hop_frames misses result command_stage delay_ticks speed_error_mps gate_overlap_at_command")
	for angle in [30,60,90,120,150,180]:
		for sign_x in [1,-1]:
			for pitch in [16,-16,8,-8,12,-12]:
				for moving in [true,false]:
					for speed in 3:
						for turn_at in ([4.49,4.91,6.82] if extra else [7.65]):
							await exercise(angle*sign_x,pitch,speed,moving,turn_at)
					if quick:
						break
				if quick and abs(pitch)==8:
					break
			if quick:
				break
	print("RUNNING %d cases %d physics frames %d failed" % [cases,frames,failed])
	quit(0 if failed==0 else 1)


func clip(poly: Array, axis: int, sign_axis: float, bound: float) -> Array:
	if poly.is_empty():
		return []
	var out := []
	var a: Vector3 = poly[-1]
	var da: float = sign_axis*a[axis]-bound
	for b: Vector3 in poly:
		var db: float = sign_axis*b[axis]-bound
		if (da <= 0) != (db <= 0):
			out.append(a.lerp(b,da/(da-db)))
		if db <= 0:
			out.append(b)
		a = b
		da = db
	return out


func exercise(yaw: int,pitch: int,index: int,moving: bool,turn_at: float) -> void:
	var c = app.course
	var ik = app.ik
	c.moving = moving
	c.phase = 0.042*yaw+index*0.64+pitch*0.13
	app.configure(yaw,pitch,index)
	app.return_at = turn_at
	for attempt in 8:
		if not app.pending:
			break
		await physics_frame
	if app.pending:
		push_error("Deck collision unavailable at start")
		quit(2)
		return
	var n := 0
	var last := [Transform3D.IDENTITY,Transform3D.IDENTITY]
	var anchors := [Transform3D.IDENTITY,Transform3D.IDENTITY]
	var held := [false,false]
	var planted_count := 0
	var airborne := 0
	var floor_error := 0.0
	var contact_error := 0.0
	var drift := 0.0
	var angle_error := 0.0
	var reach := 0.0
	var rise := 0.0
	var longest := 0.0
	var travel := 0.0
	var crosses := 0
	var hits := 0
	var clearance := INF
	var hop_frames := 0
	var before := 0
	var after := 0
	var prev := Vector3.ZERO
	var prev_vel := Vector3.ZERO
	var good := true
	var reversed := false
	var prev_count := 0
	var requested_at := -1
	var stage := "none"
	var delay := -1
	var speed_error := 0.0
	var over_gate := false
	var finished_turn := false
	var span: Vector3 = c.gate.shape.size*0.5
	while n<460:
		var basis: Transform3D = c.deck.global_transform
		var inv := basis.affine_inverse()
		var rail: Transform3D = c.gate.global_transform.affine_inverse()
		var center: Vector3 = inv*app.bot.global_position
		var vel := center-prev
		vel.y = 0
		if n>0:
			speed_error = maxf(speed_error,absf(vel.length()*60-ik.speed))
			good = good and speed_error<0.003
		if app.flips==1 and ik.hop_remaining<=0.0:
			var forward: Vector3 = (inv.basis*app.bot.global_basis).z
			finished_turn = forward.dot(c.pose(app.distance).basis.z)<-0.9999
		if app.flips>prev_count:
			delay = n-requested_at
			reversed = vel.normalized().dot(prev_vel.normalized()) < -0.995
		prev_count = app.flips
		prev = center
		prev_vel = vel
		if ik.hop_remaining>0:
			hop_frames += 1
		travel = maxf(travel,basis.origin.length())
		var gap := INF
		var actual_heights := [INF,INF]
		for i in 2:
			var f = ik.feet[i]
			var ankle: Transform3D = app.actual[f.tip]
			var local := inv*ankle
			var side_gap := INF
			var polygon := []
			for corner: Vector3 in Corners:
				var p := local*corner
				var h: float = p.dot(c.normal)
				floor_error = maxf(floor_error,-h)
				if f.planted:
					contact_error = maxf(contact_error,absf(h))
				actual_heights[i] = minf(actual_heights[i],h)
				polygon.append(rail*(ankle*corner))
			for axis in [0,2]:
				polygon = clip(polygon,axis,-1.0,span[axis])
				polygon = clip(polygon,axis,1.0,span[axis])
			for v: Vector3 in polygon:
				side_gap = minf(side_gap,v.y-span.y)
			gap = minf(gap,side_gap)
			if f.planted:
				if not held[i]:
					anchors[i] = local
					planted_count += 1
				drift = maxf(drift,local.origin.distance_to(anchors[i].origin))
				angle_error = maxf(angle_error,rad_to_deg(local.basis.z.angle_to(anchors[i].basis.z)))
			var dy: float = absf(local.origin.y-last[i].origin.y) if n>0 else 0
			var move: float = local.origin.distance_to(last[i].origin) if n>0 else 0
			if trace and logs<65 and (dy>0.146 or move>0.25 or f.reach_error>0.001 or side_gap < -0.001 or actual_heights[i]<-0.001):
				print("trace ",yaw," ",pitch," ",index," ",i," d%.3f q%.2f hop%.2f lock%s h%.4f gap%.4f dy%.3f m%.3f err%.3f" % [app.distance,ik.clock,ik.hop_remaining,f.planted,actual_heights[i],side_gap,dy,move,f.reach_error])
				logs += 1
			rise = maxf(rise,dy)
			longest = maxf(longest,move)
			good = good and ankle.is_finite() and f.valid
			reach = maxf(reach,ankle.origin.distance_to(f.target))
			held[i] = f.planted
			last[i] = local
		if gap<INF:
			crosses += 1
			clearance = minf(clearance,gap)
			if gap < -0.001:
				hits += 1
			if app.flips==0:
				before += 1
			else:
				after += 1
		if requested_at<0 and app.distance>=turn_at and app.flips==0:
			requested_at = n
			stage = "flight" if ik.air else "stance"
			over_gate = gap<INF
		if ik.hop_remaining<=0 and minf(actual_heights[0],actual_heights[1])>0.004:
			airborne += 1
		n += 1
		if app.flips>0 and app.distance<=0:
			break
		await physics_frame
	var ok: bool = good and requested_at>=0 and delay==1 and reversed and finished_turn and app.flips==1 and n<460 and airborne>=4 and hop_frames>0 and planted_count>=4
	ok = ok and ik.misses==0 and hits==0 and floor_error<0.001 and contact_error<0.001 and drift<0.001 and reach<0.001 and angle_error<0.05
	ok = ok and (travel>0.2 if moving else travel<0.001)
	if not extra:
		ok = ok and before>0 and after>0
	print("run %d %d %.1f %d %.2f %d %d %d %d %.3f %d %.3f %.3f %.3f %.5f %.3f %.1f %.2f %.2f %d %d %s %s %d %.6f %d" % [yaw,pitch,ik.speed,int(moving),turn_at,n,airborne,planted_count,crosses,1000*clearance,hits,1000*floor_error,1000*contact_error,1000*drift,angle_error,1000*reach,1000*travel,1000*rise,1000*longest,hop_frames,ik.misses,"ok" if ok else "failed",stage,delay,speed_error,int(over_gate)])
	cases += 1
	frames += n
	if not ok:
		failed += 1
