extends SceneTree
## Same resolution, renderer, input sequence and frame count for both art versions.
var frames: Array[float] = []
var process_times: Array[float] = []
var previous := 0
var room: Node3D

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	room = load("res://scenes/main.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	room.get_node("OrbitCamera").set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await steps([], 120, false)
	for loop in 4:
		await steps(["reset"], 1, false)
		await steps(["forward", "ascend"], 9)
		await steps(["forward"], 39)
		await steps(["backward"], 61)
		await steps(["forward"], 25)
		await steps(["descend"], 35)
		await steps(["perch"], 65)
		await steps(["ascend"], 10)
	frames.sort()
	process_times.sort()
	var result := {"engine": Engine.get_version_info().string, "resolution": root.size, "renderer": RenderingServer.get_current_rendering_method(), "frame_count": frames.size(), "median_frame_ms": frames[frames.size()/2], "p95_frame_ms": frames[int(frames.size()*0.95)], "mean_frame_ms": sum(frames)/frames.size(), "median_process_ms": process_times[process_times.size()/2], "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "render_objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), "memory_static_mb": Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0}
	var output := "res://docs/evidence/001C-20261108/performance-before.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
	FileAccess.open(output, FileAccess.WRITE).store_string(JSON.stringify(result, "\t"))
	print("ART_BENCHMARK ", JSON.stringify(result))
	quit()

func steps(actions: Array, count: int, sample := true) -> void:
	for action in ["forward", "backward", "ascend", "descend", "perch", "reset"]: Input.action_release(action)
	for action in actions: Input.action_press(action)
	for frame in count:
		await physics_frame
		await process_frame
		var now := Time.get_ticks_usec()
		if sample and previous > 0:
			frames.append((now-previous)/1000.0)
			process_times.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000.0)
		previous = now
	for action in actions: Input.action_release(action)

func sum(data: Array[float]) -> float:
	var total := 0.0
	for value in data: total += value
	return total
