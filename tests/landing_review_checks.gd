extends SceneTree
## Run the same real input sequence against the 004 checkpoint and this edition.
var room: Node3D
var p: CharacterBody3D
var mission: Node
var records: Array = []
var failures := 0
var baseline := false
var output := "res://docs/evidence/review-20261121/landing.json"

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	baseline = "--baseline" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): output = arg.trim_prefix("--output=")
	room = load("res://scenes/main.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	p = room.get_node("Mosquito")
	mission = room.get_node("Mission")
	mission.human.enabled = false
	var measures := {}
	for action in ["forward","ascend","bank_right"]:
		for hold_e in [false,true]:
			var origin := Vector3(2.30,2.27,-3.45)
			start_at(origin)
			var heading: float = p.heading
			if hold_e: Input.action_press("perch")
			Input.action_press(action)
			await ticks(4)
			Input.action_release(action)
			await ticks(60)
			if hold_e: Input.action_release("perch")
			var distance: float = p.global_position.distance_to(origin)
			var turn: float = absf(wrapf(p.heading-heading,-PI,PI))
			var key := "%s_held_e_%s" % [action,hold_e]
			measures[key] = distance
			measures[key+"_turn"] = rad_to_deg(turn)
			records.append({"case":key,"moved_m":distance,"turn_degrees":rad_to_deg(turn),"stamina":p.stamina,"attached":p.resting})
			if not baseline: check(key+" stays in the air and consumes stamina",not p.resting and p.stamina<100)
	if not baseline:
		check("short W with E moves much less than cruise",measures.forward_held_e_true<0.026 and measures.forward_held_e_true>0.003 and measures.forward_held_e_true < measures.forward_held_e_false*0.25)
		check("short Space with E moves much less than cruise",measures.ascend_held_e_true<0.017 and measures.ascend_held_e_true>0.002 and measures.ascend_held_e_true < measures.ascend_held_e_false*0.35)
		check("short D with E banks and turns more gently",measures.bank_right_held_e_true_turn>0.1 and measures.bank_right_held_e_true_turn<measures.bank_right_held_e_false_turn*0.7)
	var skin: StaticBody3D = room.get_node("SleepingPerson/Forearm")
	records.append({"case":"sampling_tint","eligible_triangles":skin.marked_faces.size()})
	if not baseline: check("visible patch expands beyond 70 faces",skin.marked_faces.size()>=90)
	var fixtures := {
		"床铺":Vector3(2.32,1.965,-3.45),
		"东墙":Vector3(9.875,4.0,0.0),
		"前臂采样区":skin.to_global(skin.patch_center)+skin.patch_normal*0.125,
	}
	for label in fixtures:
		start_at(fixtures[label])
		p.stamina = 60
		Input.action_press("perch")
		await ticks(8)
		check(label+" no recovery before attachment",not p.resting and p.stamina<60)
		await ticks(30)
		Input.action_release("perch")
		records.append({"case":label+"_125mm","attached":p.resting,"sampled":mission.carried,"stamina":p.stamina})
		if baseline: check(label+" old reach does not catch at 125mm",not p.resting)
		else:
			check(label+" attaches from 125mm and restores stamina",p.resting and p.surface_name==label and p.stamina>60)
			check(label+" samples only on real forearm",(mission.carried>0)==(label=="前臂采样区"))
	if not baseline:
		await enlarged_edge(skin)
		await furniture()
	var file := FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify({"baseline":baseline,"failures":failures,"records":records},"\t"))
	print("LANDING_REVIEW failures=",failures)
	quit(1 if failures else 0)

func enlarged_edge(skin: StaticBody3D) -> void:
	var recovered := false
	var extent := 0.0
	for face in skin.marked_faces:
		var pose: Dictionary = skin.contact_pose({"face":face,"bary":Vector3.ONE/3.0})
		var along: float = absf((skin.to_local(pose.point)-skin.patch_center).dot(skin.arm_axis))
		if along<=0.225: continue
		start_at(pose.point+pose.normal*0.122)
		Input.action_press("perch")
		await ticks(32)
		Input.action_release("perch")
		if p.is_sampling_attached() and mission.carried>0:
			var bound: Dictionary = skin.contact_pose(p._rest_contact)
			extent = absf((skin.to_local(bound.point)-skin.patch_center).dot(skin.arm_axis))
			if extent>0.22:
				recovered = true
				break
	check("a genuinely new exposed forearm edge can be sampled",recovered)
	records.append({"case":"new_forearm_edge","distance_along_arm_m":extent,"sampled":mission.carried})

func furniture() -> void:
	start_at(Vector3(-1.8,1.57,2.45))
	await ticks(2)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(-1.8,2.3,2.45),Vector3(-1.8,1.36,2.45),1)
	var hit := p.get_world_3d().direct_space_state.intersect_ray(ray)
	check("new chair has a solid seat",not hit.is_empty() and hit.collider.get_meta("surface_name","")=="阅读椅坐垫")
	Input.action_press("perch")
	await ticks(35)
	Input.action_release("perch")
	check("new chair works as a real perch",p.resting and p.surface_name=="阅读椅坐垫" and mission.carried==0)
	for fixture in [
		[Vector3(-5.95,2.55,-1.7),Vector3(-5.95,1.70,-1.7),"书架层板"],
		[Vector3(-7.45,1.4,2.55),Vector3(-7.45,0.47,2.55),"盆栽花盆"],
		[Vector3(8.25,2.9,2.80),Vector3(8.25,1.6,2.80),"抽屉柜桌面"]
	]:
		ray = PhysicsRayQueryParameters3D.create(fixture[0],fixture[1],1)
		hit = p.get_world_3d().direct_space_state.intersect_ray(ray)
		check(str(fixture[2])+" blocks flight physics",not hit.is_empty() and hit.collider.get_meta("surface_name","")==fixture[2])

func start_at(point: Vector3) -> void:
	mission.restart_run()
	mission.start_run()
	room.get_node("OrbitCamera").set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	p.global_position = point

func ticks(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func check(title: String, passed: bool) -> void:
	failures += int(not passed)
	print(("PASS " if passed else "FAIL ")+title)
