extends SceneTree
## Uses the actual scene, Input actions, fixed physics ticks and room collisions.
## Teleports only set test preconditions; rest/takeoff use the real input path.

var lab: Node3D
var p: CharacterBody3D
var orbit: Node3D
var failures: int = 0
var checks: int = 0
var records: Array[Dictionary] = []
var capture: bool = false
var output_directory := "res://docs/evidence"

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	capture = "--visual" in OS.get_cmdline_user_args()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			output_directory = argument.trim_prefix("--output-dir=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_directory))
	lab = load("res://scenes/main.tscn").instantiate()
	root.add_child(lab)
	current_scene = lab
	lab.get_node("Mission").start_run()
	p = lab.get_node("Mosquito")
	orbit = lab.get_node("OrbitCamera")
	await frames(3)
	check("V01 scene", p.is_inside_tree() and orbit.camera.current and lab.has_node("HUD"), "Main scene + body + camera + HUD active")
	# Measure actual physical faces, including the newly available flight space.
	# Empty lane beside the bed, clear of the bookshelf and foot chest.
	var bounds_origin := Vector3(0, 6.6, -4.85)
	var faces: Array[Vector3] = []
	for direction in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var query := PhysicsRayQueryParameters3D.create(bounds_origin, bounds_origin + direction * 30, 1)
		var hit := p.get_world_3d().direct_space_state.intersect_ray(query)
		faces.append(hit.position if not hit.is_empty() else bounds_origin)
	var room_size := Vector3(faces[0].x - faces[1].x, faces[2].y - faces[3].y, faces[4].z - faces[5].z)
	check("V01 expanded room bounds", room_size.is_equal_approx(Vector3(20, 9, 16)), "physics ray extents x/y/z=%s" % str(room_size))
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	await frames(8)
	var spawn_forward := Vector3.FORWARD.rotated(Vector3.UP, p.spawn_heading)
	check("V01 keyboard map", Input.is_action_pressed("forward") and p.velocity.dot(spawn_forward) > 0.2, "physical W event -> acceleration along opening heading")
	key = InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = false
	Input.parse_input_event(key)
	await fresh()
	Input.action_press("forward")
	await frames(36)
	Input.action_release("forward")
	var accelerated := p.velocity.length()
	var before_coast := p.position
	await frames(18)
	var coast_speed := p.velocity.length()
	check("V02 inertia", accelerated > 1 and p.position.distance_to(before_coast) > 0.25 and coast_speed > 0.8, "W speed %.3f; coast distance %.3f speed %.3f" % [accelerated, p.position.distance_to(before_coast), coast_speed])
	Input.action_press("backward")
	await frames(18)
	Input.action_release("backward")
	check("V02 reverse brake", p.velocity.length() < coast_speed * 0.55 and p.velocity.length() > 0.05, "S brake speed %.3f" % p.velocity.length())
	await fresh()
	Input.action_press("bank_right")
	await frames(20)
	check("V03 bank without strafe", p.bank < -0.1 and p.heading < -0.1 and p.velocity.length() < 0.001, "bank %.3f yaw %.3f stationary %.3f" % [p.bank, p.heading, p.velocity.length()])
	Input.action_press("forward")
	await frames(20)
	check("V03 turn path", p.velocity.x > 0.2, "right-turn velocity x=%.3f" % p.velocity.x)
	Input.action_release("bank_right")
	var bank_before: float = absf(p.bank)
	await frames(8)
	check("V03 gradual stabilization", absf(p.bank) < bank_before and absf(p.bank) > 0.01 and p.velocity.length() > 0.4, "bank before %.3f after %.3f" % [bank_before, absf(p.bank)])
	await fresh()
	var heading_before: float = p.heading
	var velocity_before: Vector3 = p.velocity
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(450, -100)
	if capture:
		orbit._unhandled_input(motion)
	else:
		# DisplayServer headless cannot capture a mouse; test the same look method.
		orbit.observe_mouse(motion.relative)
	await frames(3)
	check("V04 mouse isolated", p.heading == heading_before and p.velocity == velocity_before and absf(orbit.yaw) > 1, "view yaw %.3f body yaw %.3f; input route=%s" % [orbit.yaw, p.heading, "mouse handler" if capture else "look method (headless)"])
	Input.action_press("forward")
	await frames(15)
	check("V04 thrust from body", absf(p.velocity.x) < 0.001 and p.velocity.z < -0.5, "camera turned; velocity %s" % str(p.velocity))
	await check_pitch_and_wings()
	await fresh()
	Input.action_press("ascend")
	await frames(20)
	check("V05 ascent", p.velocity.y > 0.6, "up velocity %.3f" % p.velocity.y)
	await fresh()
	Input.action_press("descend")
	await frames(20)
	check("V05 descent", p.velocity.y < -0.6, "down velocity %.3f" % p.velocity.y)
	await fresh()
	Input.action_press("forward")
	await frames(30)
	var normal_loss: float = p.stamina_max - p.stamina
	var normal_speed := p.velocity.length()
	await fresh()
	Input.action_press("forward")
	Input.action_press("boost")
	await frames(30)
	check("V05 boost", p.stamina_max - p.stamina > normal_loss * 2.5 and p.velocity.length() > normal_speed * 1.5, "normal loss %.3f speed %.3f; boost loss %.3f speed %.3f" % [normal_loss, normal_speed, p.stamina_max - p.stamina, p.velocity.length()])
	await fresh()
	p.stamina = 40
	await frames(60)
	check("V06 hover no recovery", p.stamina < 38 and not p.resting and p.velocity.length() == 0, "hover stamina %.3f" % p.stamina)
	# Normal offsets are actual collider faces, not a direct call to enter-rest.
	var approach_gap: float = (p.body_radius + p.rest_reach) * 0.5
	var surfaces := [
		["floor", Vector3(-6, approach_gap, 0), Vector3.UP],
		["wall", Vector3(-10 + approach_gap, 2, -4.85), Vector3.RIGHT],
		["ceiling", Vector3(-1, 9 - approach_gap, 0), Vector3.DOWN],
		["bed", Vector3(2.23, 1.84 + approach_gap, -2.8), Vector3.UP],
		# 001C: former center is now an open window. Use a flat fold valley,
		# halfway between samples 5 and 6 (11 segments per broad fold).
		["curtain", Vector3(-5.675, 4, -7.36+0.08+0.15*cos(10.0/11.0*PI)+approach_gap), Vector3.BACK]]
	for spec in surfaces:
		await fresh(spec[1])
		p.stamina = 30
		Input.action_press("perch")
		await frames(30)
		check("V06 perch " + spec[0], p.resting and p.surface_normal.dot(spec[2]) > 0.99, "rest=%s normal=%s surface=%s" % [p.resting, p.surface_normal, p.surface_name])
		var rest_position := p.position
		var rest_stamina: float = p.stamina
		await frames(45)
		check("V06 recover " + spec[0], p.resting and p.velocity.length() == 0 and p.position.distance_to(rest_position) < 0.001 and p.stamina > rest_stamina + 10 and not overlapping(), "stamina %.3f -> %.3f; drift %.6f" % [rest_stamina, p.stamina, p.position.distance_to(rest_position)])
		if spec[0] == "wall" or spec[0] == "ceiling":
			check("V10 perch camera " + spec[0], orbit.arm.get_hit_length() >= orbit.minimum_view_distance, "camera arm length %.3f" % orbit.arm.get_hit_length())
			if capture:
				await screenshot("perch-" + spec[0])
			Input.action_press("ascend")
			await frames(1)
			Input.action_release("ascend")
			check("V08 takeoff " + spec[0], not p.resting and p.rest_lock > 0 and p.position.distance_to(rest_position) >= p.takeoff_clearance - 0.004 and is_equal_approx(p.velocity.dot(spec[2]),p.takeoff_speed), "offset %.3f velocity=%s lock=%.3f" % [p.position.distance_to(rest_position), p.velocity, p.rest_lock])
			await frames(8)
			check("V08 no reattach " + spec[0], not p.resting and p.stamina < rest_stamina + 18 and not overlapping(), "still flying with E held, stamina %.3f" % p.stamina)
	# Impact enters low-speed contact but must wait through collision lock + stability.
	await fresh(Vector3(-9.6, 2, -4.85))
	p.velocity = Vector3(-3.4, 0, 0)
	Input.action_press("perch")
	await frames(10)
	check("V07 high impact rejected", not p.resting and p.rest_lock > 0.1, "impact lock %.3f hint=%s" % [p.rest_lock, p.rest_hint])
	await fresh()
	Input.action_press("perch")
	await frames(30)
	check("V07 air perch rejected", not p.resting and p.stamina < p.stamina_max and p.rest_hint.contains("靠近表面"), p.rest_hint)
	# Check the normal 40-second consumption path; no stamina override here.
	await fresh()
	await frames(2410)
	check("V09 natural exhaustion", p.stamina == 0 and not p.resting, "normal flight drain after 40.17s; stamina=%.6f" % p.stamina)
	Input.action_press("boost")
	await frames(5)
	check("V09 boost disabled", not p.boosting and p.velocity.y < 0 and p.stamina == 0, "exhausted vy %.3f" % p.velocity.y)
	Input.action_press("perch")
	await frames(500)
	check("V09 recovery route", p.resting and p.stamina > 30, "natural sink to floor + held E, rest=%s stamina=%.3f y=%.3f" % [p.resting, p.stamina, p.position.y])
	Input.action_release("boost")
	Input.action_release("perch")
	Input.action_press("ascend")
	await frames(2)
	Input.action_release("ascend")
	check("V09 fly again", not p.resting and p.stamina > 0 and p.velocity.y > 0, "recovered takeoff stamina %.3f vy %.3f" % [p.stamina, p.velocity.y])
	# Stamina bounds, fast alternating controls, multiple real boundary collisions.
	await fresh(Vector3(0, 2, 7.5))
	p.stamina = 0.02
	Input.action_press("boost")
	await frames(5)
	check("V09 lower bound", p.stamina == 0, "small remainder clamped to %.6f" % p.stamina)
	for side in [-1.0, 1.0]:
		await fresh(Vector3(side * 9.75, 2, -4.85))
		p.velocity = Vector3(side * 3.4, 0, 0)
		await frames(90)
		check("V10 wall boundary %s" % side, absf(p.position.x) < 10 - p.body_radius + 0.004 and not overlapping(), "position %s" % str(p.position))
	await fresh(Vector3(0, 8.75, 0))
	Input.action_press("ascend")
	Input.action_press("boost")
	await frames(120)
	check("V10 ceiling boundary", p.position.y < 9 - p.body_radius + 0.004 and not overlapping(), "ceiling y=%.3f" % p.position.y)
	await fresh(Vector3(0, 0.25, 1))
	Input.action_press("descend")
	Input.action_press("boost")
	await frames(120)
	check("V10 floor boundary", p.position.y > p.body_radius - 0.004 and not overlapping(), "floor y=%.3f" % p.position.y)
	await fresh()
	for i in 40:
		Input.action_press("forward" if i % 2 == 0 else "backward")
		Input.action_press("bank_left" if i % 2 == 0 else "bank_right")
		await frames(1)
		release_all()
	check("V10 alternating input", p.position.is_finite() and p.velocity.is_finite() and p.stamina >= 0 and p.stamina <= p.stamina_max, "finite transform and bounded stamina")
	# Real input handlers, not native OS automation. Headless doesn't support mouse capture.
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	orbit._unhandled_input(escape)
	check("V10 mouse released", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Esc handler releases mouse")
	if capture:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		orbit._unhandled_input(click)
		check("V10 mouse recaptured", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "left-click handler captures mouse")
	p.stamina = 2
	Input.action_press("reset")
	await frames(1)
	Input.action_release("reset")
	check("V10 reset", p.position.distance_to(p.spawn_position) < 0.01 and p.stamina > 99 and not p.resting and is_equal_approx(p.heading, p.spawn_heading) and is_equal_approx(orbit.yaw, orbit.opening_yaw) and is_equal_approx(orbit.pitch, orbit.opening_pitch), "R resets position/heading/state/stamina/opening view")
	# Wall-side camera contraction + fallback view checked with real SpringArm3D.
	await fresh(Vector3(0, 2, 7.90))
	orbit.yaw = 0
	orbit.pitch = 0
	await frames(5)
	check("V10 camera wall", orbit.camera.global_position.z < 7.98 and orbit.arm.get_hit_length() > 0.45, "wall camera=%s arm length %.3f" % [orbit.camera.global_position, orbit.arm.get_hit_length()])
	if capture:
		await screenshot("camera-wall")
	await fresh(Vector3(-6, approach_gap, 0))
	p.stamina = 99.9
	Input.action_press("perch")
	await frames(90)
	check("V09 upper bound", p.resting and p.stamina == p.stamina_max, "rest recovery capped %.3f" % p.stamina)
	release_all()
	var report := {"engine": Engine.get_version_info().string, "checks": checks, "failures": failures, "mode": "rendered" if capture else "headless", "records": records}
	var report_path := output_directory.path_join("rendered-checks.json" if capture else "flight-checks.json")
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("FLIGHT_CHECKS checks=%d failures=%d mode=%s" % [checks, failures, report.mode])
	lab.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)

func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func check_pitch_and_wings() -> void:
	await fresh(Vector3(-1.6, 3.5, 2.1))
	orbit.yaw = 0.8
	orbit.pitch = -0.55
	Input.action_press("forward")
	await frames(30)
	var forward_sink: float = p.velocity.y
	check("P01 forward pitch and dive", p.body_pitch < -0.3 and p.velocity.z < -1 and p.velocity.y < -0.2 and absf(p.visual.rotation.x - p.body_pitch) < 0.001, "pitch %.1f deg; velocity %s" % [rad_to_deg(p.body_pitch), p.velocity])
	if capture:
		await screenshot("pitch-forward")
	var rear_stroke := await sample_wing_motion(60)
	check("P02 wings sweep rearward", rear_stroke.average_z > 0.02 and rear_stroke.z_span > 0.1 and rear_stroke.y_span > 0.05 and rear_stroke.symmetry_error < 0.001, "actual right tip in body coordinates: %s" % JSON.stringify(rear_stroke))
	Input.action_release("forward")
	var pitch_before: float = absf(p.body_pitch)
	await frames(8)
	check("P03 pitch release inertia", absf(p.body_pitch) < pitch_before and absf(p.body_pitch) > 0.05 and p.velocity.z < -0.5 and p.velocity.y < -0.2, "pitch %.1f -> %.1f deg; velocity %s" % [rad_to_deg(pitch_before), rad_to_deg(absf(p.body_pitch)), p.velocity])
	await frames(30)
	check("P04 level without stopping", absf(p.body_pitch) < 0.001 and p.velocity.length() > 0.5, "pitch %.3f; speed %.3f" % [p.body_pitch, p.velocity.length()])
	await fresh(Vector3(-1.6, 3.5, 2.1))
	orbit.yaw = 0.8
	orbit.pitch = -0.55
	Input.action_press("backward")
	await frames(30)
	check("P05 backward pitch", p.body_pitch > 0.3 and p.velocity.z > 1 and p.velocity.y > 0.2, "pitch %.1f deg; velocity %s" % [rad_to_deg(p.body_pitch), p.velocity])
	if capture:
		await screenshot("pitch-backward")
	var front_stroke := await sample_wing_motion(60)
	check("P06 wings sweep forward", front_stroke.average_z < -0.02 and front_stroke.z_span > 0.1 and front_stroke.y_span > 0.05 and front_stroke.symmetry_error < 0.001, "actual right tip in body coordinates: %s" % JSON.stringify(front_stroke))
	await fresh(Vector3(-1.6, 3.5, 2.1))
	Input.action_press("forward")
	Input.action_press("ascend")
	await frames(30)
	check("P07 space overcomes dive", p.body_pitch < -0.3 and p.velocity.y > 0.6 and p.velocity.z < -1, "W+Space velocity %s" % str(p.velocity))
	await fresh(Vector3(-1.6, 3.5, 2.1))
	Input.action_press("forward")
	Input.action_press("descend")
	await frames(30)
	check("P08 Ctrl adds descent", p.velocity.y < forward_sink - 0.6, "W vy %.3f; W+Ctrl vy %.3f" % [forward_sink, p.velocity.y])
	await fresh(Vector3(-1.6, 3.5, 2.1))
	Input.action_press("forward")
	Input.action_press("bank_right")
	await frames(30)
	check("P09 pitch and bank coexist", p.body_pitch < -0.3 and p.bank < -0.3 and p.heading < -0.3 and p.visual.basis.is_finite(), "pitch %.3f bank %.3f heading %.3f" % [p.body_pitch, p.bank, p.heading])
	var body_forward: Vector3 = p.visual.global_basis.orthonormalized().z
	orbit.observe_mouse(Vector2(200, 100))
	check("P10 look does not pitch body", p.visual.global_basis.orthonormalized().z.is_equal_approx(body_forward), "camera observation cannot modify pitched body basis")
	# Rest still requires the real E path; no direct enter-rest calls.
	await fresh(Vector3(-6, (p.body_radius + p.rest_reach) * 0.5, 0))
	Input.action_press("perch")
	await frames(30)
	var folded_wing: Vector3 = p.wing_roots[1].rotation
	await frames(12)
	check("P11 rest folds wings", p.resting and p.body_pitch == 0 and p.wing_roots[1].rotation.is_equal_approx(folded_wing), "rest=%s pitch=%.3f stationary folded wing=%s" % [p.resting, p.body_pitch, folded_wing])
	Input.action_press("forward")
	await frames(10)
	check("P12 thrust cannot move perch", p.resting and p.body_pitch == 0 and p.velocity.length() == 0, "W while resting does not tilt/fly/recover in air")
	await fresh(Vector3(-1.6, 3.5, 2.1))
	Input.action_press("forward")
	await frames(25)
	release_all()
	Input.action_press("reset")
	await frames(1)
	Input.action_release("reset")
	check("P13 reset pitch and wings", p.body_pitch == 0 and absf(p.visual.rotation.x) < 0.001 and p.wing_drive == 0, "R clears pitch, visual pitch and wing direction")
	await fresh(Vector3(-1.6, 3.5, 2.1))
	p.stamina = 0.0 # Explicit boundary precondition; normal depletion is tested in V09.
	Input.action_press("backward")
	Input.action_press("ascend")
	Input.action_press("boost")
	await frames(60)
	check("P14 exhausted still sinks", not p.boosting and p.stamina == 0 and p.velocity.y < 0, "exhausted S+Space+Shift velocity %s" % str(p.velocity))
	await fresh()

func sample_wing_motion(count: int) -> Dictionary:
	var z_sum := 0.0
	var min_z := INF
	var max_z := -INF
	var min_y := INF
	var max_y := -INF
	var symmetry_error := 0.0
	for i in count:
		await frames(1)
		var half_width: float = p.wings[1].mesh.get_aabb().size.x * 0.5
		var tip: Vector3 = p.visual.to_local(p.wings[1].to_global(Vector3(half_width, 0, 0))) - p.wing_roots[1].position
		z_sum += tip.z
		min_z = minf(min_z, tip.z)
		max_z = maxf(max_z, tip.z)
		min_y = minf(min_y, tip.y)
		max_y = maxf(max_y, tip.y)
		symmetry_error = maxf(symmetry_error, absf(p.wing_roots[0].rotation.y + p.wing_roots[1].rotation.y))
	return {"average_z": z_sum / count, "z_span": max_z - min_z, "y_span": max_y - min_y, "symmetry_error": symmetry_error}

func fresh(at: Vector3 = Vector3(-1.6, 1.7, 2.1)) -> void:
	release_all()
	if not lab.get_node("Mission").is_running(): lab.get_node("Mission").start_run()
	p.reset_flight()
	p.position = at
	p.heading = 0.0
	p.rotation.y = 0.0
	orbit.yaw = 0
	orbit.pitch = -0.22
	await frames(2)

func release_all() -> void:
	for action in InputMap.get_actions():
		Input.action_release(action)

func overlapping() -> bool:
	var shape := SphereShape3D.new()
	shape.radius = p.body_radius - 0.003
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = p.global_transform
	query.collision_mask = 1
	query.exclude = [p.get_rid()]
	return not p.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func check(id: String, passed: bool, detail: String) -> void:
	checks += 1
	if not passed:
		failures += 1
	records.append({"check": id, "passed": passed, "detail": detail})
	print(("PASS " if passed else "FAIL ") + id + " | " + detail)

func screenshot(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(output_directory.path_join(label + ".png"))
	check("render " + label, error == OK, "viewport screenshot saved")
