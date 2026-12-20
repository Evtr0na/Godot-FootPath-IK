extends Node3D

const Course = preload("res://predictive/course.gd")
const TurnCourse = preload("res://predictive/turn_course.gd")
const DynamicCourse = preload("res://predictive/dynamic_course.gd")
const Robot = preload("res://demo/robot.gd")
const Modifier = preload("res://addons/predictive_ik/predictive_foot_ik.gd")
@export var turns := false
@export var dynamic_course := false
var adaptive := true
var gate_mode := 0 # 0 alternating, 1 sliding, 2 rising, -1 external test
var rebuilding := false
var local_d := 0.0
@export var walk_clip: Animation
const STRIDE := 1.2
const START := -0.381
var course
var yaw_speed := 0.0
@onready var bot: Robot = $Walker
@onready var ik: Modifier = $Walker/PredictiveFootIK
var distance := 0.0
var rate := 1.0
var play := true
var walking := true
var stopping := false
var stop_at := INF
var visual := false
var overlay := true
var mode := 0
var section := 0
var tick := 0
var actual := {}
var manual := false
var frame_step := false
var refresh := false
var reset_pending := true
var view


func _ready() -> void:
	visual = DisplayServer.get_name() != "headless"
	course = DynamicCourse.new() if dynamic_course else (TurnCourse.new() if turns else Course.new())
	if dynamic_course:
		ik.terrain_mask = 1 if adaptive else 5
		if adaptive:
			ik.motion = Modifier.Motion.new()
	add_child(course)
	course.build(visual)
	bot.build_shell()
	if not walk_clip:
		push_error("Assign an in-place animation to walk_clip.")
		set_physics_process(false)
		return
	if not ik.bind_clip(walk_clip):
		push_warning("Check the leg chains and clip. Prediction requires valid landing events.")
	if ik.feet.size() != 2:
		push_error("Expected pelvis and two valid leg chains.")
		set_physics_process(false)
		return
	if not ik.predict:
		mode = 1
	bot.skeleton_updated.connect(_readback)
	if visual:
		if "llvmpipe" in RenderingServer.get_video_adapter_name().to_lower() and Engine.get_write_movie_path().is_empty():
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		view = load("res://predictive/view.gd").new()
		add_child(view)
		view.setup(self)


func _readback() -> void:
	# Skeleton updates may still be queued while the old course is removed.
	if not bot.is_inside_tree():
		return
	for id in bot.get_bone_count():
		actual[id] = bot.global_transform * bot.get_bone_global_pose(id)


func jump_to(index: int) -> void:
	distance = course.SECTIONS[index]
	# Start on a double-support pose just before each exercise.
	distance = floorf(distance / 0.6 + 0.00001) * 0.6
	section = index
	play = true
	walking = true
	stopping = false
	reset_pending = true


func swap_course() -> void:
	var other := "res://predictive/lab.tscn" if turns else "res://predictive/turn_lab.tscn"
	get_tree().change_scene_to_file.call_deferred(other)


func swap_lab() -> void:
	var other := "res://predictive/turn_lab.tscn" if dynamic_course else "res://predictive/dynamic_lab.tscn"
	get_tree().change_scene_to_file.call_deferred(other)


func change_challenge(setting: String) -> void:
	if not dynamic_course:
		return
	if setting == "motion":
		gate_mode = 1 if course.lift_gate else 2
		course.lift_gate = gate_mode == 2
	else:
		if setting == "pitch":
			course.grade_shift = (course.grade_shift+1)%3
		elif setting == "mirror":
			course.mirror = not course.mirror
		else:
			course.reverse_grade = not course.reverse_grade
		course.rebuild()
		rebuilding = true
	jump_to(section)


func toggle_walk() -> void:
	if not walking or stopping:
		walking = true
		stopping = false
	else:
		# If both feet already support the body we can stop immediately.
		if ik.feet[0].planted and ik.feet[1].planted:
			walking = false
		else:
			stop_at = (floorf(distance / 0.6) + 1) * 0.6 + 0.025
			stopping = true
	play = true


func set_mode(index: int) -> void:
	mode = index
	ik.predict = mode == 0
	ik.influence = 0.0 if mode == 2 else 1.0
	refresh = not play
	if refresh:
		for f in ik.feet:
			f.handoff = Vector3.ZERO


func _physics_process(delta: float) -> void:
	if rebuilding:
		rebuilding = false
		return
	if manual:
		return
	if frame_step:
		play = true
		step(delta)
		play = false
		frame_step = false
	else:
		step(delta)


func step(dt: float) -> void:
	if not play and not reset_pending and not refresh:
		return
	var speed := STRIDE / walk_clip.length * rate
	ik.stop_timeout = 0.62 / rate
	var request := walking and not stopping
	if walking and not reset_pending and play:
		distance += speed * dt
		if stopping and distance >= stop_at:
			distance = stop_at
			stopping = false
			walking = false
	if distance >= course.END:
		jump_to(0)
	var previous_section := section
	for i in course.SECTIONS.size():
		if distance >= floorf(float(course.SECTIONS[i]) / 0.6 + 0.00001) * 0.6 - 0.000001:
			section = i
	if dynamic_course and previous_section != section:
		reset_pending = true
	if reset_pending:
		ik.reset_state()
	var pose := Transform3D(Basis.IDENTITY, Vector3.BACK * (START+distance))
	if dynamic_course:
		local_d = maxf(0,distance-course.SECTIONS[section])
		pose = course.pose(section,local_d)
		if reset_pending:
			if gate_mode >= 0:
				course.lift_gate = gate_mode == 2 or (gate_mode == 0 and section % 2 == 1)
			course.clock = local_d / (STRIDE / walk_clip.length)
		course.advance_gate(section,dt if play and not reset_pending else 0.0,rate)
	elif turns:
		pose = TurnCourse.pose(distance)
	var top := pose.origin + Vector3.UP * 2.5
	var ground := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(top, top - Vector3.UP * 4, 1))
	if ground.is_empty():
		push_error("Controller left the track at %.4f" % distance)
		return
	pose.origin = ground.position
	bot.transform = pose
	yaw_speed = TurnCourse.curvature(distance) * speed if turns and walking else 0.0
	if dynamic_course:
		yaw_speed = course.curvature(section,local_d)*speed if walking else 0.0
		if ik.motion:
			ik.terrain_mask = 1 if ik.predict else 5
			ik.motion.begin_frame((course.EXIT-local_d)/speed)
			ik.motion.track(course.box,course.velocity,1.28)
	var t := distance * walk_clip.length / STRIDE
	ik.gait.apply(bot, t)
	ik.prepare(dt, t, rate, pose.basis.z * speed if walking else Vector3.ZERO, request, true, yaw_speed)
	refresh = false
	bot.advance(dt)
	if visual:
		view.update_view(dt, reset_pending)
	reset_pending = false
	tick += 1


func run_lab() -> void:
	get_tree().change_scene_to_file.call_deferred("res://running/lab.tscn")
