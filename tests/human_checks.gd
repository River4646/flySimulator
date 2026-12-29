extends SceneTree
## Controlled positions for threat boundaries. The separate mission route starts at spawn.

var room: Node3D
var player: CharacterBody3D
var mission: Node
var human: Node3D
var skin: StaticBody3D
var failures := 0
var checks := 0
var visual := false
var output := "res://docs/evidence/final-20261121"
var briefing_trace: Array = []
class InputProbe extends Node:
	var events: Array = []
	func _input(event: InputEvent) -> void:
		if event is InputEventKey or event is InputEventMouseButton:
			events.append({"frame":Engine.get_physics_frames(),"event":event.as_text(),"pressed":event.is_pressed()})

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output-dir="):
			output = argument.trim_prefix("--output-dir=")
	visual = "--visual" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	var probe := InputProbe.new()
	root.add_child(probe)
	room = load("res://scenes/main.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	player = room.get_node("Mosquito")
	mission = room.get_node("Mission")
	human = room.get_node("HumanAlert")
	skin = room.get_node("SleepingPerson/Forearm")
	var patch: Vector3 = skin.to_global(skin.patch_center)
	var normal: Vector3 = (skin.global_basis * skin.patch_normal).normalized()
	var sample_position := patch + normal * 0.065
	var initial_delay: float = human.seconds_left
	for index in 40:
		briefing_trace.append({"frame":Engine.get_physics_frames(),"phase":mission.phase,"remaining":mission.remaining,"alert_state":human.state,"alert_seconds":human.seconds_left,"begin_pressed":Input.is_action_pressed("begin_mission"),"begin_just_pressed":Input.is_action_just_pressed("begin_mission"),"reset_pressed":Input.is_action_pressed("reset"),"pause_pressed":Input.is_action_pressed("release_mouse")})
		await ticks(1)
	var frozen: bool = mission.phase == mission.Phase.BRIEFING and human.state == human.State.SLEEPING and human.seconds_left == initial_delay
	FileAccess.open(output.path_join("briefing-trace.json"),FileAccess.WRITE).store_string(JSON.stringify({"passed":frozen,"frames":briefing_trace,"native_events":probe.events},"\t"))
	print("BRIEFING phase=%s remaining=%s alert=%s delay=%s initial=%s native_events=%s" % [mission.phase,mission.remaining,human.state,human.seconds_left,initial_delay,probe.events])
	check("briefing freezes alert",frozen)
	human.first_check = Vector2(1.0, 1.0)
	human.check_interval = Vector2(0.45, 0.45)

	start_at(mission.beacon.global_position)
	await ticks(195)
	check("human does not attack distant mosquito", human.strike_count == 0 and mission.health == 1)

	start_at(sample_position)
	var barrier := StaticBody3D.new()
	var eye: Vector3 = human.lookout.global_position + Vector3(-0.20, 0.43, 0.15)
	barrier.position = eye.lerp(sample_position, 0.5)
	barrier.basis = Basis.looking_at(sample_position - eye)
	var barrier_shape := BoxShape3D.new()
	barrier_shape.size = Vector3(0.35, 0.35, 0.04)
	var collision := CollisionShape3D.new()
	collision.shape = barrier_shape
	barrier.add_child(collision)
	root.add_child(barrier)
	await ticks(195)
	check("occluder prevents a locked attack", human.strike_count == 0 and mission.health == 1)
	barrier.queue_free()
	await ticks(3)

	start_at(sample_position)
	await attach()
	check("threat fixture uses actual E sampling", player.is_sampling_attached() and mission.carried > 0.0)
	check("detects visible mosquito", await wait_for_alert(human.State.WINDUP, 120))
	await ticks(18)
	var binding: Dictionary = human.strike_binding.duplicate(true)
	var arm_at_warning: Vector3 = human.world_bone(human.arm_bones[2]).origin
	var before_pause: float = human.seconds_left
	var paused_skin: PackedVector3Array = skin.current_faces.duplicate()
	var paused_position: Vector3 = player.global_position
	var samples: float = mission.carried
	check("windup raises the rigged hand and displays warning", human.mark.visible and arm_at_warning.distance_to(human.rest_frames[2].origin) > 0.1)
	await shot("07-windup")
	mission.toggle_pause()
	await ticks(100)
	check("pause freezes attack, sample, geometry, attached mosquito and health", human.state == human.State.WINDUP and human.seconds_left == before_pause and mission.carried == samples and mission.health == 1 and skin.current_faces == paused_skin and player.global_position == paused_position)
	mission.toggle_pause()
	Input.action_press("ascend")
	Input.action_press("boost")
	await ticks(40)
	Input.action_release("ascend")
	Input.action_release("boost")
	await wait_for_alert(human.State.RECOVERY, 100)
	print("ESCAPE phase=%s strike=%s hits=%s health=%s binding=%s point=%s player=%s" % [mission.phase,human.strike_count,human.hit_count,mission.health,human.strike_binding==binding,human.strike_point,player.global_position])
	check("Space/Shift escape beats locked swat", human.strike_count == 1 and human.hit_count == 0 and human.strike_binding == binding and player.global_position.distance_to(human.strike_point) > human.HIT_RADIUS and mission.health == 1)
	check("escaping preserves carried samples", not player.is_sampling_attached() and mission.carried >= samples and mission.delivered == 0.0)

	start_at(sample_position)
	await attach()
	var reached: bool = await wait_for_alert(human.State.RECOVERY, 215)
	print("HIT phase=%s strike=%s hits=%s health=%s point=%s normal=%s impact=%s player=%s attached=%s clearance=%s" % [mission.phase,human.strike_count,human.hit_count,mission.health,human.strike_point,human.strike_normal,human.last_impact,player.global_position,player.is_sampling_attached(),human.palm_clearance])
	var query := PhysicsRayQueryParameters3D.create(human.last_impact,player.global_position,1,[player.get_rid(),human.arm_bodies[0].get_rid(),human.arm_bodies[1].get_rid()])
	print("HIT_RAY ",room.get_world_3d().direct_space_state.intersect_ray(query))
	print("RIG far=%s near=%s far_wrist=%s near_wrist=%s lengths=%s,%s" % [human.rest_frames[0].origin,human.sample_rest_frames[0].origin,human.world_bone(human.arm_bones[2]).origin,human.world_bone(human.sample_bones[2]).origin,human.rest_frames[0].origin.distance_to(human.rest_frames[1].origin),human.rest_frames[1].origin.distance_to(human.rest_frames[2].origin)])
	check("motionless target is struck", reached and human.strike_count == 1 and human.hit_count == 1 and mission.health == 0 and mission.result.get("reason") == "dead")
	check("animated palm reaches locked point", human.last_impact.distance_to(human.strike_point) < 0.08)
	await shot("08-swat-hit")
	await ticks(40)
	check("one lethal swing settles exactly once", mission.health == 0)
	await ticks(510)
	check("first actual hit settles death and forfeits carried samples", mission.result.get("reason") == "dead" and mission.health == 0 and mission.carried > 0.0 and mission.delivered == 0.0 and mission.finish_count == 1)
	await shot("09-death-result")
	var strikes: int = human.strike_count
	await ticks(100)
	check("finished game freezes attacks", human.strike_count == strikes and mission.finish_count == 1)
	Input.action_press("reset")
	await ticks(2)
	Input.action_release("reset")
	check("R clears attack, both arm poses, binding, damage and score", mission.health == 1 and human.state == human.State.SLEEPING and human.strike_count == 0 and not human.mark.visible and mission.carried == 0.0 and mission.result.is_empty() and human.world_bone(human.arm_bones[2]).is_equal_approx(human.rest_frames[2]) and human.world_bone(human.sample_bones[2]).is_equal_approx(human.sample_rest_frames[2]) and player._rest_contact.is_empty() and human.strike_binding.is_empty())
	print("HUMAN_CHECKS checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

func start_at(point: Vector3) -> void:
	mission.restart_run()
	mission.start_run()
	room.get_node("OrbitCamera").set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.global_position = point

func attach() -> void:
	Input.action_press("perch")
	await ticks(35)
	Input.action_release("perch")

func wait_for_alert(state: int, timeout_frames: int) -> bool:
	for _index in timeout_frames:
		if human.state == state:
			return true
		await ticks(1)
	return false

func ticks(count: int) -> void:
	for _index in count:
		await physics_frame
		await process_frame

func shot(name: String) -> void:
	if visual:
		await RenderingServer.frame_post_draw
		check("screenshot " + name, root.get_texture().get_image().save_png(output.path_join(name + ".png")) == OK)

func check(title: String, passed: bool) -> void:
	checks += 1
	failures += int(not passed)
	print(("PASS " if passed else "FAIL ") + title)

