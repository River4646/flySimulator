extends SceneTree
## Authoring utility, run in Godot. Output is ordinary editable .tscn scenes.
## It is never called by the game. Original VRM and VRoid files are read-only.
var mats: Dictionary = {}
var skel: Skeleton3D
var avatar: Node3D

func _initialize() -> void:
	call_deferred("build")

func build() -> void:
	DirAccess.make_dir_recursive_absolute("res://scenes/art")
	DirAccess.make_dir_recursive_absolute("res://assets/art")
	for entry in [["wood", "80624e"], ["wood_edge", "a18369"], ["wood_dark", "59493f"], ["sheet", "e8dfd3"], ["pillow", "eee8dd"], ["quilt", "728594"], ["hem", "9caab3"], ["wall", "cec8c2"], ["trim", "e5dfd6"], ["metal", "635c52"], ["ceramic", "cbd4cd"], ["sage", "98a59a"], ["book", "657985"], ["paper", "d3cab6"], ["night", "2b344b"], ["rug", "78877f"]]:
		var mat := StandardMaterial3D.new()
		mat.resource_name = entry[0]
		mat.albedo_color = Color(entry[1])
		mat.roughness = 0.88
		if entry[0] == "metal":
			mat.metallic = 0.55
			mat.roughness = 0.4
		ResourceSaver.save(mat, "res://assets/art/%s.tres" % entry[0])
		mats[entry[0]] = mat
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color("dbbc8f")
	lamp.emission_enabled = true
	lamp.emission = Color("d9ac71")
	lamp.emission_energy_multiplier = 0.55
	lamp.roughness = 1.0
	ResourceSaver.save(lamp, "res://assets/art/lampshade.tres")
	mats["lamp"] = lamp
	await character()
	bed()
	bedside()
	room("--full" in OS.get_cmdline_user_args())
	if "--full" in OS.get_cmdline_user_args(): window_corner()
	print("ART_SCENES_SAVED stage=", "full" if "--full" in OS.get_cmdline_user_args() else "bedside")
	quit()

func save_scene(node: Node, path: String) -> void:
	assign_owner(node, node)
	var scene := PackedScene.new()
	assert(scene.pack(node) == OK)
	assert(ResourceSaver.save(scene, path, ResourceSaver.FLAG_COMPRESS if path.ends_with(".scn") else 0) == OK)
	node.queue_free()

func assign_owner(node: Node, owner_root: Node) -> void:
	for child in node.get_children():
		child.owner = owner_root
		if child.scene_file_path.is_empty(): assign_owner(child, owner_root)

