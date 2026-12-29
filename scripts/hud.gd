extends CanvasLayer
## Mission UI; hiding it never changes mission progress.
@onready var target: CharacterBody3D = $"../Mosquito"
@onready var orbit: Node3D = $"../OrbitCamera"
@onready var mission: Node = $"../Mission"
@onready var human: Node3D = $"../HumanAlert"
var stamina_bar: ProgressBar
var state_label: Label
var values: Label
var hint: Label
var help: Label
var help_enabled := false
var debug_panel: PanelContainer
var all_hidden := false
var clock: Label
var sample_label: Label
var sample_bar: ProgressBar
var sample_state: Label
var arm_guide: Label
var exit_guide: Label
var modal: PanelContainer
var modal_title: Label
var modal_body: Label
var modal_action: Button
var modal_restart: Button
var health_label: Label
var warning: Label

var alert_bar: ProgressBar
var flash: ColorRect
func _ready() -> void:
	flash = ColorRect.new()
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	alert_bar = bar_at(Vector2(505,575),Vector2(270,8),Color("ff895c"))
	alert_bar.max_value = 100
	state_label = label_at("",Vector2(28,55),15)
	stamina_bar = bar_at(Vector2(28,82),Vector2(180,7),Color("a6b9ad"))
	stamina_bar.max_value = target.stamina_max
	health_label = label_at("", Vector2(28, 22), 17)
	warning = label_at("", Vector2(340, 146), 24)
	warning.size.x = 600
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock = label_at("02:30",Vector2(1000,20),32)
	sample_label = label_at("",Vector2(930,65),18)
	sample_bar = bar_at(Vector2(930,96),Vector2(300,8),Color("8ebead"))
	sample_bar.max_value = mission.carry_limit
	sample_state = label_at("",Vector2(930,116),16)
	hint = label_at("",Vector2(28,661),18)
	hint.modulate = Color("e6c697")
	help = label_at("W/S 加速与制动    A/D 倾斜转向    空格/Ctrl 升降    E 稳定降落\n左键吸血    空格离开采样面    信标范围内 F 撤离    Esc 暂停    R 重开    H 帮助    F1 诊断    F2 隐藏界面",Vector2(28,733),15)
	arm_guide = label_at("",Vector2.ZERO,14)
	arm_guide.modulate = Color("ffebc9c8")
	exit_guide = label_at("",Vector2.ZERO,16)
	exit_guide.modulate = Color("e8c68f")
	debug_panel = PanelContainer.new()
	debug_panel.position = Vector2(24,145)
	debug_panel.visible = false
	debug_panel.add_theme_stylebox_override("panel",panel_style())
	add_child(debug_panel)
	values = Label.new()
	values.add_theme_font_size_override("font_size",15)
	debug_panel.add_child(values)
	modal = PanelContainer.new()
	modal.position = Vector2(325,185)
	modal.custom_minimum_size = Vector2(630,0)
	modal.add_theme_stylebox_override("panel",panel_style())
	add_child(modal)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",20)
	modal.add_child(column)
	modal_title = Label.new()
	modal_title.add_theme_font_size_override("font_size",27)
	column.add_child(modal_title)
	modal_body = Label.new()
	modal_body.add_theme_font_size_override("font_size",19)
	modal_body.custom_minimum_size.x = 590
	column.add_child(modal_body)
	modal_action = Button.new()
	modal_action.custom_minimum_size.y = 48
	modal_action.add_theme_font_size_override("font_size",19)
	modal_action.pressed.connect(_modal_action)
	column.add_child(modal_action)
	modal_restart = Button.new()
	modal_restart.text = "返回开场（R）"
	modal_restart.custom_minimum_size.y = 40
	modal_restart.pressed.connect(func():
		if mission.phase == mission.Phase.BRIEFING: mission.start_run()
		else: mission.restart_run())
	modal_action.focus_mode = Control.FOCUS_NONE
	modal_restart.focus_mode = Control.FOCUS_NONE
	column.add_child(modal_restart)

func panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06,0.085,0.11,0.96)
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]: style.set_content_margin(side,20)
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	return style

