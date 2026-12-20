extends SceneTree
## Exercise player movement, deck transfer, turning and actual ankle transforms.
const DT := 1.0/60
const Lab = preload("res://park/yard.gd")
var scene: Lab
var frames := 0
var failures := 0
var max_error := 0.0
var sole_depth := 0.0
var rail_depth := 0.0
var deck_slip := 0.0
var bone_frames := 0


func _initialize():
	call_deferred("run")


func check(ok: bool,msg: String):
	if not ok:
		push_error(msg)
		failures += 1


func _sample() -> void:
	if not scene.ik.prepared:
		return
	bone_frames += 1
	for f in scene.ik.feet:
		var actual := scene.bot.global_transform*scene.bot.get_bone_global_pose(f.tip)
		check(actual.is_finite(),"finite skeleton")
		max_error = maxf(max_error,f.target.distance_to(actual.origin))
		for x: float in [-0.114,0,0.114]:
			for z: float in [-0.143,0.05,0.251]:
				var p := actual*Vector3(x,-0.115,z)
				var ground := scene.ground.sample(p,scene.player.y+0.54)
				sole_depth = maxf(sole_depth,ground.position.y-p.y)
		for bar in scene.ground.bars:
			var center := bar.inv*(actual*Vector3(0,-0.115,0.054))
			var axes := bar.inv.basis*actual.basis
			var ext := axes.x.abs()*0.114+axes.z.abs()*0.197
			if absf(center.x)<=bar.half.x+ext.x and absf(center.z)<=bar.half.z+ext.z:
				rail_depth = maxf(rail_depth,ext.y-center.y)


func tick(v: Vector3,count := 1) -> void:
	for j in count:
		scene.step(v,DT)
		await physics_frame
		frames += 1
		check(scene.player.is_finite() and absf(scene.player.x)<18 and absf(scene.player.z)<18,"bounds")


func run() -> void:
	scene = load("res://park/yard.tscn").instantiate()
	scene.manual = true
	root.add_child(scene)
	current_scene = scene
	scene.bot.skeleton_updated.connect(_sample)
	await physics_frame
	await physics_frame
	# Compare field geometry to the Jolt collision shapes at the centres.
	var space := scene.get_world_3d().direct_space_state
	for s in scene.ground.solids:
		var p := s.frame.origin
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p-Vector3.UP*2,3))
		check(not hit.is_empty() and hit.position.distance_to(p)<0.003,"surface "+s.kind)
	for zone in 6:
		for speed: float in scene.PACES:
			scene.warp(zone)
			await tick(Vector3.ZERO,3)
			var start := scene.player
			var peak := 0.0
			var travel := 12.0 if zone<3 else 10.8
			for n in ceili(travel/speed/DT):
				await tick(Vector3.FORWARD*speed)
				peak = maxf(peak,scene.player.y)
			if zone==4:
				check(scene.player.z> -8.0,"head-on collision")
			else:
				check(scene.player.z<start.z-travel+1.15,"pass "+str(zone)+" speed "+str(speed))
			if zone in [1,2]:
				check(peak>0.8,"high point")
			if zone in [3,5]:
				check(peak>0.09,"low point")
			var curr := scene.player
			await tick(Vector3.BACK*speed)
			check(scene.player.z>curr.z,"reverse after one tick")
			await tick(Vector3.BACK*speed,ceili(travel/speed/DT))
			await tick(Vector3.ZERO,20)
			check(scene.ik.feet[0].planted and scene.ik.feet[1].planted,"stopped")
		print("area ",zone+1,"  frames ",frames,"  errors ",max_error," terrain ",sole_depth," bar ",rail_depth)
	scene.warp(5)
	scene.player = scene.ground.deck.frame*Vector3(0,0,1.45)
	scene.ground.gather(scene.player)
	await tick(Vector3.ZERO,30)
	var start := scene.ground.deck.inv*scene.player
	var right: Vector3 = scene.ground.deck.inv*scene.ik.feet[0].solved
	var origin := scene.player
	for j in 245:
		await tick(Vector3.ZERO)
		check(scene.riding,"idle rider")
		deck_slip = maxf(deck_slip,right.distance_to(scene.ground.deck.inv*scene.ik.feet[0].solved))
	check(scene.player.distance_to(origin)>0.1 and start.distance_to(scene.ground.deck.inv*scene.player)<0.001 and deck_slip<0.001,"deck lock")
	scene.ground.frozen = true
	origin = scene.player
	await tick(Vector3.ZERO,30)
	check(origin.distance_to(scene.player)<0.001,"deck freeze")
	scene.ground.frozen = false
	await tick(Vector3.BACK*4.8,45)
	check(not scene.riding and scene.player.y==0,"deck exit")
	scene.warp(0)
	scene.jump_request = true
	await tick(Vector3.FORWARD*3.6,16)
	check(not scene.grounded and scene.player.y>0.56,"jump rising")
	await tick(Vector3.FORWARD*3.6,31)
	check(scene.grounded,"jump lands")
	for zone in 6:
		scene.warp(zone)
		await tick(Vector3.FORWARD*3.6,60)
		for deg: int in [30,-60,90,-120,150,-180,0]:
			await tick(Vector3.FORWARD.rotated(Vector3.UP,deg_to_rad(deg))*4.8,18)
		await tick(Vector3.RIGHT*4.8,490)
		await tick(Vector3.BACK*4.8,480)
		await tick(Vector3.ZERO,15)
	print("frames=",frames," poses=",bone_frames," target_error=",max_error," terrain=",sole_depth," rail=",rail_depth," deck_slip=",deck_slip)
	check(bone_frames>=frames and max_error<0.001,"solved ankles")
	check(sole_depth<0.001 and rail_depth<0.001,"sole guard")
	print("Free movement failures: ",failures)
	quit(0 if failures==0 else 1)