func character() -> void:
	var wrapper := Node3D.new()
	wrapper.name = "SleepingPerson"
	root.add_child(wrapper)
	avatar = load("res://assets/charactor/m1.vrm").instantiate()
	avatar.name = "M1SleepingPose"
	wrapper.add_child(avatar)
	avatar.scene_file_path = ""
	# Imported springs and expression animations are unnecessary for this static pose.
	for node in avatar.find_children("*", "", true, false):
		if node is AnimationPlayer or node is SkeletonModifier3D or node.name == "secondary":
			node.get_parent().remove_child(node)
			node.queue_free()
	avatar.set_script(null)
	skel = avatar.get_node("GeneralSkeleton")
	# Aim the actual retargeted bones, rather than rotating a T-pose as one object.
	aim("RightUpperArm", Vector3(-0.85, -0.44, -0.28))
	aim("RightLowerArm", Vector3(0.02, -0.999, 0.0))
	aim("LeftUpperArm", Vector3(0.72, -0.68, 0.10))
	aim("LeftLowerArm", Vector3(-0.55, -0.78, 0.30))
	# Retargeted hand local Z is the palm normal. Lay palms on the bed/cover
	# instead of leaving them edge-on after the upper-arm rotation.
	set_global_rotation(skel.find_bone("RightHand"), Basis(Vector3.RIGHT, Vector3.DOWN, Vector3.FORWARD))
	var far_hand_axis := Vector3(-0.55,-0.78,0).normalized()
	set_global_rotation(skel.find_bone("LeftHand"), Basis(far_hand_axis.cross(Vector3.FORWARD),far_hand_axis,Vector3.FORWARD))
	aim("LeftUpperLeg", Vector3(0.025, -0.999, 0.015))
	aim("LeftLowerLeg", Vector3(0, -0.998, -0.06))
	aim("RightUpperLeg", Vector3(-0.06, -0.997, 0.035))
	aim("RightLowerLeg", Vector3(0.015, -0.999, -0.025))
	var neck := skel.find_bone("Neck")
	var neck_pose := skel.get_bone_global_pose(neck)
	set_global_rotation(neck, Basis(Vector3.UP, deg_to_rad(-42)) * neck_pose.basis)
	# Preserve the source hand/finger rests; they have their own retarget axes.
	avatar.rotation_degrees = Vector3(-90, 0, 0)
	avatar.scale = Vector3.ONE * 2.78
	# Wrapper retains old origin (4.2, 1.84, -4.7) for external compatibility.
	avatar.position = Vector3(-0.2, 0.41, 4.28)
	for mesh in avatar.find_children("*", "MeshInstance3D", true, false):
		mesh.mesh = mesh.mesh.duplicate()
		if mesh.name == "Body":
			# Non-destructive display derivative: legs/shoes stay fully under the cover.
			# No source geometry is altered; the original VRM remains available.
			var original: ArrayMesh = mesh.mesh
			var arrays := original.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var kept := PackedInt32Array()
			for triangle in indices.size()/3:
				var i := triangle*3
				if maxf(vertices[indices[i]].y,maxf(vertices[indices[i+1]].y,vertices[indices[i+2]].y)) >= 1.02:
					kept.append_array(indices.slice(i,i+3))
			arrays[Mesh.ARRAY_INDEX] = kept
			var cropped := ArrayMesh.new()
			cropped.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, original.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
			cropped.surface_set_material(0, original.surface_get_material(0))
			mesh.mesh = cropped
		for i in mesh.mesh.get_blend_shape_count():
			if mesh.mesh.get_blend_shape_name(i) == "Fcl_EYE_Close": mesh.set_blend_shape_value(i, 1.0)
		for i in mesh.mesh.get_surface_count():
			var material: Material = mesh.get_active_material(i).duplicate()
			if material is ShaderMaterial:
				# The original MToon pass produced washed-out skin and serrated white
				# borders in Compatibility. Retain its actual base/shade atlas and
				# alpha cutout, using a small native-lighting adapter for this build.
				var adapted := ShaderMaterial.new()
				adapted.resource_name = material.resource_name + " / Compatibility"
				adapted.shader = load("res://assets/art/character_toon.gdshader")
				adapted.set_shader_parameter("base_texture", material.get_shader_parameter("_MainTex"))
				adapted.set_shader_parameter("shade_texture", material.get_shader_parameter("_ShadeTexture"))
				adapted.set_shader_parameter("base_color", material.get_shader_parameter("_Color"))
				adapted.set_shader_parameter("cutoff", 0.5)
				material = adapted
			# Replace the mesh's base material too: an override alone still exports
			# unused original MToon passes and triggers their release shader compiler.
			mesh.mesh.surface_set_material(i, material)
			mesh.set_surface_override_material(i, null)
	await process_frame
	skel.force_update_all_bone_transforms()
	var head := bone_point("Head")
	var head_marker := Marker3D.new()
	head_marker.name = "Head"
	head_marker.position = head
	wrapper.add_child(head_marker)
	var elbow := bone_point("RightLowerArm")
	var wrist := bone_point("RightHand")
	var marker := Marker3D.new()
	marker.name = "ForearmTarget"
	marker.position = elbow.lerp(wrist, 0.62) + Vector3(-0.12, 0.03, 0)
	wrapper.add_child(marker)
	segment_collision(wrapper, "Forearm", elbow, wrist, 0.128)
	segment_collision(wrapper, "NearUpperArm", bone_point("RightUpperArm"), elbow, 0.19)
	segment_collision(wrapper, "NearHand", wrist, wrist + (wrist-elbow).normalized()*0.30, 0.13)
	segment_collision(wrapper, "FarArm", bone_point("LeftLowerArm"), bone_point("LeftHand"), 0.13)
	segment_collision(wrapper, "FarUpperArm", bone_point("LeftUpperArm"), bone_point("LeftLowerArm"), 0.19)
	segment_collision(wrapper, "Torso", bone_point("Hips"), bone_point("Neck"), 0.38)
	segment_collision(wrapper, "HeadBody", head+Vector3(0, 0.08, -0.08), head+Vector3(0, 0.09, -0.21), 0.285)
	FileAccess.open("res://docs/evidence/001C-20261108/pose-points.json", FileAccess.WRITE).store_string(JSON.stringify({"scale": 2.78, "body_length_approx": 1.761558*2.78, "head_local": head, "elbow_local": elbow, "wrist_local": wrist, "forearm_target_local": marker.position, "source": "m1.vrm, retargeted humanoid, closed-eye morph"}, "\t"))
	print("POSE head=", head, " elbow=", elbow, " wrist=", wrist, " target=", marker.position)
	# Keep embedded character images in a binary scene and targets in a text wrapper.
	wrapper.remove_child(avatar)
	save_scene(avatar, "res://scenes/art/m1_sleeping.scn")
	var saved_avatar: Node3D = load("res://scenes/art/m1_sleeping.scn").instantiate()
	wrapper.add_child(saved_avatar)
	save_scene(wrapper, "res://scenes/sleeping_person.tscn")

