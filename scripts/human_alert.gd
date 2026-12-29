extends Node3D

enum State { SLEEPING, STIRRING, CHECKING, WINDUP, SWING, RECOVERY }
signal hit
@export var enabled := true
@export var first_check := Vector2(8.0,12.0)
@export var check_interval := Vector2(8.0,12.0)
const SkinPose = preload("res://scripts/skin_pose.gd")
const WINDUP_SECONDS := 0.95
const SWING_SECONDS := 0.22
const HIT_RADIUS := 0.27
const MAX_REACH := 1.72
const PALM_CLEARANCE := 0.012
const RECOVERY_SECONDS := 1.45
@onready var person: Node3D = $"../SleepingPerson"
@onready var player: CharacterBody3D = $"../Mosquito"
@onready var mission: Node = $"../Mission"
@onready var skeleton: Skeleton3D = person.get_node("M1SleepingPose/GeneralSkeleton")
@onready var face: MeshInstance3D = skeleton.get_node("Face")
@onready var lookout: Marker3D = person.get_node("Head")
@onready var forearm_target: Marker3D = person.get_node("ForearmTarget")
@onready var skin: StaticBody3D = person.get_node("Forearm")
@onready var head_body: StaticBody3D = person.get_node("HeadBody")
@onready var arm_bodies: Array[Node3D] = [person.get_node("FarUpperArm"),person.get_node("FarArm")]
var state := State.SLEEPING
var seconds_left := 0.0
var strike_point := Vector3.ZERO
var strike_normal := Vector3.UP
var strike_binding: Dictionary = {}
var last_impact := Vector3.ZERO
var strike_count := 0
var hit_count := 0
var rng := RandomNumberGenerator.new()
var arm_bones: Array[int] = []
var rest_rotations: Array[Quaternion] = []
var rest_frames: Array[Transform3D] = []
var rest_body_offsets: Array[Transform3D] = []
var sample_bones: Array[int] = []
var sample_rotations: Array[Quaternion] = []
var sample_rest_frames: Array[Transform3D] = []
var sample_body_offsets: Array[Transform3D] = []
var sample_bodies: Array[Node3D] = []
var hand_faces := PackedInt32Array()
var far_skin_faces := PackedInt32Array()
var _far_forearm_shape: ConcavePolygonShape3D
var eye_index := -1
var mark: MeshInstance3D
var recovery_strength := 0.0
var sample_lift := 0.0
var palm_clearance := INF
var _pending_strike := false
var _strike_serial := 0
var _resolved_serial := -1
var _impact_point := Vector3.ZERO
var _impact_normal := Vector3.UP

func _ready() -> void:
	process_physics_priority = -20 # Deform skin and carry the mosquito BEFORE input/takeoff.
	rng.randomize()
	for name in ["LeftUpperArm","LeftLowerArm","LeftHand"]:
		var bone := skeleton.find_bone(name)
		arm_bones.append(bone)
		rest_rotations.append(skeleton.get_bone_pose_rotation(bone))
		rest_frames.append(world_bone(bone))
	for name in ["RightUpperArm","RightLowerArm","RightHand"]:
		var bone := skeleton.find_bone(name)
		sample_bones.append(bone)
		sample_rotations.append(skeleton.get_bone_pose_rotation(bone))
		sample_rest_frames.append(world_bone(bone))
	for i in arm_bodies.size(): rest_body_offsets.append(rest_frames[i].affine_inverse()*arm_bodies[i].global_transform)
	sample_bodies = [person.get_node("NearUpperArm"),person.get_node("NearHand")]
	sample_body_offsets = [sample_rest_frames[0].affine_inverse()*sample_bodies[0].global_transform,sample_rest_frames[2].affine_inverse()*sample_bodies[1].global_transform]
	hand_faces = skin.skin_reader.hand_triangles("Left")
	# Replace the oversized forearm capsule with its rendered skin, without
	# introducing a palm obstacle at the warning/takeoff location.
	far_skin_faces = skin.skin_reader.bone_triangles(PackedStringArray(["LeftLowerArm"]))
	_far_forearm_shape = ConcavePolygonShape3D.new()
	arm_bodies[1].get_child(0).shape = _far_forearm_shape
	for i in face.mesh.get_blend_shape_count():
		if face.mesh.get_blend_shape_name(i) == "Fcl_EYE_Close": eye_index = i; break
	build_warning_mark()
	reset_alert()

