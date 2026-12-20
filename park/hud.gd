extends Control
const DARK := Color("12253bf5")
const TILE := Color("243c55")
const LIGHT := Color("c0d2e3")
const MINT := Color("68f2cb")
const AMBER := Color("ff9d56")
var app
var view
var face: Font
var areas := {}
var help_open := false
var panel := StyleBoxFlat.new()
var tab_x := 0.0
var tab_y := 0.0


func setup(lab: Node,v: Node) -> void:
	app = lab
	view = v
	face = app.ground.art.font
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	refresh()


func toggle_help() -> void:
	help_open = not help_open
	app.stop()
	refresh()


func refresh() -> void:
	tab_x = (size.x-894)*0.5
	tab_y = size.y-82
	areas.clear()
	for i in 6:
		areas[i] = Rect2(tab_x+10+i*146,tab_y+9,142,46)
	var x := size.x-22.0
	for item in [["help",46],["reset",77],["ik",96],["slow",77],["freeze",102],["pace",127]]:
		x -= item[1]
		areas[item[0]] = Rect2(x,22,item[1],44)
		x -= 7
	areas["jump"] = Rect2(size.x-126,size.y-78,104,50)
	if help_open:
		areas["close"] = Rect2(size.x*0.5-84,size.y*0.5+167,168,44)
	queue_redraw()


func _has_point(p: Vector2) -> bool:
	if help_open:
		return true
	for r: Rect2 in areas.values():
		if r.has_point(p):
			return true
	return false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		app.use_pad = false
		if help_open:
			toggle_help()
			return
		for k in areas:
			if areas[k].has_point(event.position):
				match k:
					"help": toggle_help()
					"reset": app.warp(app.station)
					"ik": app.overlay = not app.overlay
					"slow": app.slow = not app.slow
					"pace": app.speed_index = (app.speed_index+1)%4
					"freeze": app.ground.frozen = not app.ground.frozen
					"jump": app.jump_request = true
					_: app.warp(k)
				return


func _box(r: Rect2,c: Color,radius := 10) -> void:
	panel.bg_color = c
	panel.set_corner_radius_all(radius)
	draw_style_box(panel,r)


func _text(t: String,x: float,y: float,px: int,c := Color.WHITE) -> void:
	draw_string(face,Vector2(x,y),t,HORIZONTAL_ALIGNMENT_LEFT,-1,px,c)


func _mid(t: String,r: Rect2,px: int,c := Color.WHITE) -> void:
	draw_string(face,Vector2(r.position.x,r.get_center().y+px*0.365),t,HORIZONTAL_ALIGNMENT_CENTER,r.size.x,px,c)


func _path(points: PackedVector3Array,color: Color) -> void:
	var last := Vector2.ZERO
	for p in points:
		if view.cam.is_position_behind(p):
			last = Vector2.ZERO
			continue
		var projected: Vector2 = view.cam.unproject_position(p)
		if last!=Vector2.ZERO:
			draw_line(last,projected,Color("1a233da9"),6,true)
			draw_line(last,projected,color,3,true)
		last = projected


func _debug() -> void:
	for i in 2:
		var f = app.ik.feet[i]
		_path(f.path,Color("ffb326"))
		_path(view.traces[i],Color("36a0ff"))
		var patch: Vector3 = f.landing.position if f.predicting else f.target-f.orientation.y*0.115
		if view.cam.is_position_behind(patch):
			continue
		var at: Vector2 = view.cam.unproject_position(patch)
		draw_circle(at,10,DARK)
		draw_circle(at,7,MINT if f.planted else AMBER)
	_box(Rect2(22,130,228,66),DARK)
	_text("左脚  "+_state(1)+"     右脚  "+_state(0),38,156,15)
	_text("骨盆修正   %+.1f cm" % (app.ik.pelvis_offset*100),38,182,15,LIGHT)


func _state(i: int) -> String:
	if app.ik.feet[i].planted:
		return "支撑"
	return "摆动" if app.ik.feet[i].predicting else "腾空"


