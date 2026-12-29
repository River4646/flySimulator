extends SceneTree
## Boundary fixtures are explicit. The separate input-only route proves normal play.
var room: Node3D
var player: CharacterBody3D
var mission: Node
var skin: StaticBody3D
var records: Array = []
var failures := 0
var visual := false
var output := "res://docs/evidence/002-20261110/boundaries"

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	visual = "--visual" in OS.get_cmdline_user_args()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			output = argument.trim_prefix("--output-dir=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	room = load("res://scenes/main.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	player = room.get_node("Mosquito")
	mission = room.get_node("Mission")
	skin = room.get_node("SleepingPerson/Forearm")
	await ticks(6)
	await press(["forward","ascend","perch"],90)
	check("C01 before Enter all gameplay frozen",mission.remaining == 300 and player.stamina == 100 and player.position == player.spawn_position and mission.carried == 0,"default duration=%.1f" % mission.duration_seconds)
	await physical(KEY_TAB)
	check("C01 physical Tab skips intro",mission.is_running() and mission.remaining < 300,"remaining=%.3f" % mission.remaining)
	room.get_node("OrbitCamera").set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await new_run()
	# Actual duvet and non-target upper-arm fixtures cannot generate samples.
	player.position = Vector3(4.0,2.57,-1.0)
	await press(["perch"],50)
	check("C02 duvet is not sampling skin",not player.is_sampling_attached() and mission.carried == 0,"resting=%s surface=%s" % [player.resting,player.surface_name])
	player.reset_flight()
	player.position = Vector3(3.29,2.34,-4.20)
	await press(["perch"],40)
	check("C02 non-target body is not sampling",not player.resting and mission.carried == 0,"hint=%s" % player.rest_hint)
	# A thin real blocker lies between the player and skin; no trigger-only sampling.
	var center: Vector3 = skin.to_global(skin.patch_center)
	var normal: Vector3 = (skin.global_basis*skin.patch_normal).normalized()
	var blocker := StaticBody3D.new()
	blocker.position = center+normal*0.03
	blocker.basis = Basis.looking_at(normal,Vector3.UP)
	blocker.set_meta("surface_name","遮挡物测试夹具")
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.4,0.4,0.005)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	blocker.add_child(collision)
	root.add_child(blocker)
	await ticks(2)
	player.reset_flight()
	player.position = center+normal*0.08
	await press(["perch"],40)
	check("C02 occluder prevents sampling",not player.is_sampling_attached() and mission.carried == 0,"surface=%s" % player.surface_name)
	blocker.queue_free()
	await ticks(2)
	await new_run()
	await attach()
	check("C02 actual E attached",player.is_sampling_attached() and mission.sampling and mission.carried > 0,"carried=%.3f" % mission.carried)
	var position := player.global_transform
	var start_amount: float = mission.carried
	await press(["forward","bank_left","descend"],20)
	check("C03 attached inputs cannot drag",player.global_transform.is_equal_approx(position) and mission.carried > start_amount,"amount=%.3f" % mission.carried)
	var amount: float = mission.carried
	await press(["ascend"],1)
	await ticks(4)
	check("C03 space wins this sampling tick",not player.resting and not mission.sampling and mission.carried == amount,"before=%.3f after=%.3f" % [amount,mission.carried])
	await attach()
	check("C03 reattach retains sample",mission.carried > amount and player.is_sampling_attached(),"amount=%.3f" % mission.carried)
	# Pause exactly where sampling is happening. All four changing quantities freeze.
	await press(["release_mouse"],1)
	var paused := [mission.remaining,mission.carried,player.stamina,player.global_transform]
	await press(["forward","bank_right","ascend","extract"],90)
	check("C07 pause freezes timer sample stamina and body",mission.phase == mission.Phase.PAUSED and same_state(paused) and not mission.sampling,"remaining=%.3f amount=%.3f stamina=%.3f" % [mission.remaining,mission.carried,player.stamina])
	await physical(KEY_F3)
	await physical(KEY_X)
	check("C07 F3 and X cannot bypass pause",room.get_node("ArtViews").index == -1 and same_state(paused),"still paused, no debug stamina change")
	await press(["begin_mission"],1)
	await ticks(12)
	check("C07 Enter resumes all systems",mission.is_running() and mission.remaining < paused[0] and mission.carried > paused[1],"remaining=%.3f carried=%.3f" % [mission.remaining,mission.carried])
	var stamp: float = mission.remaining
	await physical(KEY_F1)
	await physical(KEY_F2)
	await ticks(15)
	check("C07 F1 F2 only change display",mission.is_running() and mission.remaining < stamp and mission.carried > paused[1],"HUD hidden but progress continues")
	await physical(KEY_F2)
	await physical(KEY_F1)
	await physical(KEY_F3)
	await physical(KEY_X)
	check("C07 active F3 X blocked",room.get_node("ArtViews").index == -1 and mission.is_running() and player.stamina > 99,"no active mission debug shortcut")
	await press(["reset"],1)
	check_reset("C07 R from sampling clears whole attempt")
	# R in flight resets body and camera as well as mission values.
	await press(["skip_intro"],1)
	await press(["forward","ascend"],20)
	mission.carried = 21.0 # Labeled boundary fixture; not the normal success route.
	room.get_node("OrbitCamera").observe_mouse(Vector2(90,30))
	await press(["reset"],1)
	check_reset("C07 R from flight clears whole attempt")
	# The actual input-only route tests target/cap normally; fixture expedites boundary.
	await new_run()
	await attach()
	mission.carried = 149.95
	await ticks(30)
	check("C04 cap and target never finish automatically",mission.carried == 150 and mission.delivered == 0 and mission.is_running(),"cap=%.1f" % mission.carried)
	await new_run()
	mission.carried = 37.5
	await press(["extract"],1)
	check("C06 F outside range cannot deliver",mission.is_running() and mission.delivered == 0 and mission.carried == 37.5,"outside beacon")
	player.position = mission.beacon.position
	await ticks(3)
	check("C06 entering range does not auto-extract",mission.is_running() and mission.delivered == 0,"F still required")
	await physical(KEY_F)
	check("C06 partial actual carried amount delivered",mission.result.get("reason") == "partial" and mission.delivered == 37.5 and mission.finish_count == 1,"result=%s" % str(mission.result))
	await shot("partial-result")
	var finished := [mission.remaining,mission.carried,player.stamina,player.global_transform]
	await press(["extract","forward","perch","ascend"],60)
	mission.finish("success") # Reentrant invocation must also be harmless.
	check("C06 result freezes and delivers once",mission.finish_count == 1 and mission.delivered == 37.5 and same_state(finished),"count=%d" % mission.finish_count)
	await press(["reset"],1)
	check_reset("C07 R from results clears whole attempt")
	await new_run()
	player.position = mission.beacon.position
	await press(["extract"],1)
	check("C06 empty extraction",mission.result.get("reason") == "empty" and mission.delivered == 0,"result=%s" % str(mission.result))
	await shot("empty-result")
	await physical(KEY_ENTER)
	check("C07 Enter restarts after settlement",mission.is_running() and mission.carried == 0 and mission.delivered == 0 and not player.resting and mission.remaining > 299.9,"new attempt started from clean state")
	await new_run()
	mission.carried = 100
	player.position = mission.beacon.position
	mission.remaining = 0.02
	await press(["extract"],1)
	check("C06 positive time at extraction is valid",mission.result.get("reason") == "success" and mission.delivered == 100 and mission.remaining > 0,"remaining=%.6f" % mission.remaining)
	await shot("success-boundary-result")
	await new_run()
	mission.carried = 123.0
	player.position = mission.beacon.position
	mission.remaining = 1.0/60.0
	await press(["extract"],1)
	check("C06 zero boundary timeout wins over F",mission.result.get("reason") == "timeout" and mission.delivered == 0 and mission.carried == 123 and mission.remaining == 0,"result=%s" % str(mission.result))
	await shot("timeout-result")
	# Shortened limit is explicit, followed by verification of formal default.
	mission.duration_seconds = 0.12
	await new_run()
	mission.carried = 42
	await ticks(12)
	check("C06 natural accelerated timeout",mission.result.get("reason") == "timeout" and mission.delivered == 0 and mission.remaining == 0,"test duration=0.12s, carried=42")
	mission.duration_seconds = 300
	await press(["reset"],1)
	check_reset("C01 formal default restored to 300 seconds")
	await physical(KEY_F3)
	var before_showcase := [mission.remaining,mission.carried,player.stamina,player.global_transform]
	await ticks(20)
	check("C07 showcase only before mission",room.get_node("ArtViews").index == 0 and not mission.is_running() and same_state(before_showcase),"briefing showcase cannot carry scores")
	await press(["skip_intro"],1)
	check("C07 Tab exits showcase to normal play",room.get_node("ArtViews").index == -1 and mission.is_running() and room.get_node("OrbitCamera").camera.current,"normal play resumed")
	var file := FileAccess.open(output.path_join("mission-checks-rendered.json" if visual else "mission-checks-headless.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"checks":records.size(),"failures":failures,"fixtures":"positions/carried/shortened timer are boundary preconditions; see separate input-only route","records":records},"\t"))
	print("MISSION_CHECKS checks=%d failures=%d" % [records.size(),failures])
	quit(0 if failures==0 else 1)

func new_run() -> void:
	release_all()
	mission.restart_run()
	await press(["skip_intro"],1)
	room.get_node("OrbitCamera").set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await ticks(1)

func attach() -> void:
	player.reset_flight()
	player.position = skin.to_global(skin.patch_center)+(skin.global_basis*skin.patch_normal).normalized()*0.065
	await press(["perch"],40)

func same_state(state: Array) -> bool:
	return is_equal_approx(mission.remaining,state[0]) and is_equal_approx(mission.carried,state[1]) and is_equal_approx(player.stamina,state[2]) and player.global_transform.is_equal_approx(state[3])

func check_reset(name: String) -> void:
	check(name,mission.phase == mission.Phase.BRIEFING and mission.remaining == 300 and mission.carried == 0 and mission.delivered == 0 and mission.result.is_empty() and not player.resting and player.position == player.spawn_position and player.velocity.is_zero_approx() and player.stamina == 100 and is_equal_approx(room.get_node("OrbitCamera").yaw,room.get_node("OrbitCamera").opening_yaw),"all mission, attachment, body and camera values reset")

func release_all() -> void:
	for action in InputMap.get_actions(): Input.action_release(action)

func press(actions: Array, count: int) -> void:
	release_all()
	for action in actions: Input.action_press(action)
	await ticks(count)
	release_all()

func physical(code: int) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await ticks(2)
	event = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = false
	Input.parse_input_event(event)
	await ticks(1)

func ticks(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func shot(name: String) -> void:
	if visual:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join(name+".png"))

func check(name: String, passed: bool, detail: String) -> void:
	failures += int(not passed)
	records.append({"check":name,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+name+" | "+detail)

