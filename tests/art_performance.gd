extends SceneTree
## Identical world-space camera path before/after, independent of spawn/contacts.
## This is a render-cost measurement, not evidence of a playable input route.
var path := [
	[Vector3(1.1,2.95,-2.6),Vector3(3.9,2.2,-4.2)],
	[Vector3(2.0,2.45,-3.0),Vector3(3.0,2.0,-3.65)],
	[Vector3(8.2,6.7,3.3),Vector3(-1.0,2.5,-2.0)],
	[Vector3(-1.65,2.2,-3.3),Vector3(-4.55,4.7,-7.3)]
]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var room: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	room.get_node("Mosquito").set_physics_process(false)
	room.get_node("OrbitCamera").set_physics_process(false)
	room.get_node("OrbitCamera").set_process_unhandled_input(false)
	room.get_node("HUD").visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var camera := Camera3D.new()
	camera.fov = 60
	camera.near = 0.012
	room.add_child(camera)
	camera.current = true
	camera.position = path[0][0]
	camera.look_at(path[0][1])
	for i in 180: await process_frame
	var times: Array[float] = []
	var previous := Time.get_ticks_usec()
	var peak_draw_calls := 0
	for i in 960:
		var segment: int = i/240
		var next := (segment+1)%4
		var fraction := smoothstep(0.0,1.0,float(i%240)/240)
		camera.position = path[segment][0].lerp(path[next][0],fraction)
		camera.look_at(path[segment][1].lerp(path[next][1],fraction))
		await process_frame
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now-previous)/1000.0)
		previous = now
		peak_draw_calls = maxi(peak_draw_calls,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	times.sort()
	var total := 0.0
	for t in times: total += t
	var result := {"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"resolution":root.size,"path":path,"samples":times.size(),"warmup":180,"fixed_simulation_fps":60,"vsync":"disabled","msaa_3d":root.msaa_3d,"median_ms":times[480],"p95_ms":times[912],"mean_ms":total/times.size(),"peak_draw_calls":peak_draw_calls,"static_memory_mb":Performance.get_monitor(Performance.MEMORY_STATIC)/1048576.0}
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
	assert(not output.is_empty())
	FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	print("MATCHED_ART_PERFORMANCE ",JSON.stringify(result))
	quit()
