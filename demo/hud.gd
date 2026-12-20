extends Control
## UI lives in the demo only. All sliders change the running modifiers or
## geometry directly, and metrics come from the last processed skeleton.

const INK := Color("14283f")
const MUTED := Color("50677b")
const ACCENT := Color("00796e")
const AQUA := Color("29edd3")
const TRACK := Color("dce6ed")
const PALE := Color("f7fafc")
const W := 316.0
const H := 642.0
var app
var font := SystemFont.new()
var bold := SystemFont.new()
var panel := Control.new()
var controls := {}
var sliders := {}
var tabs: Array[Button] = []
var pos := Vector2.ZERO
var frame_style := StyleBoxFlat.new()
var switch_style := StyleBoxFlat.new()
var icon_style := StyleBoxFlat.new()
var track_style := StyleBoxFlat.new()
var play: Button
var restart: Button
var bar_y := 0.0


func _style(bg: Color, r: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(r)
	return s


func setup(ref: Node) -> void:
	app = ref
	mouse_filter = MOUSE_FILTER_IGNORE
	font.font_names = PackedStringArray(["Noto Sans CJK SC", "Microsoft YaHei", "PingFang SC", "WenQuanYi Micro Hei"])
	bold.font_names = font.font_names
	bold.font_weight = 700
	frame_style = _style(Color("fbfdfffa"), 22)
	frame_style.shadow_color = Color("1636561c")
	frame_style.shadow_size = 18
	frame_style.shadow_offset = Vector2(1, 8)
	switch_style = _style(ACCENT, 12)
	icon_style = _style(INK, 13)
	track_style = _style(TRACK, 4)
	add_child(panel)
	panel.size = Vector2(W, H)
	panel.mouse_filter = MOUSE_FILTER_STOP
	_toggle("ik", 73, func(): app.set_ik(not app.enabled))
	_toggle("auto", 120, func(): app.automatic = not app.automatic)
	_toggle("draw", 167, func(): app.overlay = not app.overlay)
	for i in 3:
		var tab := _button(panel, ["球体", "胶囊", "方盒"][i], Vector2(25 + i * 90, 260), Vector2(86, 35))
		tab.pressed.connect(func():
			app.stage.set_shape(i, app.stage.radius)
			sync())
		tabs.append(tab)
	_slider("size", 309, 0.12, 0.34, func(v): app.stage.set_shape(app.stage.shape_type, v))
	_slider("range", 372, 0.05, 0.36, func(v): app.set_fade(v))
	_slider("lift", 435, 0.0, 0.26, func(v): app.lift = v)
	play = _button(self, "", Vector2.ZERO, Vector2(110, 42))
	play.pressed.connect(func():
		app.paused = not app.paused
		sync())
	restart = _button(self, "复位   R", Vector2.ZERO, Vector2(96, 42))
	restart.pressed.connect(func(): app.reset())
	sync()


func _button(parent: Control, label: String, at: Vector2, dims: Vector2) -> Button:
	var b := Button.new()
	parent.add_child(b)
	b.position = at
	b.size = dims
	b.text = label
	b.focus_mode = FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_override("font", bold)
	b.add_theme_font_size_override("font_size", 15)
	_paint_button(b, false)
	return b


func _paint_button(b: Button, on: bool) -> void:
	b.add_theme_stylebox_override("normal", _style(INK if on else Color("e7eef3"), 9))
	b.add_theme_stylebox_override("hover", _style(MUTED if on else Color("d3e3eb"), 9))
	b.add_theme_stylebox_override("pressed", _style(ACCENT, 9))
	for k in ["font_color", "font_hover_color"]:
		b.add_theme_color_override(k, Color.WHITE if on else INK)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)


func _toggle(id: String, y: float, callback: Callable) -> void:
	var b := Button.new()
	b.flat = true
	b.focus_mode = FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	panel.add_child(b)
	b.position = Vector2(16, y - 3)
	b.size = Vector2(284, 40)
	for k in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(k, StyleBoxEmpty.new())
	b.pressed.connect(func():
		callback.call()
		sync())
	controls[id] = b


