extends SceneTree
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var room: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(room)
	var h: Node3D = room.get_node("HumanAlert")
	var s: Skeleton3D = h.skeleton
	for name in ["LeftUpperArm","LeftLowerArm","LeftHand","LeftIndexProximal","LeftMiddleProximal","LeftThumbMetacarpal"]:
		var bone := s.find_bone(name)
		if bone>=0: print(name," pose_scale=",s.get_bone_pose_scale(bone)," worldscale=",s.get_bone_global_pose(bone).basis.get_scale()," basis=",s.get_bone_global_pose(bone).basis)
	quit()
