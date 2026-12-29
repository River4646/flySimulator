extends Node
## One local mission. Carried samples become delivered only on confirmed extraction.
enum Phase { BRIEFING, RUNNING, PAUSED, RESULT }
@export var duration_seconds: float = 150.0
@export var target_amount: float = 100.0
@export var sample_rate: float = 12.0
@export var carry_limit: float = 150.0
@export var max_health: int = 2
const INTRO_LINES := [
	"中心呼叫夜班七号。白天那份检测有疑点，\n我们需要再取一份样本。",
	"床上的志愿者已经睡了。\n按住 E 落在前臂，再按住左键吸血。",
	"达标后最多剩 45 秒。看到抬手就飞。\n样本送回来，任务才算完成。"
]
var layout_random := RandomNumberGenerator.new()
var spawn_marker: Marker3D
var exit_marker: Marker3D
var intro_step := 0
var phase := Phase.BRIEFING
var duration_offset = 0.0
var remaining := 150.0
var carried := 0.0
var delivered := 0.0
var result: Dictionary = {}
var finish_count := 0
var sampling := false
var health: int
@onready var player: CharacterBody3D = $"../Mosquito"
@onready var orbit: Node3D = $"../OrbitCamera"
@onready var views: Node3D = $"../ArtViews"
@onready var beacon: Area3D = $"../ExtractionBeacon"
@onready var human: Node3D = $"../HumanAlert"
@onready var spawn_points: Array[Node] = $"../MissionLocations/Spawns".get_children()
@onready var exit_points: Array[Node] = $"../MissionLocations/Exits".get_children()

var hunt = preload("res://scripts/hunt.gd").new()

func _ready() -> void:
	process_physics_priority = 10 # Run after actual body contact/takeoff for this tick.
	if not InputMap.has_action("feed"):
		InputMap.add_action("feed")
		var click = InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("feed",click)
	player.mission_managed = true
	human.hit.connect(_on_human_hit)
	layout_random.randomize()
	add_child(hunt)
	hunt.setup(self)
	restart_run()

func set_round_locations(spawn_index := -1, exit_index := -1) -> void:
	spawn_marker = spawn_points[spawn_index] if spawn_index >= 0 else pick_marker(spawn_points,spawn_marker)
	exit_marker = exit_points[exit_index] if exit_index >= 0 else pick_marker(exit_points,exit_marker)
	player.spawn_position = spawn_marker.global_position
	player.spawn_heading = spawn_marker.global_rotation.y
	orbit.opening_yaw = player.spawn_heading+0.18
	beacon.global_transform = exit_marker.global_transform

func pick_marker(points: Array[Node], previous: Marker3D) -> Marker3D:
	var options := points.duplicate()
	if options.size() > 1: options.erase(previous)
	return options[layout_random.randi_range(0,options.size()-1)] as Marker3D

func extraction_label() -> String:
	return str(exit_marker.get_meta("label","接应点"))

func advance_intro() -> void:
	if phase != Phase.BRIEFING: return
	if views.index >= 0:
		views.select_view(-1)
		return
	if intro_step < INTRO_LINES.size():
		intro_step += 1
		show_intro_view()
	else: start_run()

func show_intro_view() -> void:
	if phase != Phase.BRIEFING or views.index >= 0: return
	if intro_step >= INTRO_LINES.size():
		orbit.camera.current = true
		return
	var view: Array = views.views[intro_step]
	views.camera.position = view[1]
	var focus: Vector3 = view[2]
	if intro_step == 2:
		var reference := exit_marker.global_basis
		views.camera.global_position = beacon.global_position+reference.z*2.65+reference.x*0.34+Vector3.UP*0.58
		focus = beacon.global_position+Vector3.UP*0.22
	views.camera.look_at(focus)
	views.camera.fov = 70 if intro_step == 0 else 60
	views.camera.current = true

func is_running() -> bool:
	return phase == Phase.RUNNING

func can_showcase() -> bool:
	return phase == Phase.BRIEFING or phase == Phase.RESULT

func sync_controls() -> void:
	var playing: bool = is_running() and views.index < 0
	player.set_physics_process(playing)
	orbit.set_process_unhandled_input(playing)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if playing else Input.MOUSE_MODE_VISIBLE
	if playing: orbit._capture_started_msec = Time.get_ticks_msec()

func start_run() -> void:
	if phase != Phase.BRIEFING: return
	if views.index >= 0: views.select_view(-1)
	intro_step = INTRO_LINES.size()
	orbit.camera.current = true
	phase = Phase.RUNNING
	sync_controls()

