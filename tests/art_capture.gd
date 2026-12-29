extends SceneTree
## Real viewport captures; auxiliary views are clearly identified in filenames.
func _initialize() -> void:
	call_deferred("capture")

func capture() -> void:
	var room: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	room.get_node("HUD").visible = false
	room.get_node("Mosquito").set_physics_process(false)
	room.get_node("OrbitCamera").set_physics_process(false)
	room.get_node("OrbitCamera").set_process_unhandled_input(false)
	if "--no-lamp" in OS.get_cmdline_user_args():
		for light in room.find_children("*", "OmniLight3D", true, false): light.light_energy = 0
	if "--no-outline" in OS.get_cmdline_user_args():
		for mesh in room.get_node("SleepingPerson").find_children("*", "MeshInstance3D", true, false):
			for i in mesh.mesh.get_surface_count(): mesh.get_active_material(i).next_pass = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var camera := Camera3D.new()
	camera.near = 0.02
	camera.fov = 60
	room.add_child(camera)
	camera.current = true
	var views := [
		["face-close",Vector3(2.75,3.70,-4.0),Vector3(4.0,2.3,-4.7)],
		["pose-inspection",Vector3(1.0,6.7,-0.8),Vector3(4.0,2.15,-3.3)],
		["pose-top",Vector3(4.0,7.5,-2.8),Vector3(4.01,2.1,-2.8)],
		["room-overview",Vector3(9.0,7.0,2.8),Vector3(-1.4,2.5,-0.5)],
		["window-low",Vector3(-1.65,2.2,-3.3),Vector3(-4.55,4.7,-7.3)],
		["door-wardrobe",Vector3(5.5,6.0,-5.7),Vector3(-3.1,2.9,6.1)]
	]
	var output := "res://docs/evidence/001C-20261108/inspection"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-dir="): output = arg.trim_prefix("--output-dir=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	for view in views:
		camera.fov = 70 if view[0] == "room-overview" else 60
		camera.position = view[1]
		camera.look_at(view[2],Vector3.FORWARD if view[0] == "pose-top" else Vector3.UP)
		for i in 12: await process_frame
		await RenderingServer.frame_post_draw
		var result := root.get_texture().get_image().save_png(output.path_join(view[0]+".png"))
		print("ART_CAPTURE ",view[0]," ",result)
	quit()
