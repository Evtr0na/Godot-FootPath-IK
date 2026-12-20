extends SceneTree
## Compare an identical animation and time with different geometry and modes.
const Lab = preload("res://predictive/lab.tscn")
var app


func _initialize() -> void:
	call_deferred("run")


func sample(mode: int, offset: float) -> Array:
	app.course.blocks[0].position.x = offset
	app.set_mode(mode)
	app.jump_to(0)
	await physics_frame
	var ahead := 0.0
	var penetration := 0.0
	var support := 0.0
	var time := 0.0
	while app.distance < 1.79:
		for foot in app.ik.feet:
			var pose: Transform3D = app.actual[foot.tip]
			if foot.tip == app.ik.feet[0].tip and app.distance > 0.8 and app.distance < 1.02:
				if foot.reference.origin.z <= 0.75:
					ahead = pose.origin.y
					time = app.distance / (app.STRIDE / app.walk_clip.length)
			for z: float in [-0.14, -0.07, 0.0, 0.06, 0.12, 0.18, 0.248]:
				var sole := pose * Vector3(0, -0.115, z)
				var hit: Dictionary = app.ik.terrain.ground(sole)
				if not hit.is_empty():
					penetration = maxf(penetration,hit.position.y-sole.y)
			if foot.planted:
				support = maxf(support,pose.origin.distance_to(foot.target))
		await physics_frame
	print("mode %d | obstacle x %.1f m | t=%.3f s ankle %.2f cm | worst sole penetration %.3f cm | support error %.3f cm" % [
		mode,offset,time,ahead*100,penetration*100,support*100])
	return [ahead,penetration]


func run() -> void:
	app = Lab.instantiate()
	root.add_child(app)
	await physics_frame
	await physics_frame
	var fk := await sample(2,0)
	var ground := await sample(1,0)
	var predictive := await sample(0,0)
	var clear := await sample(0,4.0)
	var ok: bool = predictive[0] > ground[0]+0.09 and predictive[1] < 0.0001 and ground[1] > 0.01
	ok = ok and clear[0] < predictive[0]-0.09 and absf(clear[0] - fk[0]) < 0.01
	print("Geometry and mode comparison: ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
