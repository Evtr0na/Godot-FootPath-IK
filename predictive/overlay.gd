extends Control
const WHITE := Color("f2f7fc")
const AQUA := Color("56efd2")
const GOLD := Color("ffb652")
const MUTED := Color("adc2d6")
const BLUE := Color("7ad6ff")
const DARK := Color("0c1929")
const BAR := Color("0b192cee")
const EDGE := Color("344961")
const MODES := ["预测 IK", "普通贴地", "原动画"]
var app
var view
var font := SystemFont.new()
var bold := SystemFont.new()
var buttons := {}
var skins := {}
var menu_x := 0.0
var menu_y := 0.0
var line_y := 0.0
var old_section := -1
var old_state := ""
var speed_options := [0.25, 0.5, 1.0, 1.5]
var speed_idx := 2


func _init() -> void:
	if ResourceLoader.exists("res://park/lettering.otf"):
		var fallback: Font = load("res://park/lettering.otf")
		font.fallbacks = [fallback]
		bold.fallbacks = [fallback]


func setup(lab: Node, v: Node) -> void:
	app = lab
	view = v
	mouse_filter = MOUSE_FILTER_IGNORE
	font.font_names = PackedStringArray(["Noto Sans CJK SC", "Microsoft YaHei", "PingFang SC", "WenQuanYi Micro Hei"])
	bold.font_names = font.font_names
	bold.font_weight = 700
	for i in 6:
		_btn("s"+str(i), "%02d    %s" % [i+1, app.course.LABELS[i]], func(): app.jump_to(i))
	for i in 3:
		_btn("m"+str(i), MODES[i], func(): app.set_mode(i))
	_btn("route", "切到直线   T" if app.turns else "切到弯道   T", func(): app.swap_course())
	_btn("lab", "普通弯道   A" if app.dynamic_course else "急转测试   A", func(): app.swap_lab())
	_btn("runner","奔跑   B",func(): app.run_lab())
	if app.dynamic_course:
		_btn("mirror","反向转弯   Q",func(): app.change_challenge("mirror"))
		_btn("grade","切换坡向   F",func(): app.change_challenge("grade"))
		_btn("pitch","切换坡度   G",func(): app.change_challenge("pitch"))
		_btn("motion","切换障碍   M",func(): app.change_challenge("motion"))
	_btn("debug", "轨迹   D", func(): app.overlay = not app.overlay)
	_btn("play", "", func(): app.play = not app.play)
	_btn("stop", "", func(): app.toggle_walk())
	_btn("speed", "", func():
		speed_idx = (speed_idx + 1) % speed_options.size()
		app.rate = speed_options[speed_idx])
	_btn("reset", "重播   R", func():
		view.reset_camera()
		app.jump_to(app.section))
	sync()