func _slider(id: String, y: float, minimum: float, maximum: float, update: Callable) -> void:
	var s := HSlider.new()
	panel.add_child(s)
	s.position = Vector2(25, y + 25)
	s.size = Vector2(W - 50, 22)
	s.min_value = minimum
	s.max_value = maximum
	s.step = 0.01
	s.focus_mode = FOCUS_NONE
	s.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for k in ["slider", "grabber_area", "grabber_area_highlight"]:
		s.add_theme_stylebox_override(k, empty)
	var blank := ImageTexture.create_from_image(Image.create(16, 16, false, Image.FORMAT_RGBA8))
	for k in ["grabber", "grabber_highlight", "grabber_disabled"]:
		s.add_theme_icon_override(k, blank)
	s.value_changed.connect(update)
	sliders[id] = s


func layout(dims: Vector2) -> void:
	size = dims
	pos = Vector2(size.x - W - 36, (size.y - H) * 0.5).round()
	panel.position = pos
	bar_y = size.y - 68
	play.position = Vector2(42, bar_y)
	restart.position = Vector2(162, bar_y)


func sync() -> void:
	play.text = "继续播放" if app.paused else "暂停动画"
	_paint_button(play, true)
	for i in tabs.size():
		_paint_button(tabs[i], i == app.stage.shape_type)
	sliders.size.set_value_no_signal(app.stage.radius)
	sliders.range.set_value_no_signal(app.fade)
	sliders.lift.set_value_no_signal(app.lift)
	queue_redraw()


