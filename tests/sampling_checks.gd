extends SceneTree
## Explicit contact fixtures isolate skin attachment from route navigation.
var room: Node3D
var player: CharacterBody3D
var mission: Node
var surface: StaticBody3D
var failures := 0
var records: Array = []
var output := "res://docs/evidence/review-20261121/contact"
var visual := false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	visual = "--visual" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-dir="): output = arg.trim_prefix("--output-dir=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	room = load("res://scenes/main.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	player = room.get_node("Mosquito")
	mission = room.get_node("Mission")
	mission.human.enabled = false # Isolate cap and sustained contact from attack timing.
	surface = room.get_node("SleepingPerson/Forearm")
	await ticks(10)
	check("briefing freezes body and timer",mission.remaining == 300 and player.stamina == 100 and player.position == player.spawn_position,"before Enter")
	await press("skip_intro",1)
	room.get_node("OrbitCamera").set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await ticks(2)
	check("Tab starts mission",mission.is_running() and mission.remaining < 300,"remaining=%.3f" % mission.remaining)
	var center: Vector3 = surface.to_global(surface.patch_center)
	var normal: Vector3 = (surface.global_basis*surface.patch_normal).normalized()
	var ray := PhysicsRayQueryParameters3D.create(center+normal*0.3,center-normal*0.1,1)
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	check("target is real posed skin",not hit.is_empty() and hit.collider == surface and hit.position.distance_to(center)<0.002,"point=%s normal=%s" % [hit.get("position"),hit.get("normal")])
	player.reset_flight()
	player.position = center+normal*0.17 # Beyond rest_reach: cannot sample in the air.
	await press("perch",35)
	check("hover beyond reach cannot sample",not player.resting and mission.carried == 0,"carried=%.3f" % mission.carried)
	await attach(center,normal)
	check("E attaches and automatically samples",player.is_sampling_attached() and mission.carried > 0,"position=%s amount=%.3f hint=%s probe=%s" % [player.position,mission.carried,player.rest_hint,str(player.probe_surface())])
	var pose := player.global_transform
	var amount: float = mission.carried
	await press("forward",12)
	await press("bank_right",12)
	await press("descend",12)
	check("sampling locks movement and recovers",player.global_transform.is_equal_approx(pose) and player.velocity.is_zero_approx() and mission.carried > amount and player.stamina > 99,"position=%s amount=%.3f" % [player.position,mission.carried])
	await shot("sampling")
	amount = mission.carried
	await press("ascend",1)
	await ticks(5)
	check("space immediately stops samples and keeps amount",not player.resting and not mission.sampling and is_equal_approx(amount,mission.carried) and player.rest_lock > 0,"amount=%.3f position=%s" % [mission.carried,player.position])
	await shot("takeoff-carrying")
	await attach(center,normal)
	check("reattach continues carried amount",player.is_sampling_attached() and mission.carried > amount,"before=%.3f after=%.3f" % [amount,mission.carried])
	await ticks(1000)
	check("target and cap do not auto-win",mission.is_running() and mission.carried == 150 and mission.delivered == 0,"carried=%.1f delivered=%.1f phase=%s" % [mission.carried,mission.delivered,mission.phase])
	await press("ascend",1)
	player.reset_flight() # Separate plain-bed fixture, not a flown route.
	player.position = Vector3(2.3,1.90,-3.45)
	amount = mission.carried
	player.stamina = 40
	await press("perch",40)
	check("bed restores without generating samples",player.resting and not player.is_sampling_attached() and player.stamina > 40 and mission.carried == amount,"surface=%s stamina=%.3f" % [player.surface_name,player.stamina])
	FileAccess.open(output.path_join("sampling-checks.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":records.size(),"failures":failures,"fixture":"contact/skin tests, explicit positions, not flight route","records":records},"\t"))
	print("SAMPLING_CHECKS checks=%d failures=%d" % [records.size(),failures])
	quit(0 if failures==0 else 1)

func attach(center: Vector3, normal: Vector3) -> void:
	player.reset_flight()
	player.position = center+normal*0.065
	await press("perch",40)

func ticks(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func press(action: String, count: int) -> void:
	Input.action_press(action)
	await ticks(count)
	Input.action_release(action)

func shot(name: String) -> void:
	if visual:
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join(name+".png"))

func check(name: String, pass_check: bool, detail: String) -> void:
	failures += int(not pass_check)
	records.append({"check":name,"passed":pass_check,"detail":detail})
	print(("PASS " if pass_check else "FAIL ")+name+" | "+detail)
