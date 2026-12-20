extends "res://predictive/overlay.gd"
const LANE = preload("res://running/track.gd")
const SPEEDS := ["2.4 m/s","3.6 m/s","4.8 m/s"]


func setup(lab: Node,v: Node) -> void:
	app = lab
	view = v
	mouse_filter = MOUSE_FILTER_IGNORE
	font.font_names = PackedStringArray(["Noto Sans CJK SC","Microsoft YaHei","WenQuanYi Micro Hei"])
	bold.font_names = font.font_names
	bold.font_weight = 700
	for i in 6:
		_btn("s"+str(i),"",func(): app.jump_to(i))
	for i in 3:
		_btn("v"+str(i),SPEEDS[i],func(): app.select_speed(i))
	_btn("auto","自动换速",func():
		app.auto_speed = true
		app.jump_to(app.section))
	_btn("walker","步行测试   A",func(): app.walk_lab())
	_btn("debug","轨迹   D",func(): app.overlay = not app.overlay)
	_btn("platform","",func(): app.option("platform"))
	_btn("mirror","反向转弯   Q",func(): app.option("mirror"))
	_btn("grade","上下坡   F",func(): app.option("grade"))
	_btn("pitch","坡度   G",func(): app.option("pitch"))
	_btn("play","",func(): app.play = not app.play)
	_btn("marker","",func(): app.set_reversal_marker())
	_btn("flip","瞬间反向   X",func(): app.turn_back())
	_btn("auto_flip","自动折返   V",func(): app.auto_reverse = not app.auto_reverse)
	_btn("slow","慢放   S",func(): app.slow = not app.slow)
	_btn("reset","重播   R",func():
		view.reset_camera()
		app.jump_to(app.section))
	sync()


func layout(dims: Vector2) -> void:
	if dims==size and menu_y>0:
		return
	size = dims
	menu_x = 0.5*(size.x-1196)
	menu_y = size.y-134
	line_y = menu_y+62
	for i in 6:
		_place("s"+str(i),menu_x+16+i*195,menu_y+13,188,39)
	for i in 3:
		_place("v"+str(i),size.x-658+i*108,36,103,41)
	_place("auto",size.x-330,36,109,41)
	_place("debug",size.x-208,36,85,41)
	_place("walker",size.x-808,36,129,41)
	_place("platform",42,308,174,40)
	_place("mirror",42,356,174,39)
	_place("grade",42,403,174,39)
	_place("pitch",42,450,174,39)
	_place("marker",42,497,174,39)
	var x := menu_x+16.0
	for pair in [["play",109],["flip",129],["auto_flip",133],["slow",95],["reset",94]]:
		_place(pair[0],x,line_y+11,pair[1],35)
		x += pair[1]+9


func sync() -> void:
	if not app:
		return
	for key in buttons:
		_tint(key,false)
	for i in 6:
		var direction := "左" if (i%2==0)!=app.flip else "右"
		var incline: int = absi(LANE.PITCH[(i+app.shift)%3])*(1 if (i%2==0)!=app.up_down else -1)
		buttons["s"+str(i)].text = "%s转 %d°    %+.0f°坡" % [direction,LANE.ANGLES[i],incline]
		_tint("s"+str(i),i==app.section)
	_tint("v"+str(app.preset),true)
	_tint("auto",app.auto_speed)
	_tint("debug",app.overlay)
	_tint("auto_flip",app.auto_reverse)
	_tint("slow",app.slow)
	_tint("marker",app.return_at<5 and app.auto_reverse)
	buttons.marker.text = "栏边折返   Z" if app.return_at<5 else "终点折返   Z"
	_tint("platform",app.course.moving)
	buttons.play.text = "暂停  Space" if app.play else "继续  Space"
	buttons.platform.text = "移动平台   P" if app.course.moving else "固定平台   P"
	old_section = app.section
	queue_redraw()


func _process(_dt: float) -> void:
	if app and app.section!=old_section:
		sync()


