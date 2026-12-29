extends Node3D
## Art lives in editable scenes; this root only controls runtime proof capture.
@onready var player: CharacterBody3D = $Mosquito
@onready var orbit: Node3D = $OrbitCamera
@export var route_verification: Script

func _ready() -> void:
	if "--verify-mission-route" in OS.get_cmdline_user_args() or "--verify-mission-death" in OS.get_cmdline_user_args() or "--verify-opening" in OS.get_cmdline_user_args():
		var route: Node = route_verification.new()
		add_child(route)
		route.start(self)
	elif "--capture-gallery" in OS.get_cmdline_user_args(): _capture_gallery()
	elif "--capture-proof" in OS.get_cmdline_user_args(): _capture_proof()

func _output_dir() -> String:
	var output := "res://docs/evidence/obstacle-routes-20261121/gallery"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-dir="): output = arg.trim_prefix("--output-dir=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	return output

func _capture_proof() -> void:
	var output := _output_dir()
	orbit.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in 16: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var result := get_viewport().get_texture().get_image().save_png(output.path_join("flight-lab.png"))
	print("CAPTURE_PROOF result=",result)
	get_tree().quit(result)

func _capture_gallery() -> void:
	var output := _output_dir()
	$HUD.visible = false
	orbit.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in 24: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var result := get_viewport().get_texture().get_image().save_png(output.path_join("opening.png"))
	print("ART_GALLERY opening result=",result)
	var names := ["room-overview","person-forearm","window-low","door-wardrobe"]
	for view in names.size():
		$ArtViews.select_view(view)
		for i in 12: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var error := get_viewport().get_texture().get_image().save_png(output.path_join(names[view]+".png"))
		print("ART_GALLERY ",names[view]," result=",error)
		result = maxi(result,error)
	$ArtViews.select_view(-1)
	$HUD.visible = true
	var expected: Camera3D = $ArtViews.camera if $Mission.intro_step < $Mission.INTRO_LINES.size() else orbit.camera
	var restored: bool = expected.current and player.is_physics_processing() == $Mission.is_running()
	print("ART_GALLERY return_to_play=",restored)
	get_tree().quit(result if restored else 1)
