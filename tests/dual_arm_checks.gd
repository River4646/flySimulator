extends SceneTree
## Actual rendered skin, collision and attached-contact inspection at fixed action frames.
var room: Node3D
var human: Node3D
var player: CharacterBody3D
var mission: Node
var skin: StaticBody3D
var failures := 0
var checks := 0
var output := "res://docs/evidence/003A-20261121/poses"
var visual := false
var records: Array = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-dir="): output = arg.trim_prefix("--output-dir=")
	visual = "--visual" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	room = load("res://scenes/main.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	human = room.get_node("HumanAlert")
	player = room.get_node("Mosquito")
	mission = room.get_node("Mission")
	skin = room.get_node("SleepingPerson/Forearm")
	await ticks(3)
	human.enabled = false
	mission.start_run()
	room.get_node("OrbitCamera").set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.global_position = skin.to_global(skin.patch_center)+skin.patch_normal*0.065
	Input.action_press("perch")
	await ticks(35)
	Input.action_release("perch")
	check("real E attachment fixture",player.is_sampling_attached())
	var binding: Dictionary = player._rest_contact.duplicate(true)
	var old_faces: PackedVector3Array = skin.current_faces.duplicate()
	var old_target: Vector3 = human.forearm_target.global_position
	mission.toggle_pause()
	room.get_node("HUD").hide() # Inspection images keep the paused pose unobscured.
	human.strike_binding = binding.duplicate(true)
	var min_contact_clearance := INF
	var min_bed_clearance := INF
	var max_follow_error := 0.0
	var max_rig_error := 0.0
	var min_separation := INF
	var max_wrist_bend := 0.0
	var max_hand_edge_ratio := 1.0
	var max_core_edge_ratio := 1.0
	var max_core_edge_error := 0.0
	var rest_hand: Dictionary = skin.skin_reader.sample(human.hand_faces)
	var core_vertices := {}
	for vertex in rest_hand:
		var non_hand_weight := 0.0
		for influence in skin.skin_reader.stride:
			var offset: int = vertex*skin.skin_reader.stride+influence
			var bone_name: String = human.skeleton.get_bone_name(skin.skin_reader.bind_bones[skin.skin_reader.bones[offset]])
			if not (bone_name.begins_with("Left") and ("Hand" in bone_name or "Index" in bone_name or "Middle" in bone_name or "Ring" in bone_name or "Little" in bone_name or "Thumb" in bone_name)): non_hand_weight += skin.skin_reader.weights[offset]
		if non_hand_weight<0.00001: core_vertices[vertex] = true
	var near_ids := near_arm_triangles()
	var intersections := 0
	for frame in 161:
		if frame <= 57:
			human.state = human.State.WINDUP
			human.seconds_left = human.WINDUP_SECONDS-frame/60.0
		elif frame <= 71:
			human.state = human.State.SWING
			human.seconds_left = maxf(0,human.SWING_SECONDS-(frame-57)/60.0)
		else:
			human.state = human.State.RECOVERY
			human.recovery_strength = 1
			human.seconds_left = maxf(0,human.RECOVERY_SECONDS-(frame-71)/60.0)
		human.step_animation(0)
		if frame>71: human.mark.hide() # Runtime resolves impact/hides it at swing end.
		var anchor: Dictionary = skin.contact_pose(binding)
		var live: Dictionary = skin.rig_contact_pose(binding)
		max_follow_error = maxf(max_follow_error,player.global_position.distance_to(anchor.point+anchor.normal*(player.body_radius+player.perch_clearance)))
		max_rig_error = maxf(max_rig_error,anchor.point.distance_to(live.point))
		var points: Dictionary = skin.skin_reader.sample(human.hand_faces)
		max_wrist_bend = maxf(max_wrist_bend,rad_to_deg(human.world_bone(human.arm_bones[1]).basis.y.angle_to(human.world_bone(human.arm_bones[2]).basis.y)))
		for tri in human.hand_faces.size()/3:
			for edge in 3:
				var a: int = human.hand_faces[tri*3+edge]
				var b: int = human.hand_faces[tri*3+(edge+1)%3]
				var rest_length: float = rest_hand[a].distance_to(rest_hand[b])
				if rest_length>0.001:
					var ratio: float = points[a].distance_to(points[b])/rest_length
					max_hand_edge_ratio = maxf(max_hand_edge_ratio,ratio)
					if core_vertices.has(a) and core_vertices.has(b):
						max_core_edge_ratio = maxf(max_core_edge_ratio,ratio)
						max_core_edge_error = maxf(max_core_edge_error,absf(points[a].distance_to(points[b])-rest_length))
		var intersect_count := mesh_intersections(points,human.hand_faces,skin.skin_reader.sample(near_ids),near_ids)
		intersections += intersect_count
		var bed := INF
		var plane := INF
		for v in points:
			bed = minf(bed,points[v].y-1.84)
			plane = minf(plane,(points[v]-anchor.point).dot(anchor.normal))
		min_bed_clearance = minf(min_bed_clearance,bed)
		if frame>=36 and frame<=96: min_contact_clearance = minf(min_contact_clearance,plane)
		if frame==84: min_separation = plane
		var record := {"frame":frame,"state":human.state,"time":human.seconds_left,"lift":human.sample_lift,"skin":str(anchor.point),"normal":str(anchor.normal),"palm_plane_clearance_m":plane,"bed_clearance_m":bed,"mesh_intersections":intersect_count,"binding":str(human.strike_binding)}
		records.append(record)
		if frame in [0,18,36,57,71,84,106,160]:
			await shots("%03d" % frame)
	check("attached mosquito follows exact skin face/barycentric point",max_follow_error<0.0001)
	check("collision surface agrees with current rendered skeleton",max_rig_error<0.0001)
	check("all palm/finger vertices remain outside skin during approach/contact/separation",min_contact_clearance>=0.010)
	check("all palm/finger vertices remain above bed",min_bed_clearance>0)
	check("palm/finger triangles never intersect sampled arm, hand or sleeve",intersections==0)
	# The short, blended wrist seam flexes. Inspect the rigid palm/fingers apart
	# from that seam, and separately bound the anatomical wrist bend.
	check("wrist stays within 60 degrees and rigid palm/finger edges retain shape within 1mm",max_wrist_bend<=60 and max_core_edge_error<=0.001)
	check("hands separate before sampled forearm lowers",min_separation>0.12)
	check("both arms/collision/target return to exact rest",human.world_bone(human.arm_bones[2]).is_equal_approx(human.rest_frames[2]) and human.world_bone(human.sample_bones[2]).is_equal_approx(human.sample_rest_frames[2]) and same_faces(old_faces,skin.current_faces) and old_target.distance_to(human.forearm_target.global_position)<0.001)
	# Take off halfway through lift: use actual input after pose update, with samples retained.
	human.state = human.State.WINDUP
	human.seconds_left = human.WINDUP_SECONDS*0.35
	human.step_animation(0)
	var before_normal: Vector3 = player.surface_normal
	var before_samples: float = mission.carried
	var before_position: Vector3 = player.global_position
	mission.toggle_pause()
	Input.action_press("ascend")
	await ticks(1)
	Input.action_release("ascend")
	check("Space leaves moving skin along current normal and retains samples",not player.resting and player.velocity.normalized().dot(before_normal)>0.98 and (player.global_position-before_position).dot(before_normal)>0 and mission.carried==before_samples)
	mission.restart_run()
	check("R-equivalent reset restores both arms and clears skin binding",human.world_bone(human.arm_bones[2]).is_equal_approx(human.rest_frames[2]) and human.world_bone(human.sample_bones[2]).is_equal_approx(human.sample_rest_frames[2]) and player._rest_contact.is_empty() and same_faces(old_faces,skin.current_faces))
	var patch_clearance := INF
	var max_contact_distance := 0.0
	for face in skin.marked_faces:
		human.strike_binding = {"face":face,"bary":Vector3.ONE/3.0}
		human.pose_sample_arm(1)
		human.update_strike_point()
		human.position_palm(human.strike_point,1,true)
		patch_clearance = minf(patch_clearance,human.palm_clearance)
		max_contact_distance = maxf(max_contact_distance,human.closest_hand_point(human.strike_point).distance_to(human.strike_point))
	check("all marked skin triangles have a reachable outside palm contact",patch_clearance>=0.010 and max_contact_distance<0.08)
	print("PATCH_COVERAGE faces=",skin.marked_faces.size()," min_clearance=",patch_clearance," max_contact_distance=",max_contact_distance)
	human.reset_alert()
	var result := {"checks":checks,"failures":failures,"max_follow_error":max_follow_error,"max_rig_error":max_rig_error,"min_contact_clearance_m":min_contact_clearance,"min_bed_clearance_m":min_bed_clearance,"mesh_intersections":intersections,"max_wrist_bend_degrees":max_wrist_bend,"max_including_blended_wrist_edge_stretch_ratio":max_hand_edge_ratio,"max_rigid_palm_finger_edge_stretch_ratio":max_core_edge_ratio,"max_rigid_palm_finger_edge_error_m":max_core_edge_error,"patch_min_clearance_m":patch_clearance,"patch_max_contact_distance_m":max_contact_distance,"frames":records}
	FileAccess.open(output.path_join("dual-arm-checks.json"),FileAccess.WRITE).store_string(JSON.stringify(result,"\t"))
	print("DUAL_ARM_CHECKS ",checks," failures=",failures," clearance=",min_contact_clearance," bed=",min_bed_clearance)
	print("WRIST bend_degrees=",max_wrist_bend," rigid_hand_edge_error_m=",max_core_edge_error," including_blended_wrist_seam=",max_hand_edge_ratio)
	quit(1 if failures else 0)

func shots(label: String) -> void:
	if not visual: return
	var orbit: Node3D = room.get_node("OrbitCamera")
	orbit._update_pose()
	orbit.camera.current = true
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(label+"-play.png"))
	var camera := Camera3D.new()
	camera.near = 0.02
	camera.fov = 50
	room.add_child(camera)
	camera.global_position = Vector3(2.05,3.30,-2.20)
	camera.look_at(Vector3(3.85,2.50,-3.95))
	camera.current = true
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(label+"-side.png"))
	camera.global_position = Vector3(5.8,3.05,-2.9)
	camera.look_at(Vector3(3.75,2.6,-3.8))
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(output.path_join(label+"-edge.png"))
	camera.queue_free()
	orbit.camera.current = true