func aim(bone_name: String, direction: Vector3) -> void:
	var index := skel.find_bone(bone_name)
	var rest := skel.get_bone_global_rest(index).basis
	set_global_rotation(index, Basis(Quaternion(rest.y.normalized(), direction.normalized())) * rest)

func set_global_rotation(index: int, rotation_basis: Basis) -> void:
	var parent_index := skel.get_bone_parent(index)
	var parent_basis := skel.get_bone_global_pose(parent_index).basis if parent_index >= 0 else Basis.IDENTITY
	skel.set_bone_pose_rotation(index, (parent_basis.inverse() * rotation_basis).orthonormalized().get_rotation_quaternion())
	skel.force_update_all_bone_transforms()

func bone_point(bone_name: String) -> Vector3:
	return avatar.transform * (skel.transform * skel.get_bone_global_pose(skel.find_bone(bone_name)).origin)

func segment_collision(parent: Node3D, label: String, start: Vector3, end: Vector3, radius: float) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.set_meta("can_perch", false)
	body.set_meta("surface_name", "人物")
	body.position = (start+end)*0.5
	var direction := (end-start).normalized()
	body.basis = Basis(Quaternion(Vector3.UP, direction))
	parent.add_child(body)
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = maxf(2*radius, start.distance_to(end)+radius*0.7)
	collision.shape = capsule
	body.add_child(collision)

func bed() -> void:
	var bed_root := Node3D.new()
	bed_root.name = "WoodBed"
	box(bed_root, "LeftRail", Vector3(-2.18, 1.09, 0), Vector3(0.23, 0.42, 6.65), "wood", 0.045, "床架")
	box(bed_root, "RightRail", Vector3(2.18, 1.09, 0), Vector3(0.23, 0.42, 6.65), "wood", 0.045, "床架")
	box(bed_root, "FootRail", Vector3(0, 1.07, 3.31), Vector3(4.6, 0.46, 0.20), "wood", 0.05, "床架")
	box(bed_root, "SlatBase", Vector3(0, 1.21, 0), Vector3(4.4, 0.16, 6.48), "wood_dark", 0.02, "床架")
	for x in [-1.92, 1.92]:
		for z in [-2.98, 2.98]: box(bed_root, "BedLeg", Vector3(x, 0.56, z), Vector3(0.32, 1.12, 0.32), "wood_dark", 0.04, "床脚")
	box(bed_root, "Headboard", Vector3(0, 1.92, -3.51), Vector3(4.72, 2.75, 0.26), "wood", 0.09, "床头板")
	for x in [-1.4, -0.7, 0.0, 0.7, 1.4]:
		box(bed_root, "HeadboardGrain", Vector3(x, 2.02, -3.371), Vector3(0.012, 2.35, 0.006), "wood_edge")
	box(bed_root, "HeadboardCap", Vector3(0, 3.29, -3.51), Vector3(4.81, 0.12, 0.33), "wood_edge", 0.03)
	box(bed_root, "Mattress", Vector3(0, 1.56, 0), Vector3(4.5, 0.56, 6.5), "sheet", 0.085, "床铺")
	box(bed_root, "MattressPiping", Vector3(0, 1.40, 0), Vector3(4.506, 0.025, 6.505), "hem", 0.012)
	var pillow := mesh_node(bed_root, "Pillow", cushion(Vector3(2.3, 0.42, 1.18)), Vector3(-0.10, 2.01, -2.15), "pillow")
	pillow.rotation.y = -0.06
	convex_collision(pillow,"枕头")
	# A smaller far pillow adds layered bedding without filling the exposed edge.
	var far_pillow := mesh_node(bed_root, "FarPillow", cushion(Vector3(1.30, 0.36, 1.02)), Vector3(1.25, 1.97, -2.16), "sheet")
	far_pillow.rotation.y = 0.1
	convex_collision(far_pillow,"枕头")
	quilt(bed_root)
	save_scene(bed_root, "res://scenes/art/bed.tscn")