func _draw() -> void:
	if not app:
		return
	var run = app.ik
	var c = app.course
	if app.overlay and run.feet.size()==2 and run.initialized and not app.pending:
		for i in 2:
			var f = run.feet[i]
			if f.planted or (f.predicting and f.remaining<=run.feet[1-i].remaining) or not run.feet[1-i].predicting:
				_foot_display(i)
			elif f.predicting:
				_dot(_project(f.target),BLUE,4)
	var icon := Vector2(42,34)
	draw_style_box(_skin(AQUA,14),Rect2(icon,Vector2(53,53)))
	for x in [12,26]:
		draw_polyline(PackedVector2Array([icon+Vector2(x,13),icon+Vector2(x+12,26),icon+Vector2(x,39)]),DARK,5,true)
	_text(Vector2(111,60),"奔跑足部 IK",28,WHITE,true)
	_text(Vector2(113,85),"FOOTPATH   /   RUNNING",13,MUTED,true)
	var pos := Vector2(42,112)
	draw_style_box(_skin(BAR,15,EDGE),Rect2(pos,Vector2(227,177)))
	var a: float = absf(c.angle)
	var u: float = clampf((app.distance-c.ENTRY)/(c.EXIT-c.ENTRY),0,1)
	_text(pos+Vector2(16,33),"转角   %.0f° / %.0f°" % [a*u,a],18,WHITE,true)
	draw_rect(Rect2(pos+Vector2(16,47),Vector2(195,4)),EDGE)
	draw_rect(Rect2(pos+Vector2(16,47),Vector2(195*u,4)),AQUA)
	_text(pos+Vector2(16,82),"坡度    %+.0f°" % c.grade,16,MUTED)
	_text(pos+Vector2(16,117),"横杆    %.1f cm" % (c.height*100),16,GOLD,true)
	_text(pos+Vector2(16,151),"平台    %.2f m/s" % c.deck_speed.length(),16,WHITE)
	var info := Vector2(size.x-285,112)
	draw_style_box(_skin(BAR,15,EDGE),Rect2(info,Vector2(243,189)))
	var state := "转身" if run.hop_remaining>0 else ("腾空" if run.air else "支撑")
	_text(info+Vector2(17,35),"%.1f m/s" % run.speed,24,WHITE,true)
	_text(info+Vector2(164,35),state,19,GOLD if run.air else AQUA,true)
	_text(info+Vector2(17,68),"步频   %.0f 步/分" % (60.0/run.step_time),15,MUTED)
	draw_line(info+Vector2(17,86),info+Vector2(226,86),EDGE)
	for i in 2:
		var f = run.feet[i]
		var y := 118+37*i
		var color := AQUA if f.planted else BLUE
		_text(info+Vector2(17,y),"右脚" if i==0 else "左脚",16,WHITE,true)
		_text(info+Vector2(75,y),"锁定" if f.planted else "摆动",16,color,true)
		draw_rect(Rect2(info+Vector2(140,y-9),Vector2(87,6)),EDGE)
		draw_rect(Rect2(info+Vector2(140,y-9),Vector2(87*clampf(f.lift/0.54,0,1),6)),color)
	if app.elapsed-app.reversed_at<0.64:
		var at := Vector2(size.x*0.5-100,106)
		draw_style_box(_skin(GOLD,10),Rect2(at,Vector2(200,40)))
		_text(at+Vector2(23,27),"反向指令   ·   180°",18,DARK,true)
	draw_style_box(_skin(BAR,18,EDGE),Rect2(menu_x,menu_y,1196,119))
	draw_line(Vector2(menu_x+16,line_y),Vector2(menu_x+1180,line_y),EDGE,2)
	var width := 1164.0*clampf(app.distance/8.45,0,1)
	draw_line(Vector2(menu_x+16,line_y),Vector2(menu_x+16+width,line_y),AQUA,3)
	_dot(Vector2(menu_x+16+width,line_y),GOLD,3.5)
	_text(Vector2(menu_x+641,line_y+34),"拖动旋转    滚轮缩放    句号键逐帧    H 隐藏面板",14,MUTED)
	_text(Vector2(menu_x+1015,line_y+34),("去程   " if run.commanded>0 else "返程   ")+"%.2f m" % app.distance,16,WHITE,true)