func same_faces(a: PackedVector3Array,b: PackedVector3Array) -> bool:
	if a.size()!=b.size(): return false
	for i in a.size():
		if a[i].distance_to(b[i])>0.00001: return false
	return true

func near_arm_triangles() -> PackedInt32Array:
	var reader: RefCounted = skin.skin_reader
	var selected := {}
	for vertex in reader.vertices.size():
		var weight := 0.0
		for influence in reader.stride:
			var offset: int = vertex*reader.stride+influence
			var name: String = reader.skeleton.get_bone_name(reader.bind_bones[reader.bones[offset]])
			if name.begins_with("Right") and ("Arm" in name or "Hand" in name or "Index" in name or "Middle" in name or "Ring" in name or "Little" in name or "Thumb" in name): weight += reader.weights[offset]
		if weight>0.45: selected[vertex] = true
	var ids := PackedInt32Array()
	for i in reader.triangles.size()/3:
		var a: int = reader.triangles[i*3]
		var b: int = reader.triangles[i*3+1]
		var c: int = reader.triangles[i*3+2]
		if selected.has(a) and selected.has(b) and selected.has(c): ids.append_array([a,b,c])
	return ids

func mesh_intersections(a: Dictionary,ai: PackedInt32Array,b: Dictionary,bi: PackedInt32Array) -> int:
	var boxes: Array[AABB] = []
	for i in bi.size()/3:
		boxes.append(AABB(b[bi[i*3]],Vector3.ZERO).expand(b[bi[i*3+1]]).expand(b[bi[i*3+2]]).grow(0.000001))
	var count := 0
	for i in ai.size()/3:
		var av := [a[ai[i*3]],a[ai[i*3+1]],a[ai[i*3+2]]]
		var box := AABB(av[0],Vector3.ZERO).expand(av[1]).expand(av[2])
		for j in boxes.size():
			if not box.intersects(boxes[j]): continue
			var bv := [b[bi[j*3]],b[bi[j*3+1]],b[bi[j*3+2]]]
			for edge in 3:
				if Geometry3D.segment_intersects_triangle(av[edge],av[(edge+1)%3],bv[0],bv[1],bv[2])!=null or Geometry3D.segment_intersects_triangle(bv[edge],bv[(edge+1)%3],av[0],av[1],av[2])!=null:
					count += 1
					break
	return count

func ticks(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func check(title: String,passed: bool) -> void:
	checks += 1
	failures += int(not passed)
	print(("PASS " if passed else "FAIL ")+title)

