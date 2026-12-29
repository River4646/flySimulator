extends SceneTree
## Author once from posed skin, without changing source VRM or room art.
func _initialize() -> void:
	call_deferred("build")

func build() -> void:
	var person: Node3D = load("res://scenes/sleeping_person.tscn").instantiate()
	root.add_child(person)
	await process_frame
	var skeleton: Skeleton3D = person.get_node("M1SleepingPose/GeneralSkeleton")
	skeleton.force_update_all_bone_transforms()
	var body: MeshInstance3D = skeleton.get_node("Body")
	var arrays := body.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var stride: int = bones.size()/vertices.size()
	var transforms: Array[Transform3D] = []
	for bind in body.skin.get_bind_count():
		var bone := skeleton.find_bone(body.skin.get_bind_name(bind))
		if bone < 0: bone = body.skin.get_bind_bone(bind)
		transforms.append(skeleton.get_bone_global_pose(bone)*body.skin.get_bind_pose(bind))
	var posed := PackedVector3Array()
	for index in vertices.size():
		var point := Vector3.ZERO
		for influence in stride:
			var offset := index*stride+influence
			if weights[offset] > 0: point += (transforms[bones[offset]]*vertices[index])*weights[offset]
		posed.append(person.to_local(skeleton.global_transform*point))
	var elbow: Vector3 = person.to_local(skeleton.global_transform*skeleton.get_bone_global_pose(skeleton.find_bone("RightLowerArm")).origin)
	var wrist: Vector3 = person.to_local(skeleton.global_transform*skeleton.get_bone_global_pose(skeleton.find_bone("RightHand")).origin)
	var axis := (wrist-elbow).normalized()
	var length := wrist.distance_to(elbow)
	var faces := PackedVector3Array()
	for triangle in indices.size()/3:
		var a := posed[indices[triangle*3]]
		var b := posed[indices[triangle*3+1]]
		var c := posed[indices[triangle*3+2]]
		var center := (a+b+c)/3.0
		var along := (center-elbow).dot(axis)
		if along < -0.005 or along > length+0.005: continue
		if (center-elbow-axis*along).length() > 0.18: continue
		faces.append_array([a,b,c])
	assert(faces.size() > 60)
	var arm_center := elbow.lerp(wrist,0.62)
	var start := arm_center+Vector3(-0.30,0.26,0)
	var end := arm_center
	var closest := INF
	var patch := Vector3.ZERO
	var normal := Vector3.UP
	for triangle in faces.size()/3:
		var a := faces[triangle*3]
		var b := faces[triangle*3+1]
		var c := faces[triangle*3+2]
		var hit: Variant = Geometry3D.segment_intersects_triangle(start,end,a,b,c)
		if hit != null and start.distance_to(hit) < closest:
			closest = start.distance_to(hit)
			patch = hit
			normal = (c-a).cross(b-a).normalized()
	assert(closest < 0.4 and patch.distance_to(arm_center) > 0.04)
	if normal.dot(start-patch)<0: normal = -normal
	var surface: StaticBody3D = person.get_node("Forearm")
	surface.transform = Transform3D.IDENTITY
	surface.set_script(load("res://scripts/sampling_surface.gd"))
	surface.patch_center = patch
	surface.patch_normal = normal
	surface.arm_axis = axis
	surface.set_meta("can_perch",true)
	surface.set_meta("surface_name","前臂采样区")
	for child in surface.get_children():
		surface.remove_child(child)
		child.queue_free()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	DirAccess.make_dir_recursive_absolute("res://assets/gameplay")
	ResourceSaver.save(shape,"res://assets/gameplay/forearm_skin.tres")
	var collision := CollisionShape3D.new()
	collision.name = "PosedSkinCollision"
	collision.shape = shape
	surface.add_child(collision)
	collision.owner = person
	person.get_node("ForearmTarget").position = patch
	var marker := SurfaceTool.new()
	marker.begin(Mesh.PRIMITIVE_TRIANGLES)
	var marked := 0
	for triangle in faces.size()/3:
		var a := faces[triangle*3]
		var b := faces[triangle*3+1]
		var c := faces[triangle*3+2]
		var face_normal := (c-a).cross(b-a).normalized()
		if surface.accepts_sample_hit((a+b+c)/3.0,face_normal):
			for point in [a,b,c]: marker.add_vertex(point+face_normal*0.0013)
			marked += 1
	assert(marked > 0)
	marker.generate_normals()
	var visual := MeshInstance3D.new()
	visual.name = "SamplingSkinTint"
	visual.mesh = marker.commit()
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.27,0.72,0.65,0.32)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = Color(0.08,0.21,0.17)
	material.roughness = 1
	visual.material_override = material
	surface.add_child(visual)
	visual.owner = person
	var packed := PackedScene.new()
	assert(packed.pack(person)==OK)
	assert(ResourceSaver.save(packed,"res://scenes/sleeping_person.tscn")==OK)
	var record := {"source":"posed m1_sleeping.scn Body skin, GPU-equivalent bone*bind matrices", "triangles":faces.size()/3,"marked_triangles":marked,"elbow_local":elbow,"wrist_local":wrist,"patch_local":patch,"normal_local":normal,"patch_world_at_main":patch+Vector3(4.2,1.84,-4.7)}
	FileAccess.open("res://docs/evidence/002-20261110/skin-authoring.json",FileAccess.WRITE).store_string(JSON.stringify(record,"\t"))
	print("SAMPLING_SKIN ",JSON.stringify(record))
	person.queue_free()
	quit()