func label_at(text: String, at: Vector2, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",Color("e8dfd3"))
	label.add_theme_color_override("font_shadow_color",Color(0.03,0.05,0.06,0.95))
	label.add_theme_constant_override("shadow_offset_y",2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label

func bar_at(at: Vector2, dimensions: Vector2, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.position = at
	bar.size = dimensions
	bar.show_percentage = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("303a45")
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	bar.add_theme_stylebox_override("background",bg)
	bar.add_theme_stylebox_override("fill",fill)
	add_child(bar)
	return bar

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F1: debug_panel.visible = not debug_panel.visible
		if event.keycode == KEY_F2:
			all_hidden = not all_hidden
			visible = not all_hidden

func _modal_action() -> void:
	if mission.phase == mission.Phase.BRIEFING: mission.advance_intro()
	elif mission.phase == mission.Phase.PAUSED: mission.toggle_pause()
	elif mission.phase == mission.Phase.RESULT:
		mission.restart_run()
		mission.start_run()

func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("toggle_help"): help_enabled = not help_enabled
	stamina_bar.value = target.stamina
	health_label.text = "生命  %d / 2" % mission.health
	health_label.modulate = Color("ff977d") if mission.health <= 1 else Color.WHITE
	warning.text = ""
	if mission.is_running():
		match human.state:
			human.State.STIRRING, human.State.CHECKING:
				warning.text = "人类惊醒 · 正在查看"
				warning.modulate = Color("ffe1a2")
			human.State.WINDUP, human.State.SWING:
				warning.text = "躲开橙圈！空格起飞，向外飞离"
				warning.modulate = Color("ffad70")
	state_label.text = "体力" + "  %d" % target.stamina
	if mission.phase == mission.Phase.PAUSED: state_label.text = "已暂停 · 体力 %d" % target.stamina
	elif mission.phase == mission.Phase.RESULT: state_label.text = "任务结束 · 体力 %d" % target.stamina
	var seconds := ceili(mission.remaining)
	clock.text = "%02d:%02d" % [seconds/60,seconds%60]
	clock.modulate = Color("ff956c") if mission.hunt.extraction or mission.remaining < 30 else Color.WHITE
	sample_label.text = "携带 %.1f / %.0f    目标 %.0f" % [mission.carried,mission.carry_limit,mission.target_amount]
	sample_bar.value = mission.carried
	var attached = target.is_sampling_attached()
	flash.color = Color(1,.08,.03,mission.hunt.stun*.47 if mission.is_running() else 0.0)
	alert_bar.visible = mission.is_running() and attached
	alert_bar.value = mission.hunt.alert
	sample_state.text = "紧急撤离" if mission.carried>=mission.target_amount else "样本损失 · 重新采集"
	hint.text = ""
	if mission.is_running():
		if attached: hint.text = "警觉 %d%%    按住左键吸血 · 空格离开" % mission.hunt.alert
		elif target.resting: hint.text = "恢复体力 · 空格起飞"
		elif mission.in_extraction_range(): hint.text = "F 交付样本"
		elif mission.carried<mission.target_amount and target.global_position.distance_to(human.forearm_target.global_position)<2: hint.text = "按住 E 贴近前臂"
		if mission.hunt.message!="": hint.text = mission.hunt.message
	stamina_bar.modulate = Color("ff6054") if target.stamina < 15 else (Color("ffdc68") if target.stamina < 30 else Color.WHITE)
	var views := get_parent().get_node("ArtViews")
	if views.index >= 0: hint.text = views.view_name
	modal.visible = not mission.is_running() and views.index < 0
	var story: bool = mission.phase == mission.Phase.BRIEFING and mission.intro_step < mission.INTRO_LINES.size()
	story = story and views.index < 0
	for widget in [state_label,stamina_bar,health_label,clock,sample_label,sample_bar,sample_state]: widget.visible = mission.is_running()
	sample_state.visible = mission.is_running() and mission.hunt.extraction
	help.visible = help_enabled and not story
	modal.position = Vector2(30,490) if story else Vector2(325,185)
	modal.custom_minimum_size.x = 565 if story else 630
	modal_body.custom_minimum_size.x = 525 if story else 590
	modal.size = Vector2.ZERO
	if mission.phase == mission.Phase.BRIEFING:
		if story:
			modal_title.text = "中心通信 · %d / 3" % (mission.intro_step+1)
			modal_body.text = mission.INTRO_LINES[mission.intro_step]
			if mission.intro_step==2:
				modal_body.text = "本局接应点在%s，达标后最多剩 45 秒。\n躲开飞鸟，中网连按 8 次空格，按 F 交付。" % mission.extraction_label()
			modal_action.text = "继续（Enter）"
			modal_restart.text = "跳过剧情，开始任务（Tab）"
			modal_restart.visible = true
		else:
			modal_title.text = "夜班七号 · 夜间采样任务"
			modal_body.text = "本局入口：%s　　接应：%s\n按住 E 减速微调，贴住前臂后按住左键吸血。\n橙圈出现时松开 E，按住空格起飞，Shift 加速。\n飞进本局信标范围，按 F 主动交付样本。\n\n两分半内带回 %.0f 单位即达标。\n达标后最多剩 45 秒。中网连按 8 次空格。" % [mission.spawn_marker.get_meta("label"),mission.extraction_label(),mission.target_amount]
			modal_action.text = "开始任务（Enter）"
			modal_restart.visible = false
	elif mission.phase == mission.Phase.PAUSED:
		modal_title.text = "任务暂停"
		modal_body.text = "飞行、采样、倒计时和人类动作已暂停。\n\n携带 %.1f 单位，尚未交付。" % mission.carried
		modal_action.text = "继续任务（Enter / Esc）"
		modal_restart.visible = true
		modal_restart.text = "返回开场（R）"
	elif mission.phase == mission.Phase.RESULT:
		modal_title.text = mission.result_title()
		modal_body.text = "%s\n\n已交付：%.1f 单位\n携带：%.1f / %.0f 单位\n任务目标：%.0f 单位\n生命：%d / %d    用时：%.1f 秒" % [mission.result_line(),mission.delivered,mission.carried,mission.carry_limit,mission.target_amount,mission.health,mission.max_health,mission.duration_seconds-mission.remaining-mission.duration_offset]
		modal_action.text = "再来一局（Enter）"
		modal_restart.visible = true
		modal_restart.text = "返回开场（R）"
	arm_guide.visible = (mission.is_running() and not target.is_sampling_attached() and mission.carried<mission.target_amount) or (story and mission.intro_step == 1)
	exit_guide.visible = (mission.is_running() and mission.hunt.extraction) or (story and mission.intro_step == 2)
	if arm_guide.visible:
		var point: Vector3 = human.forearm_target.global_position
		place_guide(arm_guide,point,"前臂")
		if target.global_position.distance_to(point)<2.0:
			var cam = get_viewport().get_camera_3d()
			if not cam.is_position_behind(point) and cam.is_position_in_frustum(point):
				arm_guide.text = "◇"
				arm_guide.position = cam.unproject_position(point)-Vector2(7,12)
	if exit_guide.visible: place_guide(exit_guide,mission.beacon.global_position,"◆ "+mission.extraction_label()+" · 接应信标")
	values.text = "飞行诊断\n速度 %.2f m/s 高度 %.2f m\n机头 %.1f° 左右倾 %.1f° 前后倾 %.1f°\n观察 %.1f° 体力 %.1f\n已交付 %.1f 阶段 %s\nShift 强力 · Q 对齐 · Esc 暂停" % [target.velocity.length(),target.position.y,rad_to_deg(target.heading),rad_to_deg(target.bank),rad_to_deg(target.body_pitch),rad_to_deg(orbit.yaw),target.stamina,mission.delivered,str(mission.phase)]

func place_guide(label: Label, point: Vector3, title: String) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var screen := camera.unproject_position(point)
	var behind := camera.is_position_behind(point)
	if behind:
		var local := camera.to_local(point)
		screen = Vector2(640+signf(local.x)*540,650 if local.y<0 else 180)
	var clipped := behind or screen.x < 30 or screen.x > 1015 or screen.y < 165 or screen.y > 630
	label.position = Vector2(clampf(screen.x,30,1015),clampf(screen.y-35,165,630))
	label.text = ("← " if clipped and screen.x<640 else ("→ " if clipped else "")) + title + "  %.1fm" % target.global_position.distance_to(point)
