extends Node3D
const Track = preload("res://running/track.gd")
const Runner = preload("res://addons/predictive_ik/running_ik.gd")
const Robot = preload("res://demo/robot.gd")
@onready var bot: Robot = $Walker
@onready var ik: Runner = $Walker/RunningFootIK
var course := Track.new()
var actual := {}
var visual := false
var section := 0
var preset := 0
var auto_speed := true
var auto_reverse := true
var flip := false
var up_down := false
var shift := 0
var play := true
var manual := false
var overlay := true
var slow := false
var step_frame := false
var pending := true
var elapsed := 0.0
var distance := 0.0
var return_at := 7.65
var reversed_at := -INF
var flips := 0
var frame_id := 0
var view


func _ready() -> void:
	visual = DisplayServer.get_name() != "headless"
	add_child(course)
	course.build(visual)
	bot.build_shell()
	bot.skeleton_updated.connect(_readback)
	if "--rail-turn" in OS.get_cmdline_user_args():
		return_at = 4.91
		jump_to(3)
	else:
		jump_to(0)
	if visual:
		view = load("res://running/view.gd").new()
		add_child(view)
		view.setup(self)


func _readback() -> void:
	if not bot.is_inside_tree():
		return
	for i in bot.get_bone_count():
		actual[i] = bot.global_transform*bot.get_bone_global_pose(i)


func jump_to(i: int) -> void:
	section = i
	if auto_speed:
		preset = i%3
	var sign_x := 1 if (i%2==0)!=flip else -1
	var sign_y := 1 if (i%2==0)!=up_down else -1
	configure(Track.ANGLES[i]*sign_x,absi(Track.PITCH[(i+shift)%3])*sign_y,preset)


func configure(angle: float,slope: float,index: int) -> void:
	preset = index
	course.configure(angle,slope)
	ik.start(course,index)
	play = true
	pending = true
	elapsed = 0
	distance = 0
	flips = 0
	reversed_at = -INF
	frame_id = 0


func select_speed(i: int) -> void:
	auto_speed = false
	preset = i
	jump_to(section)


func set_reversal_marker() -> void:
	return_at = 4.91 if return_at>5.0 else 7.65
	auto_reverse = true
	jump_to(section)


func turn_back() -> void:
	if not ik.initialized:
		return
	ik.reverse_now()
	reversed_at = elapsed
	flips += 1


func _physics_process(dt: float) -> void:
	if manual:
		return
	if play or pending or step_frame:
		step(dt*(0.35 if slow else 1.0))
		step_frame = false


func step(dt: float) -> void:
	if pending:
		dt = 0.0
	else:
		if auto_reverse and flips==0 and distance>=return_at:
			turn_back()
		if not manual and ((ik.commanded<0 and distance<=0) or distance>8.45):
			jump_to((section+1)%6)
			dt = 0.0
	elapsed += dt
	distance += ik.commanded*ik.speed*dt
	course.move_at(elapsed)
	if pending:
		# Rebuilt collision geometry can be registered on the next tick.
		var p := course.deck.global_position
		var probe := PhysicsRayQueryParameters3D.create(p+Vector3.UP,p-Vector3.UP,1)
		if get_world_3d().direct_space_state.intersect_ray(probe).is_empty():
			return
	ik.run_tick(distance,dt)
	if visual:
		view.update_view(dt,pending)
	pending = false
	frame_id += 1


func option(setting: String) -> void:
	match setting:
		"platform": course.moving = not course.moving
		"grade": up_down = not up_down
		"mirror": flip = not flip
		"pitch": shift = (shift+1)%3
	jump_to(section)


func walk_lab() -> void:
	get_tree().change_scene_to_file.call_deferred("res://predictive/dynamic_lab.tscn")
