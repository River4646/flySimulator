extends Node
## One normal mission, driven only by mapped actions. No position, velocity,
## heading, sample or timer assignments. The same runner ships for EXE QA.
var room: Node3D
var player: CharacterBody3D
var mission: Node
var orbit: Node3D
var records: Array = []
var trace: Array = []
var input_changes: Array = []
var active: Array = []
var failures := 0
var frame := 0
var overlap_frames := 0
var occluded_frames := 0
var min_camera := INF
var min_camera_frame := {}
var clearance_events: Array = []
var visual := false
var output := "res://docs/evidence/obstacle-routes-20261121/route"
var route_type := "mission"
var initial_layout := {}
var tracking_obstacles := false
var obstacle_crossings := {}
var obstacle_shot_done := false

func start(world: Node3D) -> void:
	room = world
	call_deferred("run")

func run() -> void:
	player = room.get_node("Mosquito")
	mission = room.get_node("Mission")
	orbit = room.get_node("OrbitCamera")
	visual = "--route-visual" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output-dir="): output = arg.trim_prefix("--output-dir=")
		if arg.begins_with("--qa-layout="):
			var pair := arg.trim_prefix("--qa-layout=").split(",")
			if pair.size()!=2 or not pair[0].is_valid_int() or not pair[1].is_valid_int():
				push_error("Expected --qa-layout=SPAWN,EXIT")
				get_tree().quit(2)
				return
			var spawn := int(pair[0])
			var exit_point := int(pair[1])
			if spawn<0 or spawn>=mission.spawn_points.size() or exit_point<0 or exit_point>=mission.exit_points.size():
				push_error("QA layout index is outside the candidate set")
				get_tree().quit(2)
				return
			# Exercise a specific pair without changing the live random picker.
			mission.set_round_locations(spawn,exit_point)
			player.reset_flight()
			orbit.yaw = orbit.opening_yaw
			orbit._update_pose()
	initial_layout = {"spawn":str(mission.spawn_marker.name),"exit":str(mission.exit_marker.name)}
	print("TEST_LAYOUT ",initial_layout)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	if "--verify-opening" in OS.get_cmdline_user_args():
		route_type = "opening"
		await opening()
		return
	if "--verify-mission-death" in OS.get_cmdline_user_args(): route_type = "death"
	await ticks(8)
	check("C01 real briefing",not mission.is_running() and mission.remaining == mission.duration_seconds and player.stamina == 100,"position=%s" % player.position)
	await shot("01-briefing")
	set_actions(["skip_intro"])
	await ticks(1)
	set_actions([])
	orbit.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var skin: Node3D = room.get_node("SleepingPerson/Forearm")
	var patch: Vector3 = skin.to_global(skin.patch_center)
	var normal: Vector3 = (skin.global_basis*skin.patch_normal).normalized()
	var sampling_goal := patch+normal*0.055
	var bed_goal := Vector3(2.32,1.902,-3.45)
	if mission.spawn_marker.name == "ReadingCorner":
		if not await visit_waypoints([Vector3(-1.66,5.00,-2.16),Vector3(0.60,4.99,-2.25)],1.75,0.40):
			check("C02 cleared the bedside screen",false,str(player.position))
			await finish_report()
			return
	if mission.spawn_marker.name != "Bedside":
		if not await navigate(Vector3(1.53,2.68,-3.10),false,900,0.40,1.95):
			check("C02 reached west-side bed approach",false,str(player.position))
			await finish_report()
			return
	var landed := await navigate(sampling_goal,true,800)
	check("C02 flew from spawn to skin and E-attached",landed and player.is_sampling_attached() and mission.carried == 0,"position=%s carried=%.3f" % [player.position,mission.carried])
	if not player.is_sampling_attached(): await finish_report(); return
	await ticks(8)
	check("left click required",mission.carried==0,"attached without feeding")
	Input.action_press("feed")
	await shot("02-sampling")
	set_actions([])
	if route_type == "death":
		for i in 900:
			if mission.health<2: break
			await ticks(1)
		check("first palm knocks away",mission.health==1 and mission.human.hit_count==1 and not player.resting and mission.is_running(),str(player.velocity))
		await ticks(50)
		check("knockback moved player",player.global_position.distance_to(sampling_goal)>1,"distance %.2f"%player.global_position.distance_to(sampling_goal))
		Input.action_release("feed")
		await finish_report()
		return
	for i in 2400:
		if not mission.is_running() or mission.carried>=99.999: break
		if mission.human.state == mission.human.State.WINDUP:
			await ticks(18)
			await shot("07-dodge-warning")
			var before: int = mission.human.strike_count
			var samples: float = mission.carried
			var attached: bool = player.is_sampling_attached()
			var old_position: Vector3 = player.global_position
			var old_normal: Vector3 = player.surface_normal
			set_actions(["ascend","boost"])
			await ticks(1)
			if before==0:
				check("moving skin takeoff uses live normal",attached and not player.resting and player.velocity.normalized().dot(player.surface_normal)>0.99 and player.surface_normal.distance_to(normal)>0.005 and player.surface_normal.dot(old_normal)>0.9 and (player.global_position-old_position).dot(player.surface_normal)>0,"normal=%s velocity=%s" % [player.surface_normal,player.velocity])
			# A short boost clears the palm, then release before reaching the bed rail.
			await ticks(32)
			set_actions([])
			await ticks(27)
			check("real Space/Shift dodge retains samples",mission.is_running() and mission.health==2 and mission.human.strike_count>before and mission.human.hit_count==0 and not player.resting and mission.carried>=samples,"strikes=%d hits=%d samples=%.2f" % [mission.human.strike_count,mission.human.hit_count,mission.carried])
			await shot("08-dodged")
			if not mission.is_running(): break
			if mission.carried>=99.999: break
			var rested := await navigate(bed_goal,true,800)
			if not rested: break
			await ticks(270)
			for wait in 1100:
				if mission.human.state==mission.human.State.SLEEPING: break
				await ticks(1)
			set_actions(["ascend"])
			await ticks(1)
			set_actions([])
			var approach := Vector3(2.62,2.17,sampling_goal.z+0.06)
			if not await navigate(approach,false,750,0.24): break
			if not await navigate(sampling_goal,true,940,0.43,0.42): break
			if not player.is_sampling_attached(): break
			set_actions([])
		else: await ticks(1)
	Input.action_release("feed")
	check("C04 target reached but mission continues",mission.carried >= 99.999 and mission.delivered == 0 and mission.is_running(),"carried=%.3f remaining=%.3f" % [mission.carried,mission.remaining])
	var carried: float = mission.carried
	await shot("03-target-carried")
	set_actions(["ascend"])
	await ticks(1)
	set_actions([])
	check("C03 takeoff carries samples",not player.resting and mission.carried == carried,"carried=%.3f velocity=%s" % [mission.carried,player.velocity])
	var bed := await navigate(bed_goal,true,800)
	var before_rest: float = player.stamina
	await ticks(380)
	check("C05 flew to bed and recovered",bed and player.resting and player.surface_name == "床铺" and player.stamina > before_rest and mission.carried == carried,"position=%s stamina=%.3f→%.3f carried=%.3f" % [player.position,before_rest,player.stamina,mission.carried])
	await shot("04-bed-rest-carrying")
	if not bed: await finish_report(); return
	set_actions(["ascend"])
	await ticks(1)
	set_actions([])
	tracking_obstacles = true
	var gate: Array[Vector3] = []
	var route_name := ""
	match str(mission.exit_marker.name):
		"Window":
			route_name = "above the staggered screens"
			gate = [Vector3(0.58,5.13,-5.45),Vector3(-3.93,5.10,-5.38)]
		"Shelf":
			route_name = "around the south end of the bedside screen"
			gate = [Vector3(0.66,2.02,-0.33),Vector3(-2.19,2.02,-0.33)]
		"Door":
			route_name = "through the gap between the hanging fabrics"
			gate = [Vector3(0.43,1.75,1.42),Vector3(2.65,0.35,2.06)]
	var route_clear := await visit_waypoints(gate,1.33,0.38)
	if route_clear and mission.exit_marker.name=="Door":
		route_clear = await navigate(Vector3(2.65,0.05,2.06),true,400)
		if route_clear:
			await ticks(380)
			set_actions(["ascend"])
			await ticks(1)
			set_actions([])
			route_clear = await navigate(Vector3(2.65,2.21,2.06),false,500,0.25)
		if route_clear: route_clear = await navigate(Vector3(2.65,2.21,3.81),false,600,0.35,0.85)
	check("C05 crossed new obstacle route",route_clear and obstacle_proof(),"%s %s" % [route_name,obstacle_crossings])
	if route_clear and mission.exit_marker.name=="Shelf":
		# Duck below the last web, then rise on the shelf side.
		route_clear = await navigate(Vector3(-6.86,2.08,-.66),false,700,.37,1.75)
	var arrived := route_clear and await navigate(mission.beacon.global_position,false,1600,0.66,1.65)
	check("C05 flew to indoor beacon",arrived and mission.in_extraction_range() and mission.is_running() and mission.delivered == 0,"position=%s remaining=%.3f stamina=%.3f" % [player.position,mission.remaining,player.stamina])
	await shot("05-extraction-ready")
	set_actions(["extract"])
	await ticks(1)
	set_actions([])
	check("C06 F delivers actual carried samples",mission.phase == mission.Phase.RESULT and mission.result.get("reason") == "success" and mission.delivered == carried and mission.finish_count == 1,"result=%s" % str(mission.result))
	check("route dodged an actual swat without injury", mission.human.strike_count > 0 and mission.human.hit_count == 0 and mission.health == 2, "strikes=%d hits=%d health=%d" % [mission.human.strike_count, mission.human.hit_count, mission.health])
	check("C05 continuous clearance",overlap_frames == 0 and occluded_frames == 0 and min_camera >= 0.32,"overlap=%d occluded=%d min_camera=%.3f at %s" % [overlap_frames,occluded_frames,min_camera,min_camera_frame])
	await shot("06-success-result")
	await finish_report()