func quilt(parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in 30:
		for ix in 28:
			var a := quilt_point(float(ix)/28, float(iz)/30)
			var b := quilt_point(float(ix+1)/28, float(iz)/30)
			var c := quilt_point(float(ix+1)/28, float(iz+1)/30)
			var d := quilt_point(float(ix)/28, float(iz+1)/30)
			quad(st, a, b, c, d)
			quad(st, d-Vector3(0,0.075,0), c-Vector3(0,0.075,0), b-Vector3(0,0.075,0), a-Vector3(0,0.075,0))
	for i in 28:
		for z in [0.0, 1.0]:
			var a := quilt_point(float(i)/28,z)
			var b := quilt_point(float(i+1)/28,z)
			quad(st,a,a-Vector3(0,0.075,0),b-Vector3(0,0.075,0),b)
	for i in 30:
		for x in [0.0, 1.0]:
			var a := quilt_point(x,float(i)/30)
			var b := quilt_point(x,float(i+1)/30)
			quad(st,a,b,b-Vector3(0,0.075,0),a-Vector3(0,0.075,0))
	st.generate_normals()
	var mesh := st.commit()
	var fabric := mesh_node(parent, "Duvet", mesh, Vector3.ZERO, "quilt")
	fabric.material_override = mats["quilt"].duplicate()
	fabric.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	var body := StaticBody3D.new()
	body.name = "DuvetSurface"
	body.set_meta("surface_name", "被子")
	parent.add_child(body)
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	# A rolled-over top hem follows the same curved cover.
	var hem := SurfaceTool.new()
	hem.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 28:
		var a := quilt_point(float(i)/28, 0.0) + Vector3(0,0.035,0)
		var b := quilt_point(float(i+1)/28, 0.0) + Vector3(0,0.035,0)
		var c := quilt_point(float(i+1)/28, 0.065) + Vector3(0,0.06,0)
		var d := quilt_point(float(i)/28, 0.065) + Vector3(0,0.06,0)
		quad(hem,a,b,c,d)
	hem.generate_normals()
	mesh_node(parent, "FoldedHem", hem.commit(), Vector3.ZERO, "hem")
	for side in [0.07, 0.93]:
		for i in 20:
			var a := quilt_point(side,float(i)/20) + Vector3(0,0.008,0)
			var b := quilt_point(side,float(i+1)/20) + Vector3(0,0.008,0)
			line_mesh(parent, "DuvetStitch", a, b, 0.009, "hem")

func quilt_point(u: float, v: float) -> Vector3:
	var x := lerpf(-1.68,1.68,u)
	var z := lerpf(-0.36,3.24,v)
	var loft := 0.40 * exp(-pow(x/1.0,4)) * (0.88+0.12*cos(v*PI))
	var folds := 0.045*sin(x*6.2+v*4.7)+0.026*sin(x*3.3-v*8.0)
	var drape := 0.27*pow(absf(x)/1.68,6) + 0.30*pow(v,12)
	return Vector3(x,2.10+loft+folds-drape,z)

func bedside() -> void:
	var n := Node3D.new()
	n.name = "Bedside"
	box(n,"Cabinet",Vector3(0,0.95,0),Vector3(1.7,1.55,1.45),"wood",0.06,"床头柜")
	box(n,"Top",Vector3(0,1.78,0),Vector3(1.85,0.16,1.58),"wood_edge",0.04,"床头柜")
	for y in [0.57,1.22]:
		box(n,"Drawer",Vector3(0,y,0.739),Vector3(1.51,0.57,0.06),"wood",0.025)
		line_mesh(n,"DrawerPull",Vector3(-0.20,y,0.80),Vector3(0.20,y,0.80),0.025,"metal")
	for x in [-0.60,0.60]:
		for z in [-0.48,0.48]: box(n,"Leg",Vector3(x,0.16,z),Vector3(0.15,0.32,0.15),"wood_dark",0.018)
	cylinder(n,"LampBase",Vector3(0.30,1.91,-0.24),0.30,0.30,0.10,"metal")
	cylinder(n,"LampStem",Vector3(0.30,2.35,-0.24),0.032,0.032,0.86,"metal")
	cylinder(n,"Shade",Vector3(0.30,2.97,-0.24),0.36,0.59,0.76,"lamp",48)
	cylinder(n,"ShadeTopRim",Vector3(0.30,3.35,-0.24),0.365,0.365,0.025,"sheet")
	cylinder(n,"ShadeLowerRim",Vector3(0.30,2.59,-0.24),0.595,0.595,0.025,"sheet")
	var bulb := OmniLight3D.new()
	bulb.name = "WarmLamp"
	bulb.position = Vector3(0.30,2.72,-0.24)
	bulb.light_color = Color("ffd5a0")
	bulb.light_energy = 0.22
	bulb.omni_range = 8.0
	bulb.omni_attenuation = 1.0
	bulb.shadow_enabled = false
	bulb.shadow_bias = 0.08
	n.add_child(bulb)
	var pool := SpotLight3D.new()
	pool.name = "WarmTablePool"
	pool.position = Vector3(0.30,2.65,-0.24)
	pool.rotation_degrees.x = -90
	pool.light_color = Color("ffd09b")
	pool.light_energy = 0.48
	pool.spot_range = 4.0
	pool.spot_angle = 56
	n.add_child(pool)
	book(n,Vector3(-0.39,1.90,0.17),Vector3(0.61,0.11,0.82),"sage",-0.1)
	book(n,Vector3(-0.31,2.02,0.12),Vector3(0.53,0.10,0.73),"book",0.13)
	# Revolved open cup, with an actual lip, dark interior and curved handle.
	var cup := mesh_node(n,"Cup",lathe([Vector2(0.0,0.0),Vector2(0.145,0.0),Vector2(0.18,0.025),Vector2(0.19,0.32),Vector2(0.174,0.345),Vector2(0.15,0.32),Vector2(0.14,0.065),Vector2(0,0.065)],40),Vector3(-0.45,1.86,-0.47),"ceramic")
	var liquid := cylinder(n,"Tea",Vector3(-0.45,2.095,-0.47),0.146,0.146,0.004,"wood_dark")
	liquid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 14:
		var t0: float = lerpf(-PI*0.65,PI*0.65,float(i)/14)
		var t1: float = lerpf(-PI*0.65,PI*0.65,float(i+1)/14)
		line_mesh(n,"CupHandle", cup.position+Vector3(-0.18-0.10*cos(t0),0.18+0.13*sin(t0),0), cup.position+Vector3(-0.18-0.10*cos(t1),0.18+0.13*sin(t1),0),0.025,"ceramic")
	save_scene(n,"res://scenes/art/bedside.tscn")

func book(parent: Node3D, at: Vector3, size: Vector3, color: String, yaw: float) -> void:
	var node := Node3D.new()
	node.name = "Book"
	node.position = at
	node.rotation.y = yaw
	parent.add_child(node)
	box(node,"Pages",Vector3.ZERO,size-Vector3(0.025,0.025,0.035),"paper",0.009)
	for y in [-size.y/2,size.y/2]: box(node,"Cover",Vector3(0,y,0),Vector3(size.x,0.016,size.z),color,0.007)
	box(node,"Spine",Vector3(-size.x/2,0,0),Vector3(0.025,size.y,size.z),color,0.007)

func room(full: bool) -> void:
	var n := Node3D.new()
	n.name = "Bedroom"
	box(n,"Floor",Vector3(0,-0.30,0),Vector3(20.6,0.60,16.6),"wood_dark",0,"地面")
	box(n,"Ceiling",Vector3(0,9.3,0),Vector3(20.6,0.6,16.6),"trim",0,"天花板")
	box(n,"WallWest",Vector3(-10.3,4.5,0),Vector3(0.6,9,16.6),"wall",0,"西墙")
	box(n,"WallEast",Vector3(10.3,4.5,0),Vector3(0.6,9,16.6),"wall",0,"东墙")
	box(n,"WallNorth",Vector3(0,4.5,-8.3),Vector3(20.6,9,0.6),"wall",0,"北墙")
	box(n,"WallSouth",Vector3(0,4.5,8.3),Vector3(20.6,9,0.6),"wall",0,"南墙")
	var env := WorldEnvironment.new()
	env.name = "NightEnvironment"
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("2b344b")
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("b5c4de")
	settings.ambient_light_energy = 0.24
	settings.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.environment = settings
	n.add_child(env)
	var moon := DirectionalLight3D.new()
	moon.name = "CoolWindowKey"
	moon.rotation_degrees = Vector3(-34,-27,0)
	moon.light_color = Color("a6c5ed")
	moon.light_energy = 0.22
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 40
	n.add_child(moon)
	var bounce := OmniLight3D.new()
	bounce.name = "WarmBedBounce"
	bounce.position = Vector3(4.0,3.75,-4.45)
	bounce.light_color = Color("f2cda5")
	bounce.light_energy = 0.13
	bounce.omni_range = 3.8
	n.add_child(bounce)
	if full:
		floorboards(n)
		for side in [-1,1]:
			box(n,"SkirtingX",Vector3(0,0.15,side*7.965),Vector3(20,0.3,0.07),"trim",0.018,"踢脚线")
			box(n,"SkirtingZ",Vector3(side*9.965,0.15,0),Vector3(0.07,0.3,16),"trim",0.018,"踢脚线")
		box(n,"Rug",Vector3(-1.5,0.014,1.35),Vector3(7.3,0.028,6.5),"rug",0.014,"地毯")
		for side in [-1,1]:
			box(n,"RugBorder",Vector3(-1.5+side*3.35,0.030,1.35),Vector3(0.045,0.004,6.05),"sage")
			box(n,"RugBorder",Vector3(-1.5,0.031,1.35+side*2.99),Vector3(6.72,0.004,0.045),"sage")
		door(n)
		wardrobe(n)
	save_scene(n,"res://scenes/art/bedroom.tscn")

func floorboards(parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 25:
		var z := -8.0+row*0.64
		for col in 8:
			var x := -12.0+col*3.0+float(row%3)*1.0
			var left := maxf(x,-10.0)+0.006
			var right := minf(x+3.0,10.0)-0.006
			if right <= left: continue
			st.set_color(Color("96775e").lerp(Color("7d6454"),fmod(float(row*7+col*11),9)/9.0))
			quad(st,Vector3(left,0.001,z+0.006),Vector3(right,0.001,z+0.006),Vector3(right,0.001,z+0.634),Vector3(left,0.001,z+0.634))
	st.generate_normals()
	var floor_mat: StandardMaterial3D = mats["wood"].duplicate()
	floor_mat.albedo_color = Color.WHITE
	floor_mat.vertex_color_use_as_albedo = true
	mesh_node(parent,"OakFloorboards",st.commit(),Vector3.ZERO,"wood").material_override = floor_mat

func door(parent: Node3D) -> void:
	box(parent,"Door",Vector3(5.7,2.83,7.94),Vector3(2.65,5.66,0.12),"wood",0.045,"房门")
	for x in [4.28,7.12]: box(parent,"DoorJamb",Vector3(x,2.91,7.84),Vector3(0.20,5.82,0.28),"trim",0.025)
	box(parent,"Lintel",Vector3(5.7,5.82,7.84),Vector3(3.04,0.20,0.28),"trim",0.025)
	box(parent,"DoorInset",Vector3(5.7,3.2,7.865),Vector3(2.20,4.44,0.025),"wood_edge",0.04)
	line_mesh(parent,"DoorHandle",Vector3(6.45,2.6,7.73),Vector3(6.10,2.6,7.73),0.04,"metal")

func wardrobe(parent: Node3D) -> void:
	box(parent,"Wardrobe",Vector3(-7.95,3.15,5.8),Vector3(3.30,6.30,2.10),"wood_dark",0.07,"衣柜")
	for x in [-8.73,-7.17]:
		box(parent,"WardrobeDoor",Vector3(x,3.22,4.714),Vector3(1.48,5.89,0.14),"wood",0.05)
		line_mesh(parent,"WardrobePull",Vector3(x+(-0.55 if x>-8 else 0.55),2.85,4.59),Vector3(x+(-0.55 if x>-8 else 0.55),3.52,4.59),0.03,"metal")
	box(parent,"WardrobeCrown",Vector3(-7.95,6.35,5.8),Vector3(3.48,0.13,2.23),"wood_edge",0.025)

func window_corner() -> void:
	var n := Node3D.new()
	n.name = "WindowCorner"
	# Local origin stays at the former curtain center (-4.6,5,-7.36).
	var night: StandardMaterial3D = mats["night"].duplicate()
	night.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	box(n,"NightGlass",Vector3(0,0,-0.49),Vector3(5.80,6.40,0.03),"night",0,"玻璃").material_override = night
	for x in [-2.94,2.94]: box(n,"OuterFrame",Vector3(x,0,-0.34),Vector3(0.22,6.75,0.32),"trim",0.025,"窗框")
	for y in [-3.30,3.30]: box(n,"OuterFrame",Vector3(0,y,-0.34),Vector3(6.10,0.22,0.32),"trim",0.025,"窗框")
	for x in [-1.52,1.52]:
		box(n,"Mullion",Vector3(x,0,-0.27),Vector3(0.09,6.45,0.13),"wood_edge",0.01,"窗框")
	box(n,"Transom",Vector3(0,0.45,-0.27),Vector3(5.8,0.095,0.13),"wood_edge",0.01,"窗框")
	box(n,"WindowSill",Vector3(0,-3.39,-0.12),Vector3(6.38,0.23,0.94),"trim",0.04,"窗台")
	line_mesh(n,"CurtainRod",Vector3(-3.47,3.53,0.19),Vector3(3.47,3.53,0.19),0.055,"metal")
	# Eight broad folds; analytic surface and collision use the exact same vertices.
	for side in [-1,1]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 44:
			var x0: float = side*(0.82+float(i)/44*2.04)
			var x1: float = side*(0.82+float(i+1)/44*2.04)
			var a := curtain_point(x0,-3.29)
			var b := curtain_point(x1,-3.29)
			var c := curtain_point(x1,3.30)
			var d := curtain_point(x0,3.30)
			if side > 0: quad(st,d,c,b,a)
			else: quad(st,a,b,c,d)
		st.generate_normals()
		var mesh := st.commit()
		var fabric := mesh_node(n,"CurtainPanel",mesh,Vector3.ZERO,"quilt")
		var mat: StandardMaterial3D = mats["quilt"].duplicate()
		mat.albedo_color = Color("62788b")
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		fabric.material_override = mat
		var body := StaticBody3D.new()
		body.name = "Curtain"
		body.set_meta("surface_name","窗帘")
		n.add_child(body)
		var collision := CollisionShape3D.new()
		collision.shape = mesh.create_trimesh_shape()
		collision.shape.backface_collision = true
		body.add_child(collision)
		for i in 8:
			var x: float = side*(0.88+float(i)/7*1.94)
			cylinder(n,"CurtainTab",Vector3(x,3.36,curtain_point(x,0).z),0.022,0.022,0.25,"hem",10)
		for i in 32:
			var a := curtain_point(side*(0.82+float(i)/32*2.04),-3.20)
			var b := curtain_point(side*(0.82+float(i+1)/32*2.04),-3.20)
			line_mesh(n,"CurtainHem",a,b,0.009,"hem")
	# Sparse simplified skyline, moon and stars on an opaque night pane.
	var moon_mat := StandardMaterial3D.new()
	moon_mat.albedo_color = Color("bbcad7")
	moon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var sphere := SphereMesh.new()
	sphere.radius = 0.24
	sphere.height = 0.48
	mesh_node(n,"Moon",sphere,Vector3(0.32,2.21,-0.44),"trim").material_override = moon_mat
	for i in 7:
		var star := SphereMesh.new()
		star.radius = 0.012
		star.height = 0.024
		mesh_node(n,"Star",star,Vector3(-0.65+fmod(i*0.378,1.3),0.8+fmod(i*0.73,1.9),-0.435),"trim").material_override = moon_mat
	var fill := OmniLight3D.new()
	fill.name = "WindowBounce"
	fill.position = Vector3(0,-0.2,1.2)
	fill.light_color = Color("8eb5e4")
	fill.light_energy = 0.16
	fill.omni_range = 9.5
	n.add_child(fill)
	save_scene(n,"res://scenes/art/window_corner.tscn")

func curtain_point(x: float, y: float) -> Vector3:
	return Vector3(x,y,0.08+0.15*cos((absf(x)-0.82)/2.04*TAU*4.0))

func box(parent: Node3D, label: String, at: Vector3, dimensions: Vector3, material: String, bevel := 0.0, surface := "") -> MeshInstance3D:
	var anchor: Node3D = parent
	if not surface.is_empty():
		var body := StaticBody3D.new()
		body.name = label
		body.position = at
		body.set_meta("surface_name",surface)
		parent.add_child(body)
		var shape := BoxShape3D.new()
		shape.size = dimensions
		var collision := CollisionShape3D.new()
		collision.shape = shape
		body.add_child(collision)
		anchor = body
	var mesh: Mesh
	if bevel > 0:
		mesh = rounded_box(dimensions,bevel)
	else:
		var primitive := BoxMesh.new()
		primitive.size = dimensions
		mesh = primitive
	var result := mesh_node(anchor,label+"Mesh",mesh,at if anchor == parent else Vector3.ZERO,material)
	if label.begins_with("Wall") or label == "Ceiling": result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return result

func mesh_node(parent: Node3D, label: String, mesh: Mesh, at: Vector3, material: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.position = at
	node.material_override = mats[material]
	parent.add_child(node)
	return node

func convex_collision(mesh: MeshInstance3D, surface: String) -> void:
	var body := StaticBody3D.new()
	body.name = "ContactSurface"
	body.set_meta("surface_name",surface)
	mesh.add_child(body)
	var collision := CollisionShape3D.new()
	collision.shape = mesh.mesh.create_convex_shape(true, true)
	body.add_child(collision)

func cylinder(parent: Node3D, label: String, at: Vector3, top: float, bottom: float, height: float, material: String, segments := 24) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = segments
	return mesh_node(parent,label,mesh,at,material)

func line_mesh(parent: Node3D, label: String, start: Vector3, end: Vector3, radius: float, material: String) -> void:
	var line := cylinder(parent,label,(start+end)*0.5,radius,radius,start.distance_to(end),material,10)
	line.basis = Basis(Quaternion(Vector3.UP,(end-start).normalized()))

func rounded_box(dimensions: Vector3, radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := dimensions*0.5
	var inner := half-Vector3.ONE*radius
	for axis in 3:
		for side in [-1,1]:
			var u := (axis+1)%3
			var v := (axis+2)%3
			var us := [-half[u],-inner[u],inner[u],half[u]]
			var vs := [-half[v],-inner[v],inner[v],half[v]]
			for i in 3:
				for j in 3:
					var coords := [Vector2(us[i],vs[j]),Vector2(us[i+1],vs[j]),Vector2(us[i+1],vs[j+1]),Vector2(us[i],vs[j+1])]
					for corner in ([0,2,1,0,3,2] if side > 0 else [0,1,2,0,2,3]):
						var p := Vector3.ZERO
						p[axis] = side*half[axis]
						p[u] = coords[corner].x
						p[v] = coords[corner].y
						var nearest := p.clamp(-inner,inner)
						var normal := (p-nearest).normalized()
						st.set_normal(normal)
						st.add_vertex(nearest+normal*radius)
	return st.commit()

func cushion(dimensions: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 20:
		for j in 40:
			var points: Array[Vector3] = []
			for uv in [Vector2(i,j),Vector2(i,j+1),Vector2(i+1,j+1),Vector2(i+1,j)]:
				var latitude: float = uv.x/20*PI
				var longitude: float = uv.y/40*TAU
				var p := Vector3(sin(latitude)*cos(longitude),cos(latitude),sin(latitude)*sin(longitude))
				p = Vector3(signf(p.x)*pow(absf(p.x),0.48),signf(p.y)*pow(absf(p.y),0.62),signf(p.z)*pow(absf(p.z),0.48))
				points.append(p*dimensions*0.5)
			quad(st,points[0],points[3],points[2],points[1])
	st.generate_normals()
	return st.commit()

func lathe(profile: Array[Vector2], segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segments:
		var a := float(i)/segments*TAU
		var b := float(i+1)/segments*TAU
		for j in profile.size()-1:
			quad(st,Vector3(cos(a)*profile[j].x,profile[j].y,sin(a)*profile[j].x),Vector3(cos(b)*profile[j].x,profile[j].y,sin(b)*profile[j].x),Vector3(cos(b)*profile[j+1].x,profile[j+1].y,sin(b)*profile[j+1].x),Vector3(cos(a)*profile[j+1].x,profile[j+1].y,sin(a)*profile[j+1].x))
	st.generate_normals()
	return st.commit()

func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for point in [a,b,c,a,c,d]: st.add_vertex(point)
