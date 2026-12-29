extends SceneTree
## Contact and presentation boundaries introduced by task 001C.
var results: Array[Dictionary] = []
var failures := 0
var room: Node3D
var player: CharacterBody3D
var skel: Skeleton3D

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	room = load("res://scenes/main.tscn").instantiate()
	check("editable art exists before ready", room.get_node("Bed").get_child_count() > 30 and room.get_node("Bedroom").find_children("*","MeshInstance3D").size() > 20 and room.get_node("SleepingPerson").has_node("M1SleepingPose/GeneralSkeleton"), "Art is serialized, independent of runtime construction")
	root.add_child(room)
	current_scene = room
	room.get_node("Mission").start_run()
	player = room.get_node("Mosquito")
	room.get_node("OrbitCamera").set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	skel = room.get_node("SleepingPerson/M1SleepingPose/GeneralSkeleton")
	await ticks(5)
	var upper := point("RightUpperArm")
	var elbow := point("RightLowerArm")
	var wrist := point("RightHand")
	check("relaxed arm and grounded hand", elbow.z-upper.z > 0.20 and wrist.z-elbow.z > 0.60 and absf(wrist.y-elbow.y) < 0.03 and elbow.y > 1.95 and elbow.y < 2.05, "shoulder=%s elbow=%s wrist=%s" % [upper,elbow,wrist])
	var palm := skel.global_basis * skel.get_bone_global_pose(skel.find_bone("RightHand")).basis.z
	check("palm lies on bed", palm.normalized().dot(Vector3.DOWN) > 0.99, "palm normal=%s" % palm.normalized())
	var face: MeshInstance3D = skel.get_node("Face")
	var eye := -1
	for i in face.mesh.get_blend_shape_count():
		if face.mesh.get_blend_shape_name(i) == "Fcl_EYE_Close": eye = i
	check("closed eye morph", eye >= 0 and is_equal_approx(face.get_blend_shape_value(eye),1.0), "VRM closed-eye expression is stored")
	var textures := true
	for mesh in skel.find_children("*","MeshInstance3D",true,false):
		for i in mesh.mesh.get_surface_count():
			var mat: Material = mesh.get_active_material(i)
			textures = textures and mat is ShaderMaterial and mat.get_shader_parameter("base_texture") is Texture2D and mat.get_shader_parameter("shade_texture") is Texture2D
	check("VRM base and shade atlases preserved", textures, "Compatibility toon materials contain source textures; full MToon is not claimed")
	check("old person geometry not attached", room.get_node("SleepingPerson").get_script() == null and not room.get_node("SleepingPerson").has_node("NearSleeve"), "Only new VRM wrapper and rebuilt colliders are active")
	# Eight flat fold valleys, using independent ray contacts and actual E input.
	var curtain_ok := true
	var maximum_error := 0.0
	for side in [-1,1]:
		for fold in 4:
			var x: float = -4.6+side*(1.075+fold*0.51)
			var z := -7.36+0.08+0.15*cos(10.0/11.0*PI)
			var expected := Vector3(x,4.0,z)
			var hit := ray(expected+Vector3(0,0,0.8),expected-Vector3(0,0,0.3))
			if hit.is_empty():
				curtain_ok = false
				continue
			maximum_error = maxf(maximum_error,hit.position.distance_to(expected))
			curtain_ok = curtain_ok and hit.collider.get_meta("surface_name","") == "窗帘" and hit.normal.dot(Vector3.BACK) > 0.99
			player.reset_flight()
			player.global_position = expected+Vector3.BACK*((player.body_radius+player.rest_reach)*0.5)
			Input.action_press("perch")
			await ticks(30)
			Input.action_release("perch")
			curtain_ok = curtain_ok and player.resting and player.surface_name == "窗帘" and absf(player.position.z-z-player.body_radius-player.perch_clearance) < 0.002 and not overlaps()
	check("eight curtain folds support aligned perching", curtain_ok and maximum_error < 0.002, "max visual/contact error=%.6fm; all 8 valleys E-perched without overlap" % maximum_error)
	player.reset_flight()
	player.global_position = Vector3(-2,0.028+(player.body_radius+player.rest_reach)*0.5,0)
	Input.action_press("perch")
	await ticks(30)
	Input.action_release("perch")
	check("rug contact matches visible top", player.resting and player.surface_name == "地毯" and absf(player.position.y-0.028-player.body_radius-player.perch_clearance)<0.002 and not overlaps(), "rest=%s y=%.6f surface=%s" % [player.resting,player.position.y,player.surface_name])
	var pillow := ray(Vector3(3.1,3,-4.95),Vector3(3.1,1.8,-4.95))
	check("pillow has rounded contact", not pillow.is_empty() and pillow.collider.get_meta("surface_name","") == "枕头" and pillow.position.y > 2.0, "pillow ray=%s" % str(pillow.get("position",Vector3.ZERO)))
	var glass := ray(Vector3(-4.6,4,-7.0),Vector3(-4.6,4,-8.0))
	check("open curtain gap meets window glass", not glass.is_empty() and glass.collider.get_meta("surface_name","") == "玻璃" and absf(glass.position.z+7.835)<0.002, "window gap contact=%s" % str(glass.get("position",Vector3.ZERO)))
	# 002: presentation belongs to briefing/results, never an active-mission pause.
	room.get_node("Mission").restart_run()
	await ticks(2)
	var views: Node3D = room.get_node("ArtViews")
	var origin := player.position
	var stamina: float = player.stamina
	var switches_ok := true
	for view in 4:
		key_to(views,KEY_F3)
		await ticks(4)
		switches_ok = switches_ok and views.index == view and views.camera.current and not player.is_physics_processing() and player.position.is_equal_approx(origin) and is_equal_approx(player.stamina,stamina) and not views.view_name.is_empty()
	key_to(views,KEY_F3)
	await ticks(2)
	check("F3 showcase returns to opening", switches_ok and views.index == -1 and not player.is_physics_processing() and views.camera.current and room.get_node("Mission").intro_step == 0, "4 labeled viewpoints; return keeps opening frozen")
	key_to(views,KEY_F3)
	var reset := InputEventKey.new()
	reset.physical_keycode = KEY_R
	reset.pressed = true
	views._unhandled_input(reset)
	check("R leaves showcase", views.index == -1 and not player.is_physics_processing(), "R restores briefing from showcase")
	var hud := room.get_node("HUD")
	check("compact HUD defaults", not hud.debug_panel.visible and hud.visible, "No large debugging panel at startup")
	key_to(hud,KEY_F1)
	check("F1 restores diagnostics", hud.debug_panel.visible, "Flight diagnostics remain available")
	key_to(hud,KEY_F1)
	key_to(hud,KEY_F2)
	check("F2 hides overlay", not hud.visible, "Clean game screenshot mode")
	key_to(hud,KEY_F2)
	check("F2 restores overlay", hud.visible, "HUD can be restored")
	var output := "res://docs/evidence/review-20261121/art-checks.json"
	FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify({"engine":Engine.get_version_info().string,"checks":results.size(),"failures":failures,"records":results},"\t"))
	print("ART_CHECKS checks=%d failures=%d" % [results.size(),failures])
	quit(0 if failures == 0 else 1)

func point(bone_name: String) -> Vector3:
	return skel.global_transform * skel.get_bone_global_pose(skel.find_bone(bone_name)).origin

func ray(start: Vector3, end: Vector3) -> Dictionary:
	return player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start,end,1))

func overlaps() -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = player.body_radius-0.0015
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY,player.global_position)
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	return not player.get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func ticks(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func key_to(node: Node, code: int) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	node._unhandled_input(event)

func check(label: String, passed: bool, detail: String) -> void:
	failures += int(not passed)
	results.append({"check":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" | "+detail)
