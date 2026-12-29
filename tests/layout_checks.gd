extends SceneTree
## Checks the authored points in the actual furnished room and exercises the live redraw.
var room: Node3D
var mission: Node
var player: CharacterBody3D
var records: Array[Dictionary] = []
var rounds: Array[Dictionary] = []
var failures := 0
var report_path := "res://docs/evidence/obstacle-routes-20261121/layout-checks.json"

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	room = load("res://scenes/main.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	mission = room.get_node("Mission")
	player = room.get_node("Mosquito")
	await ticks(3)
	var world := room.get_world_3d().direct_space_state
	var range: SphereShape3D = mission.beacon.get_node("Range").shape
	for marker in mission.spawn_points:
		check("spawn %s leaves flight space" % marker.name, clear_sphere(world,marker.global_position,0.45))
	for marker in mission.exit_points:
		var offset: Vector3 = marker.global_basis.z*2.65+marker.global_basis.x*0.34+Vector3.UP*0.58
		check("exit %s has an unobstructed 0.85m sphere" % marker.name,clear_sphere(world,marker.global_position,range.radius))
		check("intro camera can see exit %s" % marker.name,ray_surface(world,marker.global_position+offset,marker.global_position)=="")
	for fixture in [
		[Vector3(-7.85,2.05,-0.88),Vector3(-9.88,2.05,-0.88),"高书架层板"],
		[Vector3(6.18,4.7,1.17),Vector3(6.18,4.7,0.30),"床帘"],
		[Vector3(6.18,4.7,0.30),Vector3(6.18,4.7,1.17),"床帘"],
		[Vector3(3.25,3.45,1.17),Vector3(3.25,3.45,0.30),""],
		[Vector3(4.48,2.4,1.64),Vector3(4.48,0.8,1.64),"收纳凳软盖"]
	]:
		check("furniture ray %s → %s" % [fixture[0],fixture[2]],ray_surface(world,fixture[0],fixture[1])==fixture[2])
	var bedside := Vector3(2.42,2.30,-3.51)
	for marker in mission.exit_points:
		var hit_label := ray_surface(world,bedside,marker.global_position)
		var expected := ["晾挂织物"] if marker.name=="Door" else ["折叠屏风","屏风边框","屏风横档"]
		check("direct bed to %s is now blocked (%s)" % [marker.name,hit_label],hit_label in expected)
	check("screen top route has physical clearance",sweep_clear(world,Vector3(0.55,5.10,-4.22),Vector3(-3.90,5.10,-4.83)))
	check("screen side route has physical clearance",sweep_clear(world,Vector3(0.66,3.05,-0.71),Vector3(-2.19,3.05,-0.69)))
	check("clothes gap has physical clearance",sweep_clear(world,Vector3(2.61,2.73,2.13),Vector3(2.61,2.73,3.85)))
	check("lower clothes route has physical clearance",sweep_clear(world,Vector3(1.48,1.12,2.13),Vector3(1.48,1.12,3.85)))
	check("left hanging cloth is solid",not sweep_clear(world,Vector3(1.48,2.73,2.13),Vector3(1.48,2.73,3.85)))
	check("right hanging cloth is solid",not sweep_clear(world,Vector3(3.62,2.73,3.85),Vector3(3.62,2.73,2.57)))
	var initial := current_pair()
	await tap("skip_intro")
	check("Tab retains the layout previewed at briefing",mission.is_running() and current_pair()==initial)
	await tap("release_mouse")
	var time_left: float = mission.remaining
	await ticks(40)
	check("pause freezes clock and current layout",mission.phase==mission.Phase.PAUSED and mission.remaining==time_left and current_pair()==initial)
	await tap("begin_mission")
	check("continuing keeps this round's layout",mission.is_running() and current_pair()==initial)
	await tap("reset")
	var redrawn := current_pair()
	check("R redraws both locations and resets player, time, score",redrawn.spawn!=initial.spawn and redrawn.exit!=initial.exit and mission.phase==mission.Phase.BRIEFING and mission.remaining==300 and mission.carried==0 and player.position==mission.spawn_marker.global_position)
	# Exercise the random picker repeatedly, with no injected seeds or overrides.
	var pairs := {}
	var previous := redrawn
	var correct := true
	for i in 48:
		mission.restart_run()
		var pair := current_pair()
		pairs["%s/%s"%[pair.spawn,pair.exit]] = true
		correct = correct and pair.spawn!=previous.spawn and pair.exit!=previous.exit and player.position==mission.spawn_marker.global_position and mission.beacon.global_transform.is_equal_approx(mission.exit_marker.global_transform)
		previous = pair
		rounds.append(pair)
	check("48 draws apply exactly one spawn and exit, each distinct from last round",correct)
	check("all nine independent combinations appeared",pairs.size()==9)
	mission.advance_intro()
	mission.advance_intro()
	await ticks(2)
	var hud: CanvasLayer = room.get_node("HUD")
	check("intro names and frames the live beacon",hud.modal_body.text.contains(mission.extraction_label()) and hud.exit_guide.text.contains(mission.extraction_label()) and room.get_node("ArtViews").camera.current)
	await tap("skip_intro")
	var active_marker: Marker3D = mission.exit_marker
	var inactive: Marker3D
	for marker in mission.exit_points:
		if marker!=active_marker:
			inactive = marker
			break
	# Controlled extraction-boundary fixtures. Full flights use the separate input route.
	player.global_position = inactive.global_position
	await tap("extract")
	check("F at an inactive marker does not settle",mission.is_running() and mission.finish_count==0)
	player.global_position = active_marker.global_position
	await tap("extract")
	check("F at the active beacon settles once",mission.result.get("reason")=="empty" and mission.finish_count==1 and mission.result.get("exit")==str(active_marker.name))
	await tap("begin_mission")
	check("Enter after results immediately redraws both locations",mission.is_running() and mission.exit_marker!=active_marker and current_pair().spawn!=previous.spawn and mission.carried==0 and mission.finish_count==0)
	FileAccess.open(report_path,FileAccess.WRITE).store_string(JSON.stringify({"failures":failures,"checks":records,"rounds":rounds,"pairs":pairs.keys()},"\t"))
	print("LAYOUT_CHECKS checks=%d failures=%d" % [records.size(),failures])
	quit(1 if failures else 0)

func clear_sphere(world: PhysicsDirectSpaceState3D, center: Vector3, radius: float) -> bool:
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform.origin = center
	query.collision_mask = 1
	return world.intersect_shape(query,1).is_empty()

func sweep_clear(world: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var sphere := SphereShape3D.new()
	sphere.radius = 0.11
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform.origin = from
	query.motion = to-from
	query.collision_mask = 1
	return world.intersect_shape(query,1).is_empty() and world.cast_motion(query)[0]>=0.999

func ray_surface(world: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> String:
	var ray := world.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,1))
	return "" if ray.is_empty() else str(ray.collider.get_meta("surface_name","unknown"))

func current_pair() -> Dictionary:
	return {"spawn":str(mission.spawn_marker.name),"exit":str(mission.exit_marker.name)}

func tap(action: String) -> void:
	Input.action_press(action)
	await ticks(1)
	Input.action_release(action)
	await ticks(2)

func ticks(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func check(name: String, passed: bool) -> void:
	records.append({"name":name,"passed":passed})
	failures += int(not passed)
	print(("PASS " if passed else "FAIL ")+name)