func opening() -> void:
	await ticks(8)
	var delay: float = mission.human.seconds_left
	for step in 3:
		set_actions(["forward","ascend","perch"])
		await ticks(60)
		set_actions([])
		check("opening %d readable and gameplay frozen" % step,mission.intro_step==step and not mission.is_running() and mission.remaining==mission.duration_seconds and mission.health==2 and player.stamina==100 and player.position==player.spawn_position and mission.human.seconds_left==delay,"communication=%s" % mission.INTRO_LINES[step])
		await shot("intro-%02d" % (step+1))
		set_actions(["begin_mission"])
		await ticks(1)
		set_actions([])
		await ticks(1)
	check("all three lines lead to frozen operation briefing",mission.intro_step==3 and not mission.is_running() and mission.remaining==mission.duration_seconds,"briefing ready")
	await shot("intro-04-briefing")
	set_actions(["begin_mission"])
	await ticks(3)
	set_actions([])
	check("Enter after briefing starts all clocks",mission.is_running() and mission.remaining<mission.duration_seconds and player.stamina<100 and mission.human.seconds_left<delay and orbit.camera.current,"started")
	for skip_at in 3:
		set_actions(["reset"])
		await ticks(1)
		set_actions([])
		await ticks(1)
		for i in skip_at:
			set_actions(["begin_mission"])
			await ticks(1)
			set_actions([])
			await ticks(1)
		set_actions(["skip_intro"])
		await ticks(3)
		set_actions([])
		check("Tab skips stage %d into clean flight" % skip_at,mission.is_running() and mission.health==2 and mission.carried==0 and mission.result.is_empty() and mission.remaining>299 and orbit.camera.current,"skip path resets")
	await finish_report()