func reset_alert() -> void:
	strike_count = 0
	hit_count = 0
	last_impact = Vector3.ZERO
	strike_point = Vector3.ZERO
	strike_normal = Vector3.UP
	strike_binding = {}
	_strike_serial = 0
	_resolved_serial = -1
	_impact_point = Vector3.ZERO
	_impact_normal = Vector3.UP
	_pending_strike = false
	recovery_strength = 0
	state = State.SLEEPING
	seconds_left = rng.randf_range(first_check.x,first_check.y)
	mark.hide()
	restore_arm()
	set_eyes(1.0)

func _physics_process(delta: float) -> void:
	if not enabled or not mission.is_running(): return
	if Input.is_action_just_pressed("reset") or Input.is_action_just_pressed("release_mouse"): return
	if mission.remaining <= delta: return # Timeout has priority over a pending impact.
	step_animation(delta)

func advance(_delta: float) -> void:
	# Mission calls this AFTER the player's input/takeoff and AFTER checking timeout.
	if _pending_strike and enabled:
		_pending_strike = false
		resolve_strike()

func step_animation(delta: float) -> void:
	if state==State.SLEEPING and mission.sampling:
		seconds_left = minf(seconds_left,2.0 if mission.carried>=100 else (3.0 if mission.carried>=50 else 4.0))
	seconds_left -= delta
	match state:
		State.SLEEPING:
			if seconds_left <= 0: set_state(State.STIRRING,0.75)
		State.STIRRING:
			set_eyes(clampf(seconds_left/0.75,0.25,1.0))
			if seconds_left <= 0: set_state(State.CHECKING,0.65)
		State.CHECKING:
			set_eyes(0.15)
			if can_notice_player() and mission.hunt.dive=="idle":
				mission.hunt.alert = 0
				strike_binding = player._rest_contact.duplicate(true) if player.is_sampling_attached() else skin.capture_contact(player.global_position,-1,true)
				_strike_serial += 1
				update_strike_point()
				set_state(State.WINDUP,WINDUP_SECONDS)
				sync_mark()
			elif seconds_left <= 0:
				recovery_strength = 0
				set_state(State.RECOVERY,RECOVERY_SECONDS)
		State.WINDUP:
			var t := smoothstep(0.0,1.0,1.0-seconds_left/WINDUP_SECONDS)
			pose_sample_arm(t)
			update_strike_point()
			var rest_palm := rest_frames[2].origin+rest_frames[2].basis.y*0.17
			var goal := rest_palm.lerp(windup_point(),t)+Vector3.UP*sin(t*PI)*0.24
			position_palm(goal,t,t>0.55)
			sync_geometry()
			sync_mark()
			mark.scale = Vector3.ONE*lerpf(1.4,1.0,t)
			if seconds_left <= 0: set_state(State.SWING,SWING_SECONDS)
		State.SWING:
			var t := clampf(1.0-seconds_left/SWING_SECONDS,0.0,1.0)
			pose_sample_arm(1.0)
			update_strike_point()
			position_palm(windup_point().lerp(strike_point,t*t),1.0,true)
			sync_geometry()
			sync_mark()
			if seconds_left <= 0:
				_impact_point = strike_point
				_impact_normal = strike_normal
				_pending_strike = true
				recovery_strength = 1
				set_state(State.RECOVERY,RECOVERY_SECONDS)
		State.RECOVERY:
			var elapsed := RECOVERY_SECONDS-seconds_left
			set_eyes(lerpf(0.15,1.0,smoothstep(0.0,1.0,elapsed/RECOVERY_SECONDS)))
			if recovery_strength > 0:
				# Separate first; only then lower the sampled arm back onto the bed.
				pose_sample_arm(1.0-smoothstep(0.22,0.90,elapsed))
				update_strike_point()
				var opening := smoothstep(0.0,0.22,elapsed)
				var raised := _impact_point+_impact_normal*0.22*opening+Vector3.UP*0.28*opening
				# Hold the slapping hand high until the sampled forearm is back down.
				var return_weight := 1.0-smoothstep(0.95,RECOVERY_SECONDS,elapsed)
				var rest_palm := rest_frames[2].origin+rest_frames[2].basis.y*0.17
				position_palm(rest_palm.lerp(raised,return_weight),return_weight,elapsed<0.95)
				sync_geometry()
			if seconds_left <= 0:
				restore_arm()
				mark.hide()
				set_eyes(1.0)
				set_state(State.SLEEPING,rng.randf_range(check_interval.x,check_interval.y))