func restart_run() -> void:
	# R returns to the opening. Enter on the result screen can restart directly.
	phase = Phase.BRIEFING
	intro_step = 0
	if views.index >= 0: views.select_view(-1)
	carried = 0.0
	delivered = 0.0
	duration_offset = 0.0
	remaining = duration_seconds
	result = {}
	finish_count = 0
	sampling = false
	health = max_health
	hunt.reset()
	human.reset_alert()
	set_round_locations()
	player.reset_flight()
	orbit.yaw = orbit.opening_yaw
	orbit.pitch = orbit.opening_pitch
	orbit._update_pose()
	sync_controls()
	show_intro_view()

func toggle_pause() -> void:
	if phase == Phase.RUNNING:
		phase = Phase.PAUSED
		sampling = false
	elif phase == Phase.PAUSED:
		phase = Phase.RUNNING
	else: return
	sync_controls()

func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("reset"):
		restart_run()
		return
	if phase == Phase.BRIEFING:
		if Input.is_action_just_pressed("skip_intro"): start_run()
		elif Input.is_action_just_pressed("begin_mission"): advance_intro()
		return
	if phase == Phase.RESULT:
		if Input.is_action_just_pressed("begin_mission"):
			restart_run()
			start_run()
		return
	if Input.is_action_just_pressed("release_mouse"):
		toggle_pause()
		return
	if phase == Phase.PAUSED:
		if Input.is_action_just_pressed("begin_mission"): toggle_pause()
		return
	remaining = maxf(0.0,remaining-delta)
	# Timeout wins this frame, even if F and a final sample arrive simultaneously.
	if remaining <= 0.0:
		finish("timeout")
		return
	hunt.tick(delta)
	if not is_running() or hunt.trapped: return
	human.advance(delta)
	if not is_running():
		return
	var attached = player.is_sampling_attached()
	sampling = attached and Input.is_action_pressed("feed") and hunt.stun<=0
	if sampling:
		carried = minf(carry_limit,carried+sample_rate*delta)
		hunt.delay = 1.3
		hunt.alert = minf(100,hunt.alert+delta*22)
		if hunt.alert>=100 and human.state<3 and hunt.dive=="idle":
			human.set_state(human.State.CHECKING,.3)
	else:
		hunt.delay -= delta
		if hunt.delay<=0: hunt.alert = maxf(0,hunt.alert-delta*(6 if attached else 20))
	if carried>=target_amount-.0001 and not hunt.extraction:
		hunt.extraction = true
		duration_offset = maxf(0,remaining-45)
		remaining = minf(45,remaining)
		if hunt.dive=="idle": hunt.timer = minf(hunt.timer,1.5)
		hunt.sound([330,660,880])
	if Input.is_action_just_pressed("extract") and in_extraction_range():
		finish("success" if carried >= target_amount-0.0001 else ("partial" if carried > 0.0001 else "empty"))

func in_extraction_range() -> bool:
	var sphere: SphereShape3D = beacon.get_node("Range").shape
	return player.global_position.distance_to(beacon.global_position) <= sphere.radius

func _on_human_hit() -> void:
	if not is_running():
		return
	hunt.damage(Vector3(-1,.75,.48),"被手掌击中")

func finish(reason: String) -> void:
	if not is_running(): return
	if remaining <= 0.0: reason = "timeout"
	delivered = 0.0 if reason in ["timeout", "dead"] else carried
	finish_count += 1
	result = {"reason":reason,"carried":carried,"delivered":delivered,"elapsed":duration_seconds-remaining-duration_offset,"remaining":remaining,"health":health,"spawn":str(spawn_marker.name),"exit":str(exit_marker.name)}
	hunt.score(reason=="success")
	phase = Phase.RESULT
	sampling = false
	human.mark.hide()
	sync_controls()
	print("MISSION_RESULT ",JSON.stringify(result))

func result_title() -> String:
	if health == 0 and hunt.cause != "": return hunt.cause
	return {"success":"达标撤离 · 样本已签收","partial":"部分样本撤离","empty":"空手撤离","timeout":"超时 · 样本未交付","dead":"被拍中 · 样本未回收"}.get(result.get("reason",""),"")

func result_line() -> String:
	return hunt.summary+"\n"+{"success":"复检开始。夜班七号，准许下班。","partial":"够做初筛，复检还得再来一趟。","empty":"外勤已归队，样本管是空的。","timeout":"接应窗口已关闭。本局携带的样本未能送达。","dead":"中心失去联系。携带的样本未能送达。"}.get(result.get("reason",""),"")