func _skin(bg: Color, radius: int, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var k := [bg, radius, border]
	if skins.has(k):
		return skins[k]
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	if border.a > 0:
		s.set_border_width_all(1)
	skins[k] = s
	return s


func _btn(id: String, title: String, callback: Callable) -> void:
	var b := Button.new()
	add_child(b)
	b.text = title
	b.focus_mode = FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_override("font", bold)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_stylebox_override("pressed", _skin(WHITE, 9))
	b.add_theme_color_override("font_pressed_color", DARK)
	b.pressed.connect(func():
		callback.call()
		sync())
	buttons[id] = b


func _tint(id: String, selected: bool) -> void:
	var b: Button = buttons[id]
	b.add_theme_stylebox_override("normal", _skin(AQUA if selected else Color("20334a"), 9))
	b.add_theme_stylebox_override("hover", _skin(Color("9cffe8") if selected else EDGE, 9))
	b.add_theme_color_override("font_color", DARK if selected else WHITE)
	b.add_theme_color_override("font_hover_color", DARK if selected else WHITE)


func _place(id: String, x: float, y: float, w: float, h: float) -> void:
	var b: Button = buttons[id]
	b.position = Vector2(x, y).round()
	b.size = Vector2(w, h).round()


func layout(dims: Vector2) -> void:
	if size == dims and menu_y > 0:
		return
	size = dims
	menu_x = (size.x - 1196) * 0.5
	menu_y = size.y - 134
	line_y = menu_y + 62
	for i in 6:
		_place("s"+str(i), menu_x + 16 + i * 195, menu_y + 13, 188, 39)
	for i in 3:
		_place("m"+str(i), size.x - 497 + i * 112, 36, 106, 41)
	_place("route", size.x - 645, 36, 128, 41)
	_place("lab", size.x - 779, 36, 126, 41)
	_place("runner",size.x-891,36,104,41)
	if app.dynamic_course:
		for j in 4:
			_place(["mirror","grade","pitch","motion"][j],42,417+46*j,154,37)
	_place("debug", size.x - 134, 36, 92, 41)
	_place("play", menu_x + 16, line_y + 11, 110, 35)
	_place("stop", menu_x + 134, line_y + 11, 103, 35)
	_place("speed", menu_x + 245, line_y + 11, 82, 35)
	_place("reset", menu_x + 335, line_y + 11, 94, 35)


func sync() -> void:
	for i in 6:
		_tint("s"+str(i), i == app.section)
	for i in 3:
		_tint("m"+str(i), i == app.mode)
	for id: String in ["play", "stop", "reset", "speed"]:
		_tint(id, false)
	_tint("route", false)
	_tint("lab",false)
	_tint("runner",false)
	if app.dynamic_course:
		for id: String in ["mirror","grade","pitch","motion"]:
			_tint(id,false)
		for i in 6:
			var direction := "左转" if app.course.angle(i)>0 else "右转"
			buttons["s"+str(i)].text = "%s %s    %+.0f°坡" % [direction,app.course.LABELS[i],app.course.grade(i)]
	_tint("debug", app.overlay)
	buttons.play.text = "暂停  Space" if app.play else "继续  Space"
	buttons.stop.text = "停步中" if app.stopping else ("停步   W" if app.walking else "起步   W")
	buttons.speed.text = str(app.rate) + " ×"
	old_section = app.section
	old_state = str(app.walking, app.stopping)
	queue_redraw()


func _process(_delta: float) -> void:
	if app and (old_section != app.section or old_state != str(app.walking, app.stopping)):
		sync()


func _text(at: Vector2, label: String, px := 16, color := WHITE, heavy := false) -> void:
	draw_string(bold if heavy else font, at.round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _line(a: Vector2, b: Vector2, col: Color, width: float) -> void:
	draw_line(a, b, Color("061726d6"), width+2.6, true)
	draw_line(a, b, col, width, true)


func _dot(at: Vector2, color: Color, r := 5.0) -> void:
	draw_circle(at, r + 1.8, DARK, true, -1, true)
	draw_circle(at, r, color, true, -1, true)


func _project(p: Vector3) -> Vector2:
	return view.cam.unproject_position(p)


func _foot_display(i: int) -> void:
	var foot = app.ik.feet[i]
	if not app.actual.has(foot.tip):
		return
	var ankle: Vector3 = app.actual[foot.tip].origin
	if foot.predicting:
		var shown: PackedVector3Array = foot.overlay_path if not foot.overlay_path.is_empty() else foot.path
		for j in range(1, shown.size()):
			_line(_project(shown[j-1]), _project(shown[j]), GOLD, 3)
		for point: Vector3 in shown:
			_dot(_project(point), GOLD, 3.5)
		var trail: PackedVector3Array = view.traces[i]
		for j in range(1, trail.size()):
			_line(_project(trail[j-1]), _project(trail[j]), BLUE, 2.2)
		var goal: Vector3 = foot.landing.position
		var tangent := Vector3.RIGHT
		var forward: Vector3 = tangent.cross(foot.landing.normal)
		var prev := _project(goal + tangent * 0.092)
		for k in range(1, 33):
			var angle := TAU*k/32.0
			var p := _project(goal + (tangent * cos(angle) + forward * sin(angle)) * 0.092)
			_line(prev, p, AQUA, 1.9)
			prev = p
		_dot(_project(goal), AQUA, 4)
		var pointer := _project(goal) + Vector2(56,-52)
		_line(_project(goal), pointer, AQUA, 1.25)
		draw_style_box(_skin(BAR,7,EDGE), Rect2(pointer - Vector2(0,18),Vector2(133,35)))
		_text(pointer+Vector2(11,5),"落点   %.2f s" % foot.remaining,15,AQUA,true)
	if foot.planted and not foot.anchor.is_empty():
		var anchor := _project(foot.anchor.position)
		_line(anchor, _project(ankle), AQUA, 1.7)
		_dot(anchor, AQUA, 4)
	_dot(_project(ankle), BLUE if not foot.planted else AQUA, 4.5)


func _draw() -> void:
	if not app:
		return
	if app.overlay and app.mode != 2:
		for i in 2:
			_foot_display(i)
	var icon := Vector2(42, 34)
	draw_style_box(_skin(AQUA,14),Rect2(icon,Vector2(53,53)))
	var logo := PackedVector2Array()
	for i in 21:
		var u := i/20.0
		logo.append(icon + Vector2(10+u*33, 36-u*8-15*sin(PI*u)))
	draw_polyline(logo,DARK,3.0,true)
	for j in [0, 10, 20]:
		draw_circle(logo[j],4,DARK,true,-1,true)
	_text(Vector2(111, 60), "急转与动态避障" if app.dynamic_course else ("弯道足部 IK" if app.turns else "预测足部 IK"), 28, WHITE, true)
	_text(Vector2(113, 85), "FOOTPATH   /   GODOT  4.7", 13, MUTED, true)
	if app.overlay and app.mode != 2:
		var items := ["地形包络","脚踝轨迹","目标落点"]
		var colors := [GOLD, BLUE, AQUA]
		for i in 3:
			var at := Vector2(45, 130+30*i)
			draw_line(at,at+Vector2(25,0),colors[i],2.2,true)
			_dot(at+Vector2(12,0),colors[i],3.4)
			_text(at+Vector2(39,6),items[i],15,WHITE)
		if app.ik.feet.size() == 2:
			_draw_meter()
		if app.dynamic_course:
			_dynamic_indicator()
		elif app.turns:
			_turn_indicator()
	draw_style_box(_skin(BAR,18,EDGE),Rect2(menu_x,menu_y,1196,119))
	draw_line(Vector2(menu_x+16,line_y),Vector2(menu_x+1180,line_y),EDGE,2)
	draw_line(Vector2(menu_x+16,line_y),Vector2(menu_x+16+1164*app.distance/app.course.END,line_y),AQUA,2.5)
	_text(Vector2(menu_x+459,line_y+34),"拖动旋转    滚轮缩放    句号键逐帧    H 隐藏面板",14,MUTED)
	_text(Vector2(menu_x+949,line_y+34),"行进距离    %05.2f  /  %.2f m" % [app.distance,app.course.END],15,WHITE,true)


func _draw_meter() -> void:
	var at := Vector2(size.x-284, 103)
	draw_style_box(_skin(BAR,15,EDGE),Rect2(at,Vector2(242,154)))
	for i in 2:
		var f = app.ik.feet[i]
		var p := at + Vector2(18,33+39*i)
		_text(p, "右脚" if i == 0 else "左脚",16,WHITE,true)
		var label := "支撑" if f.planted else ("预测" if f.predicting else "摆动")
		var col := AQUA if f.planted else BLUE
		_text(p+Vector2(58,0),label,15,col,true)
		_text(p+Vector2(111,0),"抬脚 %4.1f cm" % (f.lift * 100.0),14,MUTED)
	draw_line(at+Vector2(18,89),at+Vector2(224,89),EDGE,1)
	_text(at+Vector2(18,116),"骨盆修正",14,MUTED)
	_text(at+Vector2(135,116),"%+.1f cm" % (app.ik.pelvis_offset*100.0),16,WHITE,true)
	draw_rect(Rect2(at+Vector2(18,132),Vector2(206,4)),EDGE)
	var x := clampf(app.ik.pelvis_offset * 480,-103,103)
	draw_rect(Rect2(at+Vector2(121+minf(x,0),132),Vector2(absf(x),4)),GOLD)
	draw_rect(Rect2(at+Vector2(120,129),Vector2(2,10)),WHITE)

func _turn_indicator() -> void:
	var p := Vector2(42,223)
	draw_style_box(_skin(BAR,13,EDGE),Rect2(p, Vector2(210,112)))
	var active: int = app.section
	var u: float = clampf((app.distance-active*app.course.LENGTH)/app.course.LENGTH,0,1)
	var direction := "左" if active % 2 == 0 else "右"
	_text(p+Vector2(16,31), "向%s转   %02d° / 90°" % [direction,roundi(u*90)],16,WHITE,true)
	_text(p+Vector2(16,57), "角速度  %4.1f°/s" % absf(rad_to_deg(app.yaw_speed)),14,MUTED)
	var route := PackedVector2Array()
	var rotation := Basis(Vector3.UP,-PI/4.0)
	for i in 121:
		var pt: Vector3 = rotation * app.course.pose(i*app.course.END/120.0).origin
		route.append(p+Vector2(16+pt.z*9.12,89-pt.x*12.0))
	draw_polyline(route,EDGE,4,true)
	draw_polyline(route.slice(active*20,active*20+21),AQUA,4,true)
	_dot(route[active*20+roundi(20*u)],GOLD,5)


func _dynamic_indicator() -> void:
	var p := Vector2(42,223)
	var i: int = app.section
	var c = app.course
	var angle: float = c.angle(i)
	var done: float = clampf((app.local_d-c.ENTRY)/(c.EXIT-c.ENTRY),0,1)
	draw_style_box(_skin(BAR,15,EDGE),Rect2(p,Vector2(226,179)))
	_text(p+Vector2(16,32),"%s转   %.0f° / %.0f°" % ["左" if angle>0 else "右",absf(angle)*done,absf(angle)],18,WHITE,true)
	draw_rect(Rect2(p+Vector2(16,48),Vector2(194,4)),EDGE)
	draw_rect(Rect2(p+Vector2(16,48),Vector2(194*done,4)),AQUA)
	_text(p+Vector2(16,81),"转速  %4.1f°/s" % absf(rad_to_deg(app.yaw_speed)),15,MUTED)
	_text(p+Vector2(16,109),"坡面  %+.0f°" % c.grade(i),15,WHITE)
	draw_line(p+Vector2(16,123),p+Vector2(210,123),EDGE)
	var value: float = maxf(c.exposed,0.0) if c.lift_gate else c.offset
	var name_text := "升降高度" if c.lift_gate else "横移位置"
	_text(p+Vector2(16,155),"%s   %+.1f cm" % [name_text,100*value],16,GOLD,true)