func can_notice_player() -> bool:
	var point := player.global_position
	var eye := lookout.global_position+Vector3(-0.20,0.43,0.15)
	var offset := point-eye
	var gaze := (forearm_target.global_position-eye).normalized()
	if offset.length()>2.5 or offset.normalized().dot(gaze)<0.36: return false
	if rest_frames[0].origin.distance_to(point)>MAX_REACH or point.y<person.global_position.y+0.11: return false
	var ray := PhysicsRayQueryParameters3D.create(eye,point,1,[player.get_rid(),head_body.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func resolve_strike() -> void:
	if _resolved_serial == _strike_serial: return
	_resolved_serial = _strike_serial
	mark.hide()
	strike_count += 1
	# Closest actual palm/finger triangle, NOT an arbitrary wrist-center sphere.
	last_impact = closest_hand_point(strike_point)
	var ray := PhysicsRayQueryParameters3D.create(last_impact,player.global_position,1,[player.get_rid(),arm_bodies[0].get_rid(),arm_bodies[1].get_rid()])
	if last_impact.distance_to(player.global_position)<=HIT_RADIUS and get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		hit_count += 1
		hit.emit()

func set_state(next: State, duration: float) -> void:
	state = next
	seconds_left = duration

func windup_point() -> Vector3:
	return strike_point+Vector3(0.20,0.40,0.0)

func world_bone(bone: int) -> Transform3D:
	return (skeleton.global_transform*skeleton.get_bone_global_pose(bone)).orthonormalized()

func pose_sample_arm(weight: float) -> void:
	sample_lift = weight
	if weight<=0.00001:
		restore_bones(sample_bones,sample_rotations)
		return
	var wrist := sample_rest_frames[2].origin+Vector3(0.95,0.68,-0.20)*weight
	var pole := (sample_rest_frames[1].origin-sample_rest_frames[0].origin).lerp(Vector3(-0.6,0.35,0.05),weight)
	solve_arm(sample_bones,sample_rest_frames,wrist,pole)
	var lower_delta := world_bone(sample_bones[1]).basis*sample_rest_frames[1].basis.inverse()
	set_world_rotation(sample_bones[2],lower_delta*sample_rest_frames[2].basis)

func position_palm(point: Vector3, weight: float, protect := true) -> void:
	if weight<=0.00001:
		restore_bones(arm_bones,rest_rotations)
		return
	# Reach across the forearm from the slapping shoulder. Pointing the fingers
	# along the OTHER arm forced an extreme wrist bend and a 180-degree twist.
	var forward := (strike_point-rest_frames[0].origin).slide(strike_normal).normalized()
	if forward.is_zero_approx(): forward = Vector3.BACK.slide(strike_normal).normalized()
	# In the raised pose the fingers continue the reach; flatten the palm only
	# during the approach, rather than folding the wrist back during windup.
	var raised := smoothstep(0.04,0.35,point.distance_to(strike_point))
	forward = forward.slerp((point-rest_frames[0].origin).normalized(),raised*0.85).normalized()
	var palm_axis := (-strike_normal).slide(forward).normalized()
	var desired_basis := Basis(forward.cross(palm_axis),forward,palm_axis).orthonormalized()
	var hand_basis := rest_frames[2].basis.slerp(desired_basis,weight)
	var goal := point
	for iteration in (4 if protect else 1):
		var wrist := goal-hand_basis.y*0.17
		var pole := (rest_frames[1].origin-rest_frames[0].origin).lerp(-hand_basis.y,weight)
		solve_arm(arm_bones,rest_frames,wrist,pole)
		# Pronation belongs to the forearm; do not concentrate it at the wrist.
		var lower_basis := world_bone(arm_bones[1]).basis
		var palm_up := hand_basis.z.slide(lower_basis.y).normalized()
		var twist := lower_basis.z.signed_angle_to(palm_up,lower_basis.y)
		var upper_basis := world_bone(arm_bones[0]).basis
		var upper_up := hand_basis.z.slide(upper_basis.y).normalized()
		var upper_twist := upper_basis.z.signed_angle_to(upper_up,upper_basis.y)
		set_world_rotation(arm_bones[0],Basis(upper_basis.y,upper_twist*weight*0.65)*upper_basis)
		set_world_rotation(arm_bones[1],Basis(lower_basis.y,twist*weight)*lower_basis)
		set_world_rotation(arm_bones[2],hand_basis)
		var points: Dictionary = skin.skin_reader.sample(hand_faces)
		palm_clearance = INF
		for vertex in points: palm_clearance = minf(palm_clearance,(points[vertex]-strike_point).dot(strike_normal))
		if not protect or palm_clearance>=PALM_CLEARANCE-0.0001: break
		goal += strike_normal*(PALM_CLEARANCE-palm_clearance)

func solve_arm(bones: Array[int], frames: Array[Transform3D], wrist_goal: Vector3, pole: Vector3) -> void:
	var shoulder := frames[0].origin
	var a := frames[0].origin.distance_to(frames[1].origin)
	var b := frames[1].origin.distance_to(frames[2].origin)
	var reach := wrist_goal-shoulder
	var distance := clampf(reach.length(),absf(a-b)+0.004,a+b-0.003)
	var axis := reach.normalized()
	var along := (a*a-b*b+distance*distance)/(2*distance)
	var bend := pole.slide(axis).normalized()
	if bend.is_zero_approx(): bend = Vector3.RIGHT.slide(axis).normalized()
	var elbow := shoulder+axis*along+bend*sqrt(maxf(0,a*a-along*along))
	var wrist := shoulder+axis*distance
	set_world_rotation(bones[0],Basis(Quaternion((frames[1].origin-shoulder).normalized(),(elbow-shoulder).normalized()))*frames[0].basis)
	set_world_rotation(bones[1],Basis(Quaternion((frames[2].origin-frames[1].origin).normalized(),(wrist-elbow).normalized()))*frames[1].basis)

func set_world_rotation(bone: int, basis: Basis) -> void:
	var parent := world_bone(skeleton.get_bone_parent(bone))
	skeleton.set_bone_pose_rotation(bone,(parent.basis.inverse()*basis).orthonormalized().get_rotation_quaternion())
	skeleton.force_update_all_bone_transforms()

func update_strike_point() -> void:
	if strike_binding.is_empty(): return
	var pose: Dictionary = skin.rig_contact_pose(strike_binding)
	strike_point = pose.point
	strike_normal = pose.normal

func sync_geometry() -> void:
	for i in arm_bodies.size(): arm_bodies[i].global_transform = world_bone(arm_bones[i])*rest_body_offsets[i]
	var far_points: Dictionary = skin.skin_reader.sample(far_skin_faces)
	var far_faces := PackedVector3Array()
	for vertex in far_skin_faces: far_faces.append(arm_bodies[1].to_local(far_points[vertex]))
	_far_forearm_shape.set_faces(far_faces)
	sample_bodies[0].global_transform = world_bone(sample_bones[0])*sample_body_offsets[0]
	sample_bodies[1].global_transform = world_bone(sample_bones[2])*sample_body_offsets[1]
	skin.update_deformation()
	player.follow_rest_surface()

func sync_mark() -> void:
	mark.global_position = strike_point+strike_normal*0.016
	mark.global_basis = Basis(Quaternion(Vector3.UP,strike_normal))
	mark.show()

func closest_hand_point(point: Vector3) -> Vector3:
	var points: Dictionary = skin.skin_reader.sample(hand_faces)
	var closest := point
	var distance := INF
	for triangle in hand_faces.size()/3:
		var contact := SkinPose.closest_point(point,points[hand_faces[triangle*3]],points[hand_faces[triangle*3+1]],points[hand_faces[triangle*3+2]])
		if contact.distance_squared_to(point)<distance:
			distance = contact.distance_squared_to(point)
			closest = contact
	return closest

func restore_bones(bones: Array[int], rotations: Array[Quaternion]) -> void:
	for i in bones.size(): skeleton.set_bone_pose_rotation(bones[i],rotations[i])
	skeleton.force_update_all_bone_transforms()

func restore_arm() -> void:
	sample_lift = 0
	restore_bones(arm_bones,rest_rotations)
	restore_bones(sample_bones,sample_rotations)
	sync_geometry()

func set_eyes(closed: float) -> void:
	if eye_index>=0: face.set_blend_shape_value(eye_index,closed)

func build_warning_mark() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = HIT_RADIUS-0.015
	ring.outer_radius = HIT_RADIUS+0.015
	ring.rings = 32
	ring.ring_segments = 8
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("ff9255")
	mark = MeshInstance3D.new()
	mark.mesh = ring
	mark.material_override = material
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)
	mark.hide()

