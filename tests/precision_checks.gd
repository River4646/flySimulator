extends SceneTree
## Same real input and positions before/after task 004. Teleports set fixtures only.
var room: Node3D
var p: CharacterBody3D
var m: Node
var records: Array = []
var failures := 0
var output := "res://docs/evidence/004-20261121/precision"
var baseline := false
func _initialize() -> void: call_deferred("run")
func run() -> void:
	baseline = "--baseline" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-dir="): output = arg.trim_prefix("--output-dir=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	room = load("res://scenes/main.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	p = room.get_node("Mosquito")
	m = room.get_node("Mission")
	room.get_node("HumanAlert").enabled = false
	for action in ["ascend","descend"]:
		for frames in [2,3,60]:
			start_at(Vector3(0,4,0))
			var origin: Vector3 = p.position
			Input.action_press(action)
			await ticks(frames)
			Input.action_release(action)
			var pressed: Vector3 = p.position
			var speed: Vector3 = p.velocity
			await ticks(60)
			var record := {"case":action+str(frames),"pressed_displacement":str(pressed-origin),"release_1s_displacement":str(p.position-pressed),"total_y":absf(p.position.y-origin.y),"release_velocity":str(speed),"velocity_after_1s":str(p.velocity)}
			if not baseline: check(action+str(frames),record.total_y>0.025 and record.total_y<0.15 if frames<4 else record.total_y>0.7)
			records.append(record)
			print("PRECISION ",JSON.stringify(record))
	var skin: Node3D = room.get_node("SleepingPerson/Forearm")
	var fixtures := {"forearm":skin.to_global(skin.patch_center)+skin.patch_normal*0.065,"bed":Vector3(2.32,1.903,-3.45),"wall":Vector3(9.94,4,0),"ceiling":Vector3(0,8.94,0)}
	for name in fixtures:
		start_at(fixtures[name])
		Input.action_press("perch")
		await ticks(35)
		Input.action_release("perch")
		check(name+" real E attach",p.resting)
		var normal: Vector3 = p.surface_normal
		var origin: Vector3 = p.position
		Input.action_press("ascend")
		await ticks(1)
		var initial: Vector3 = p.velocity
		await ticks(1)
		Input.action_release("ascend")
		await ticks(60)
		var distance: float = (p.position-origin).dot(normal)
		var record := {"case":name+" takeoff 2 frames","initial_speed":initial.length(),"normal_alignment":initial.normalized().dot(normal),"outward_distance_1s":distance,"resting":p.resting,"position":str(p.position)}
		records.append(record)
		print("PRECISION ",JSON.stringify(record))
		if not baseline: check(name+" reliable nearby takeoff",not p.resting and initial.normalized().dot(normal)>0.99 and distance>0.015 and distance<0.18)
	FileAccess.open(output.path_join("precision.json"),FileAccess.WRITE).store_string(JSON.stringify({"baseline":baseline,"failures":failures,"records":records},"\t"))
	print("PRECISION_CHECKS failures=",failures)
	quit(1 if failures else 0)
func start_at(point: Vector3) -> void:
	m.restart_run()
	m.start_run()
	room.get_node("OrbitCamera").set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	p.position = point
func ticks(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame
func check(title: String,passed: bool) -> void:
	failures += int(not passed)
	print(("PASS " if passed else "FAIL ")+title)