func _draw() -> void:
	if not app or not app.ik.initialized:
		return
	if app.overlay:
		_debug()
	var zone: int = app.ground.zone_at(app.player)
	var mouse := get_local_mouse_position()
	_box(Rect2(22,22,228,98),DARK,15)
	_box(Rect2(36,36,43,43),MINT,11)
	for i in 2:
		var a := Vector2(46+i*12,47)
		draw_polyline(PackedVector2Array([a,a+Vector2(9,10),a+Vector2(0,20)]),DARK,4.5,true)
	_text("白盒测试场",92,56,22)
	_text("F O O T P A T H    /    I K",93,75,11,LIGHT)
	_text("%.2f m/s" % app.ik.speed,37,105,17,MINT)
	draw_circle(Vector2(144,99),4,MINT if app.riding else AMBER)
	var state := "平台支撑" if app.riding else ("跳跃" if not app.grounded else ("转身" if app.ik.pivot_time>0 else ("待机" if not app.ik.moving else "移动")))
	_text(state,155,105,15)
	var moving: bool = app.ground.frozen
	var labels := {"help":"?","reset":"复位 R","ik":"IK 轨迹 I","slow":"慢放 T","freeze":"恢复平台" if moving else "冻结平台",
		"pace":"速度  %.2f" % app.PACES[app.speed_index],"jump":"跳跃"}
	for key in labels:
		var r: Rect2 = areas[key]
		var on: bool = (key=="ik" and app.overlay) or (key=="freeze" and moving) or (key=="slow" and app.slow)
		_box(r,MINT if on else (TILE if r.has_point(mouse) else DARK))
		_mid(labels[key],r,19 if key=="help" else 16,DARK if on else Color.WHITE)
	_box(Rect2(tab_x,tab_y,894,64),DARK,15)
	for i in 6:
		var r: Rect2 = areas[i]
		var c := Color(app.ground.COLORS[i])
		if zone==i:
			_box(r,Color("f7fbff"),9)
		elif r.has_point(mouse):
			_box(r,TILE,9)
		_box(Rect2(r.position+Vector2(10,10),Vector2(26,26)),c,6)
		_mid(str(i+1),Rect2(r.position+Vector2(10,10),Vector2(26,26)),15)
		_text(app.ground.TITLES[i],r.position.x+46,r.position.y+29,17,DARK if zone==i else Color.WHITE)
	var hint := "左键移动   /   右键停步或拖动旋转   /   滚轮缩放   /   中键跳跃"
	if app.use_pad:
		hint = "左摇杆移动     /     右摇杆旋转     /     RT 冲刺     /     A 跳跃     /     十字键切换"
	var area := Rect2((size.x-548)/2,tab_y-44,548,34)
	_box(area,Color("253c51dc"),17)
	_mid(hint,area,15)
	if help_open:
		_help()


func _help() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("0d203d80"))
	var origin := size*0.5-Vector2(370,236)
	_box(Rect2(origin,Vector2(740,472)),DARK,20)
	var x := origin.x+36
	var y := origin.y+50
	_text("自由测试  /  操作指南",x,y,24,MINT)
	var lines := [
		["操作","鼠标与键盘","手柄"],
		["移动","点地或按住左键 · WASD","左摇杆"],
		["镜头","右键拖动 · 滚轮缩放","右摇杆 · 按下回正"],
		["跳跃 / 停止点地","中键或空格 / 右键单击","A / B"],
		["速度 / 冲刺 / 慢走","V / Shift / Ctrl","方向上下 / RT / LB"],
		["区域 / 回到出生点","数字 1 至 6 / R","方向左右 / X"],
		["轨迹 / 慢放","I / T","Y / RB"],
		["帮助 / 隐藏界面","英文问号键 / H","Start"]]
	for j in lines.size():
		for k in 3:
			_text(lines[j][k],x+[0,185,455][k],y+43+j*33,16,LIGHT if j==0 else Color.WHITE)
	_text("P 冻结移动平台     F1 切换自动演示或返回     橙色为预测包络，蓝色为脚踝轨迹",x,y+318,15,LIGHT)
	_box(areas.close,MINT)
	_mid("返回测试",areas.close,17,DARK)