func visit_waypoints(points: Array[Vector3], travel_speed: float, approach_distance: float) -> bool:
	for point in points:
		if not await navigate(point,false,1080,approach_distance,travel_speed): return false
	return true

func obstacle_proof() -> bool:
	match str(mission.exit_marker.name):
		"Window": return obstacle_crossings.has("bedside_top") and obstacle_crossings.has("window_top")
		"Shelf": return obstacle_crossings.has("bedside_side")
		"Door": return obstacle_crossings.has("laundry_gap")
	return false

func measure_crossing(before: Vector3, after: Vector3) -> void:
	var screens := [[-0.66,4.47,-5.68,-1.46,"bedside"],[-2.92,4.28,-7.21,-3.35,"window"]]
	for plane in screens:
		if before.x>=plane[0] and after.x<plane[0]:
			var point := before.lerp(after,inverse_lerp(before.x,after.x,plane[0]))
			if point.y>plane[1]+player.body_radius and point.z>=plane[2] and point.z<=plane[3]:
				obstacle_crossings[plane[4]+"_top"] = str(point)
			if point.z>plane[3]+player.body_radius and point.y<plane[1]:
				obstacle_crossings[plane[4]+"_side"] = str(point)
	if before.z<=3.05 and after.z>3.05:
		var point := before.lerp(after,inverse_lerp(before.z,after.z,3.05))
		if point.x>2.02+player.body_radius and point.x<3.14-player.body_radius and point.y>2.02 and point.y<4.25:
			obstacle_crossings["laundry_gap"] = str(point)