func _text(at: Vector2, label: String, px: int, color: Color, heavy := false) -> void:
	draw_string(bold if heavy else font, at.round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _draw() -> void:
	if not app:
		return
	if app.overlay:
		_draw_contacts()
	draw_style_box(icon_style, Rect2(42, 38, 54, 54))
	var a := Vector2(55, 75)
	var b := Vector2(68, 54)
	var c := Vector2(84, 70)
	draw_polyline([a, b, c], AQUA, 3, true)
	for v: Vector2 in [a, b, c]:
		draw_circle(v, 5, INK, true, -1, true)
		draw_circle(v, 4, Color.WHITE, false, 2.3, true)
	_text(Vector2(112, 64), "包络自动 IK", 29, INK, true)
	_text(Vector2(114, 89), "ENVELOPE   /   GODOT  4", 13, MUTED, true)
	_text(Vector2(282, bar_y + 27), "左键拖动物体     右键旋转视角     滚轮缩放     Shift + 滚轮调深度", 15, MUTED)
	draw_style_box(frame_style, Rect2(pos, Vector2(W, H)))
	_text(pos + Vector2(25, 45), "接触控制", 22, INK, true)
	var chip := pos + Vector2(W - 83, 36)
	draw_circle(chip, 4, ACCENT if app.enabled else MUTED, true, -1, true)
	_text(chip + Vector2(11, 5), "IK 开" if app.enabled else "IK 关", 14, ACCENT if app.enabled else MUTED, true)
	for y: float in [63, 215, 500]:
		draw_line(pos + Vector2(25, y), pos + Vector2(W-25, y), TRACK, 1.25)
	_draw_switch("ik", "自动 IK", "I", app.enabled)
	_draw_switch("auto", "物体自动移动", "A", app.automatic)
	_draw_switch("draw", "显示包络与接触点", "D", app.overlay)
	_text(pos + Vector2(25, 245), "包络形状", 16, INK, true)
	_draw_slider("size", "物体尺寸")
	_draw_slider("range", "衰减外沿")
	_draw_slider("lift", "踏板升幅")
	_text(pos + Vector2(25, 534), "IK 权重", 17, INK, true)
	for i in 4:
		var ik = (app.bot.hands + app.bot.feet)[i]
		var val: float = ik.weight * ik.influence
		var at := pos + Vector2(25 + 142 * (i % 2), 564 + 41 * floori(i / 2.0))
		_text(at, ["右手", "左手", "右脚", "左脚"][i], 14, MUTED)
		_text(at + Vector2(75, 0), "%3d%%" % roundi(val * 100), 14, INK, true)
		draw_style_box(track_style, Rect2(at + Vector2(0, 9), Vector2(122, 5)))
		if val > 0.01:
			draw_style_box(switch_style, Rect2(at + Vector2(0, 9), Vector2(122 * val, 5)))


func _draw_switch(id: String, title: String, key_name: String, on: bool) -> void:
	var at: Vector2 = pos + controls[id].position + Vector2(9, 20)
	_text(at + Vector2(0, 6), title, 16, INK)
	draw_style_box(track_style, Rect2(at + Vector2(173, -11), Vector2(23, 22)))
	_text(at + Vector2(181, 5), key_name, 13, MUTED, true)
	var start := at + Vector2(223, 0)
	var bg := ACCENT if on else Color("abc0ce")
	draw_line(start + Vector2(12, 0), start + Vector2(32, 0), bg, 24)
	for dx: int in [12, 32]:
		draw_circle(start + Vector2(dx, 0), 12, bg, true, -1, true)
	draw_circle(start + Vector2(32 if on else 12, 0), 9, Color.WHITE, true, -1, true)


func _draw_slider(id: String, title: String) -> void:
	var s: HSlider = sliders[id]
	var at := pos + s.position + Vector2(0, 11)
	_text(at - Vector2(0, 18), title, 15, MUTED)
	_text(at + Vector2(215, -18), "%2d cm" % roundi(s.value * 100), 15, INK, true)
	var end := at + Vector2(8 + (s.size.x - 16) * s.ratio, 0)
	draw_line(at, at + Vector2(s.size.x, 0), TRACK, 5)
	draw_line(at, end, ACCENT, 5)
	draw_circle(end, 8.5, ACCENT, true, -1, true)
	draw_circle(end, 4.5, Color.WHITE, true, -1, true)


func _draw_contacts() -> void:
	var cam: Camera3D = app.camera
	var center := cam.unproject_position(app.stage.ball.position)
	var scale3: float = size.y / cam.size
	var r: float = app.stage.radius
	var probe: float = app.bot.hands[0].probe_radius
	var offset: float = (probe + app.fade) * scale3
	var outline := PackedVector2Array()
	for i in 129:
		var angle := TAU * i / 128
		var normal := Vector2(cos(angle), sin(angle))
		var outside: Vector2
		match app.stage.shape_type:
			0:
				outside = center + normal * (r * scale3 + offset)
			1:
				var axis := cam.unproject_position(app.stage.ball.position + Vector3.UP * r * 0.55) - center
				outside = center + axis * signf(axis.dot(normal)) + normal * (r * 0.85 * scale3 + offset)
			2:
				var dir := cam.basis.x * normal.x - cam.basis.y * normal.y
				var half: Vector3 = app.stage.ball.shape.size * 0.5
				outside = cam.unproject_position(app.stage.ball.position + dir.sign() * half) + normal * offset
		outline.append(outside)
	for i in range(0, 128, 2):
		draw_line(outline[i], outline[i+1], Color("143b52a6"), 2.8, true)
		draw_line(outline[i], outline[i+1], Color("77fff0fa"), 1.35, true)
	for ik in app.bot.hands + app.bot.feet:
		if not app.pose_points.has(ik.end_bone):
			continue
		var point: Vector3 = app.pose_points[ik.end_bone]
		var actual := cam.unproject_position(point)
		var fk := cam.unproject_position(ik.fk_position)
		var weight: float = ik.weight * ik.influence
		if weight > 0.01:
			var contact := cam.unproject_position(ik.target_position - ik.contact_normal * ik.probe_radius)
			draw_line(actual, contact, INK, 3.3, true)
			draw_line(actual, contact, AQUA, 1.7, true)
			draw_circle(contact, 5.3, INK, true, -1, true)
			draw_circle(contact, 3.6, AQUA, true, -1, true)
			if actual.distance_to(fk) > 9.0:
				draw_dashed_line(fk, actual, Color("193146ac"), 1.5, 4)
				draw_circle(fk, 3.5, Color("fff7ec"), false, 1.5, true)
		draw_circle(actual, 7.2, INK, true, -1, true)
		draw_circle(actual, 5.3, AQUA if weight > 0.05 else Color.WHITE, false, 2.5, true)
