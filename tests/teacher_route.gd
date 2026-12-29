extends SceneTree
## The demonstration runs from the real spawn using only game input actions.
## A separate, labeled fixture checks impact against the actual forearm collider.

var player: CharacterBody3D
var orbit: Node3D
var target: Marker3D
var person: Node3D
var output := "res://docs/evidence/002-20261110/legacy-route"
var render := false
var results: Array[Dictionary] = []
var failures := 0
var overlap_frames := 0
var obstructed_frames := 0
var min_arm := INF
var sphere := SphereShape3D.new()

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	render = "--visual" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-dir="): output = arg.trim_prefix("--output-dir=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var room: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	room.get_node("Mission").start_run()
	player = room.get_node("Mosquito")
	orbit = room.get_node("OrbitCamera")
	# The scripted route has no mouse input; ignore desktop capture/focus events.
	orbit.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	person = room.get_node("SleepingPerson")
	target = person.get_node("ForearmTarget")
	sphere.radius = player.body_radius - 0.0015
	await ticks(6)
	var original_camera: Transform3D = orbit.camera.global_transform
	var opening := player.global_position
	var head: Node3D = person.get_node("Head")
	var head_screen: Vector2 = orbit.camera.unproject_position(head.global_position)
	var arm_screen: Vector2 = orbit.camera.unproject_position(target.global_position)
	check("opening framing", in_clear_view(head.global_position) and in_clear_view(target.global_position) and in_clear_view(opening), "head=%s forearm=%s mosquito=%s" % [head_screen, arm_screen, orbit.camera.unproject_position(opening)])
	await shot("route-opening")

	# 001C spawn is higher to show the face; omit the old 9-frame ascent.
	await controls(["forward"], 9)
	await controls(["forward"], 36)
	await controls(["backward"], 37)
	var arm_distance := player.global_position.distance_to(target.global_position)
	check("approach forearm by flight", arm_distance < 0.23 and arm_distance > player.body_radius and player.velocity.length() < 0.5 and not player.resting, "position=%s velocity=%s speed=%.3f distance_to_marker=%.3f" % [player.global_position, player.velocity, player.velocity.length(), arm_distance])
	await shot("forearm-close")

	await controls(["backward"], 22)
	await controls(["forward"], 20)
	check("return toward exposed bed edge", player.position.x < target.global_position.x - 0.3 and player.position.x > 1.97 and absf(player.velocity.x) < 0.35, "position=%s velocity=%s" % [player.position, player.velocity])
	await controls(["descend"], 55)
	Input.action_press("perch")
	for i in 90:
		await ticks(1)
		if player.resting:
			break
	var stamina: float = player.stamina
	var settled := player.global_position
	await ticks(18)
	Input.action_release("perch")
	check("E bed edge and stamina recovery", player.resting and player.surface_name == "床铺" and player.position.x > 1.97 and player.position.x < 2.6 and player.velocity.is_zero_approx() and player.stamina > stamina and player.global_position.is_equal_approx(settled), "position=%s surface=%s stamina=%.2f→%.2f" % [settled, player.surface_name, stamina, player.stamina])
	await shot("bed-edge-perch")
	await controls(["ascend"], 1)
	await controls([], 9)
	check("space leaves bed edge", not player.resting and player.position.y > settled.y + 0.07 and player.velocity.y > 0, "position=%s velocity=%s" % [player.position, player.velocity])
	check("continuous route clearance", overlap_frames == 0 and obstructed_frames == 0 and min_arm >= 0.32, "overlap_frames=%d occluded_frames=%d shortest_camera_arm=%.3f" % [overlap_frames, obstructed_frames, min_arm])

	orbit.observe_mouse(Vector2(100, -60))
	await controls(["reset"], 1)
	await controls([], 5)
	check("R restores opening composition", player.global_position.is_equal_approx(opening) and is_equal_approx(player.heading, player.spawn_heading) and orbit.camera.global_transform.is_equal_approx(original_camera), "player=%s heading=%.3f camera=%s" % [player.position, player.heading, orbit.camera.global_position])
	await shot("route-reset")

	# Intentional impact, isolated from the unassisted flight route above.
	room.get_node("Mission").start_run()
	player.global_position = target.global_position + Vector3(-0.13, 0, 0)
	player.heading = -PI * 0.5
	player.rotation.y = player.heading
	var hit_forearm := false
	Input.action_press("forward")
	for i in 23:
		await ticks(1, false)
		for j in player.get_slide_collision_count():
			var collider: Object = player.get_slide_collision(j).get_collider()
			if collider == person.get_node("Forearm"):
				hit_forearm = true
	Input.action_release("forward")
	check("forearm collider blocks approach", hit_forearm and player.position.x < target.global_position.x and not intersects_world(), "contact=%s end=%s" % [hit_forearm, player.position])

	var report := FileAccess.open(output.path_join("teacher-route-rendered.json" if render else "teacher-route-headless.json"), FileAccess.WRITE)
	report.store_string(JSON.stringify({"engine": Engine.get_version_info().string, "checks": results.size(), "failures": failures, "records": results}, "\t"))
	report.close()
	print("TEACHER_ROUTE checks=%d failures=%d" % [results.size(), failures])
	quit(0 if failures == 0 else 1)

func controls(actions: Array, count: int) -> void:
	for action in ["forward", "backward", "ascend", "descend", "perch", "reset"]:
		Input.action_release(action)
	for action in actions:
		Input.action_press(action)
	await ticks(count)
	for action in actions:
		Input.action_release(action)

func ticks(count: int, track := true) -> void:
	for i in count:
		await physics_frame
		await process_frame
		if track and orbit.arm.get_hit_length() > 0:
			min_arm = minf(min_arm, orbit.arm.get_hit_length())
			overlap_frames += int(intersects_world())
			var ray := PhysicsRayQueryParameters3D.create(orbit.camera.global_position, player.global_position, 1)
			obstructed_frames += int(not player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty())

func intersects_world() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, player.global_position)
	query.collision_mask = 1
	return not player.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func in_clear_view(point: Vector3) -> bool:
	var visible := root.get_visible_rect().size
	var area := Rect2(visible * Vector2(0.34, 0.03), visible * Vector2(0.63, 0.90))
	return not orbit.camera.is_position_behind(point) and area.has_point(orbit.camera.unproject_position(point))

func shot(label: String) -> void:
	if render:
		await RenderingServer.frame_post_draw
		check("screenshot " + label, root.get_texture().get_image().save_png(output.path_join(label + ".png")) == OK, label)

func check(label: String, passed: bool, detail: String) -> void:
	failures += int(not passed)
	results.append({"check": label, "passed": passed, "detail": detail})
	print(("PASS " if passed else "FAIL ") + label + " | " + detail)