func navigate(goal: Vector3, land: bool, budget: int, waypoint_range := 0.43, flight_speed := 1.15, precision := false) -> bool:
	for i in budget:
		if not mission.is_running():
			set_actions([])
			return false
		if land and player.resting:
			set_actions([])
			return true
		if not land and goal.distance_to(player.global_position)<waypoint_range and player.velocity.length()<0.45:
			set_actions([])
			return true
		var delta := goal-player.global_position
		var horizontal := Vector3(delta.x,0,delta.z)
		var velocity := Vector3(player.velocity.x,0,player.velocity.z)
		var cruise := minf(0.85,flight_speed) if land else flight_speed
		var desired_velocity := horizontal.normalized()*minf(cruise,horizontal.length()*1.6)
		var acceleration := (desired_velocity-velocity)*4.0
		var heading_goal := atan2(-horizontal.x,-horizontal.z)
		if acceleration.length()>0.08: heading_goal = atan2(-acceleration.x,-acceleration.z)
		# Follow the velocity correction, using reverse thrust if it needs a
		# smaller turn. No direct transforms are assigned to the player.
		var reverse := wrapf(heading_goal+PI,-PI,PI)
		if absf(wrapf(reverse-player.heading,-PI,PI)) < absf(wrapf(heading_goal-player.heading,-PI,PI)): heading_goal = reverse
		var error := wrapf(heading_goal-player.heading,-PI,PI)
		var desired_rate := clampf(error*2.6,-1.3,1.3)
		var wanted_bank := desired_rate/deg_to_rad(player.turn_rate_degrees)*deg_to_rad(player.bank_limit_degrees)
		var actions: Array = []
		if acceleration.length() > 0.08:
			if player.bank < wanted_bank-0.02: actions.append("bank_left")
			elif player.bank > wanted_bank+0.02: actions.append("bank_right")
		var forward := Vector3(-sin(player.heading),0,-cos(player.heading))
		var thrust := acceleration.dot(forward)
		if absf(error) < 0.85:
			if thrust > 0.08: actions.append("forward")
			elif thrust < -0.08: actions.append("backward")
		var vertical_force: float = delta.y*5.5-player.velocity.y*4.0-player.body_pitch/deg_to_rad(player.pitch_limit_degrees)*player.pitch_vertical_acceleration
		if vertical_force > 0.20: actions.append("ascend")
		elif vertical_force < -0.20: actions.append("descend")
		if precision or (land and delta.length() < (0.28 if goal.y<2.0 else 0.19)): actions.append("perch")
		set_actions(actions)
		await ticks(1)
		if visual and tracking_obstacles and not obstacle_shot_done and obstacle_proof():
			obstacle_shot_done = true
			await shot("09-obstacle-passage")
	set_actions([])
	print("NAVIGATION_TIMEOUT goal=",goal," position=",player.position," velocity=",player.velocity," hint=",player.rest_hint)
	return false

