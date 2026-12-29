extends SceneTree

func _initialize() -> void:
	var avatar: Node3D = load("res://assets/charactor/m1.vrm").instantiate()
	root.add_child(avatar)
	var info: Array = []
	for node in avatar.find_children("*", "", true, false):
		if node is Skeleton3D:
			for i in node.get_bone_count():
				info.append({"bone": node.get_bone_name(i), "index": i, "rest": str(node.get_bone_global_rest(i)), "pose": str(node.get_bone_global_pose(i))})
		elif node is MeshInstance3D:
			var shapes: Array = []
			for i in node.mesh.get_blend_shape_count(): shapes.append(node.mesh.get_blend_shape_name(i))
			var materials: Array = []
			for i in node.mesh.get_surface_count():
				var mat: Material = node.get_active_material(i)
				var values := {}
				if mat is ShaderMaterial:
					for param in ["_Color", "_ShadeColor", "_EmissionColor", "_EmissionMultiplier", "_IndirectLightIntensity", "_LightColorAttenuation", "_ShadeShift", "_ShadeToony", "_MainTex", "_ShadeTexture", "_EmissionMap"]: values[param] = str(mat.get_shader_parameter(param))
					for param in ["_MainTex", "_ShadeTexture", "_EmissionMap"]:
						var tex: Texture2D = mat.get_shader_parameter(param)
						if tex: tex.get_image().save_png("res://docs/evidence/001C-20261108/"+node.name+param+".png")
				materials.append({"name": mat.resource_name, "class": mat.get_class(), "shader": mat.shader.resource_path if mat is ShaderMaterial else "", "parameters": values})
			info.append({"mesh": str(avatar.get_path_to(node)), "aabb": str(node.get_aabb()), "shapes": shapes, "materials": materials})
	FileAccess.open("res://docs/evidence/001C-20261108/import-inspection.json", FileAccess.WRITE).store_string(JSON.stringify(info, "\t"))
	avatar.queue_free()
	quit()