func set_actions(actions: Array) -> void:
	for action in active:
		if action not in actions: Input.action_release(action)
	for action in actions:
		if action not in active: Input.action_press(action)
	if active != actions: input_changes.append({"frame":frame,"actions":actions.duplicate()})
	active = actions.duplicate()

func ticks(count: int) -> void:
	for i in count:
		if mission.hunt.trapped:
			if frame%6==0: Input.action_press("ascend")
			else: Input.action_release("ascend")
		elif "ascend" in active: Input.action_press("ascend")
		elif Input.is_action_pressed("ascend"): Input.action_release("ascend")
		var previous: Vector3 = player.global_position
		await get_tree().physics_frame
		await get_tree().process_frame
		frame += 1
		if mission.is_running():
			if tracking_obstacles: measure_crossing(previous,player.global_position)
			var query := PhysicsShapeQueryParameters3D.new()
			var shape := SphereShape3D.new()
			shape.radius = player.body_radius-0.0015
			query.shape = shape
			query.transform = Transform3D(Basis.IDENTITY,player.global_position)
			query.collision_mask = 1
			var physics := player.get_world_3d().direct_space_state
			var overlaps := physics.intersect_shape(query,8)
			overlap_frames += int(not overlaps.is_empty())
			var ray := PhysicsRayQueryParameters3D.create(orbit.camera.global_position,player.global_position,1)
			var occluder := physics.intersect_ray(ray)
			occluded_frames += int(not occluder.is_empty())
			if not overlaps.is_empty() or not occluder.is_empty():
				var names: Array = []
				for overlap in overlaps: names.append(str(overlap.collider.get_path()))
				clearance_events.append({"frame":frame,"position":str(player.global_position),"human_state":mission.human.state,"human_time":mission.human.seconds_left,"overlaps":names,"occluder":str(occluder.collider.get_path()) if not occluder.is_empty() else ""})
			if orbit.arm.get_hit_length()<min_camera:
				min_camera = orbit.arm.get_hit_length()
				min_camera_frame = {"frame":frame,"position":str(player.position),"human_state":mission.human.state,"carried":mission.carried}
		if frame%20 == 0: trace.append({"frame":frame,"position":player.position,"velocity":player.velocity,"stamina":player.stamina,"carried":mission.carried,"remaining":mission.remaining,"resting":player.resting})

func shot(name: String) -> void:
	if visual:
		await RenderingServer.frame_post_draw
		var error := get_viewport().get_texture().get_image().save_png(output.path_join(name+".png"))
		check("screenshot "+name,error==OK,name)

func check(name: String, passed: bool, detail: String) -> void:
	failures += int(not passed)
	records.append({"check":name,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+name+" | "+detail)

func finish_report() -> void:
	set_actions([])
	FileAccess.open(output.path_join(route_type+"-route-"+("rendered.json" if visual else "headless.json")),FileAccess.WRITE).store_string(JSON.stringify({"engine":Engine.get_version_info().string,"checks":records.size(),"failures":failures,"frames":frame,"input_only":true,"route_type":route_type,"layout":initial_layout,"obstacle_crossings":obstacle_crossings,"records":records,"trajectory":trace,"input_changes":input_changes,"clearance_events":clearance_events},"\t"))
	print("MISSION_ROUTE checks=%d failures=%d" % [records.size(),failures])
	get_tree().quit(0 if failures==0 else 1)
