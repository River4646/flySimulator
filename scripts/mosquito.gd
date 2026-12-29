extends CharacterBody3D
## Acceleration comes from body heading. The orbit camera never writes here.

@export_group("Flight")
@export var forward_acceleration: float = 1.5
@export var vertical_acceleration: float = 1.6
@export var lift_ramp_seconds: float = 0.4
@export var lift_release_drag: float = 1.05
@export var takeoff_speed: float = 0.22
@export var takeoff_release_drag: float = 3.0
@export var linear_drag: float = 0.55
@export var max_speed: float = 1.9
@export var bank_limit_degrees: float = 26.0
@export var bank_response_degrees: float = 60.0
@export var turn_rate_degrees: float = 70.0
@export var boost_multiplier: float = 1.6
@export_group("Pitch and Wing Feedback")
@export_range(1.0, 40.0, 1.0) var pitch_limit_degrees: float = 22.0
@export var pitch_response_degrees: float = 65.0
@export var pitch_vertical_acceleration: float = 0.4
@export var wingbeat_frequency: float = 5.0
@export_group("Stamina")
@export var stamina_max: float = 100.0
@export var flight_drain: float = 6.0
@export var boost_drain: float = 20.0
@export var rest_recovery: float = 16.0
@export var exhausted_sink: float = 0.9
@export_group("Perching")
@export var body_radius: float = 0.09
@export var rest_reach: float = 0.19
@export var perch_clearance: float = 0.006
@export var takeoff_clearance: float = 0.13
@export var rest_speed_limit: float = 0.48
@export var rest_stable_seconds: float = 0.35
@export var takeoff_lock_seconds: float = 0.7
@export var visual_scale: float = 0.45
@export_group("Landing approach")
@export var approach_acceleration_scale := 0.35
@export var approach_turn_scale := 0.48
@export var approach_drag := 4.5
@export_group("Spawn")
@export var spawn_position := Vector3(-1.6, 1.7, 2.1)
@export var spawn_heading: float = 0.0

var stamina: float = 100.0
var heading: float = 0.0
var bank: float = 0.0
var body_pitch: float = 0.0
var wing_drive: float = 0.0
var resting: bool = false
var boosting: bool = false
var surface_normal: Vector3 = Vector3.UP
var surface_name: String = ""
var rest_hint: String = "靠近表面后，低速按住 E 停歇"
var stable_time: float = 0.0
var rest_lock: float = 0.0
var last_impact_speed: float = 0.0
var visual: Node3D
var wings: Array[MeshInstance3D] = []
var wing_roots: Array[Node3D] = []
var _candidate: Dictionary = {}
var _candidate_id: int = 0
var _candidate_normal := Vector3.ZERO
var _rest_collider: Node3D
var _rest_contact: Dictionary = {}
var _wing_phase: float = 0.0
var mission_managed := false
var _lift_velocity := 0.0
var _lift_hold := 0.0
var _lift_direction := 0.0
var _launch_velocity := Vector3.ZERO
var _thrust_hold := 0.0
var _thrust_direction := 0.0
var landing_approach := false

func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 2
	collision_mask = 1
	safe_margin = body_radius * (0.002 / 0.09)
	var collision := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = body_radius
	collision.shape = sphere
	add_child(collision)
	_build_visual()
	reset_flight()

func _physics_process(delta: float) -> void:
	if mission_managed:
		var hazards = $"../Mission".hunt
		if hazards.trapped: return
		if hazards.stun>0:
			move_and_slide()
			velocity *= exp(-1.7*delta)
			return
	if mission_managed and (Input.is_action_just_pressed("release_mouse") or Input.is_action_just_pressed("reset")):
		return # Pause/restart also suppresses this tick of flight and stamina.
	if not mission_managed and Input.is_action_just_pressed("reset"):
		reset_flight()
	if not mission_managed and Input.is_action_just_pressed("debug_empty"):
		stamina = 0.0
	if resting:
		landing_approach = false
		if not is_instance_valid(_rest_collider):
			_take_off()
		elif Input.is_action_just_pressed("ascend"):
			_take_off()
		else:
			velocity = Vector3.ZERO
			if not is_sampling_attached(): stamina = clampf(stamina + rest_recovery * delta, 0.0, stamina_max)
			boosting = false
			rest_hint = "%s稳定停歇 · 空格向表面外侧起飞" % surface_name
		_update_visual(delta)
		return
	var thrust := Input.get_axis("backward", "forward")
	var steer := Input.get_axis("bank_left", "bank_right")
	var lift := Input.get_axis("descend", "ascend")
	boosting = Input.is_action_pressed("boost") and stamina > 0.0
	landing_approach = Input.is_action_pressed("perch") and not boosting
	var gain := boost_multiplier if boosting else 1.0
	var precision := approach_acceleration_scale if landing_approach else 1.0
	var steering := approach_turn_scale if landing_approach else 1.0
	var capability := 1.0 if stamina > 0.0 else 0.22
	var bank_response := bank_response_degrees * (0.55 if landing_approach and steer!=0 else 1.0)
	bank = move_toward(bank, -steer * steering * deg_to_rad(bank_limit_degrees), deg_to_rad(bank_response) * delta)
	body_pitch = move_toward(body_pitch, -thrust * lerpf(0.28,1.0,precision) * deg_to_rad(pitch_limit_degrees), deg_to_rad(pitch_response_degrees) * delta)
	heading = wrapf(heading + bank / deg_to_rad(bank_limit_degrees) * deg_to_rad(turn_rate_degrees) * capability * delta, -PI, PI)
	rotation.y = heading
	var forward := Vector3(-sin(heading), 0, -cos(heading))
	_thrust_hold = _thrust_hold+delta if thrust != 0 and thrust == _thrust_direction else (delta if thrust != 0 else 0.0)
	_thrust_direction = thrust
	var thrust_ramp := lerpf(0.25,1.0,smoothstep(0.0,0.6,_thrust_hold))
	velocity += forward * thrust * forward_acceleration * precision * thrust_ramp * gain * capability * delta
	# Keep the established horizontal thrust; pitch adds a vertical tendency.
	# Nose down is negative X rotation: W dives, S raises the nose while braking.
	var pitch_ratio := body_pitch / deg_to_rad(pitch_limit_degrees)
	velocity.y += pitch_ratio * pitch_vertical_acceleration * gain * capability * delta
	# Track only deliberate lift and takeoff. W/S pitch and horizontal inertia
	# retain their original drag, including the established diving tendency.
	var old_lift := _lift_velocity
	if lift != 0:
		_lift_hold = _lift_hold+delta if lift == _lift_direction else delta
		_lift_direction = lift
		var ramp := lerpf(0.55,1.0,smoothstep(0.0,lift_ramp_seconds,_lift_hold))
		_lift_velocity += lift*vertical_acceleration*ramp*precision*gain*capability*delta
	else:
		_lift_hold = 0
		_lift_direction = 0
		_lift_velocity *= exp(-lift_release_drag*delta)
	velocity.y += _lift_velocity-old_lift
	if lift == 0 and not boosting:
		var old_launch := _launch_velocity
		_launch_velocity *= exp(-takeoff_release_drag*delta)
		velocity += _launch_velocity-old_launch
	if stamina <= 0.0:
		velocity.y -= exhausted_sink * delta
	var drag := linear_drag + (approach_drag if landing_approach else 0.0)
	var damping := exp(-drag*delta)
	velocity *= damping
	_lift_velocity *= damping
	_launch_velocity *= damping
	var speed_limit := max_speed*(1.3 if boosting else 1.0)
	if velocity.length()>speed_limit:
		var ratio := speed_limit/velocity.length()
		velocity *= ratio
		_lift_velocity *= ratio
		_launch_velocity *= ratio
	if stamina <= 0.0:
		velocity.y = maxf(velocity.y, -0.7)
	stamina = clampf(stamina - (boost_drain if boosting else flight_drain) * delta, 0.0, stamina_max)
	# Capture pre-slide impact, so a fast collision cannot instantly become a perch.
	var before_move := velocity
	move_and_slide()
	rest_lock = maxf(0, rest_lock - delta)
	last_impact_speed = 0.0
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		last_impact_speed = maxf(last_impact_speed, maxf(0, -before_move.dot(collision.get_normal())))
		# Floating slide may retain velocity on a head-on hit. Remove only the
		# blocked normal component so exhausted floor contact can become stable.
		if velocity.dot(collision.get_normal()) < 0.0:
			velocity = velocity.slide(collision.get_normal())
		if absf(collision.get_normal().y)>0.5: _lift_velocity = 0
		if _launch_velocity.dot(collision.get_normal())<0: _launch_velocity = _launch_velocity.slide(collision.get_normal())
	if last_impact_speed > rest_speed_limit:
		rest_lock = maxf(rest_lock, 0.65)
	_update_perch(delta)
	_update_visual(delta)

func _update_perch(delta: float) -> void:
	_candidate = probe_surface()
	if _candidate.is_empty():
		stable_time = 0.0
		_candidate_id = 0
		rest_hint = "降落微操 · 继续靠近表面（仍消耗体力）" if landing_approach else "未接近表面 · 悬停仍消耗体力"
		return
	var collider: Object = _candidate.collider
	var normal: Vector3 = _candidate.normal
	var id := collider.get_instance_id()
	surface_name = str(collider.get_meta("surface_name", "表面"))
	if id != _candidate_id or normal.dot(_candidate_normal) < 0.98:
		stable_time = 0.0
	_candidate_id = id
	_candidate_normal = normal
	if rest_lock > 0.0:
		stable_time = 0.0
		rest_hint = "碰撞/起飞缓冲 %.1fs · 暂不能停歇" % rest_lock
	elif velocity.length() > rest_speed_limit:
		stable_time = 0.0
		rest_hint = "%s附近 · 按住 E 减速接近" % surface_name
	elif not Input.is_action_pressed("perch"):
		stable_time = 0.0
		rest_hint = "%s附近 · 按住 E 微调并停歇" % surface_name
	else:
		stable_time += delta
		rest_hint = "%s停歇准备 %d%%" % [surface_name, mini(100, int(stable_time / rest_stable_seconds * 100))]
		if stable_time >= rest_stable_seconds:
			_enter_rest(_candidate)

func probe_surface() -> Dictionary:
	var best: Dictionary = {}
	var best_distance := INF
	# Keep the planar probes; curved skin also needs a ray toward its visible patch.
	# It has the SAME reach and collision mask, so it cannot attach from a distance.
	var directions := [Vector3.DOWN, Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
	var skin := get_parent().get_node_or_null("SleepingPerson/Forearm")
	if skin and skin.has_method("accepts_sample_hit"):
		var toward: Vector3 = skin.to_global(skin.patch_center)-global_position
		if toward.length() > 0.001 and toward.length() < 0.5: directions.append(toward.normalized())
	for direction in directions:
		var query := PhysicsRayQueryParameters3D.create(global_position, global_position + direction * rest_reach, 1, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			continue
		if not hit.collider.get_meta("can_perch", true):
			continue
		if hit.collider.has_method("accepts_sample_hit") and not hit.collider.accepts_sample_hit(hit.position,hit.normal):
			continue
		var distance := global_position.distance_to(hit.position)
		if distance < best_distance:
			best_distance = distance
			best = hit
	return best

func _enter_rest(hit: Dictionary) -> void:
	var normal: Vector3 = hit.normal
	var destination: Vector3 = hit.position + normal * (body_radius + perch_clearance)
	# Test the final sphere pose before snapping, including corners/adjacent surfaces.
	var shape := SphereShape3D.new()
	shape.radius = body_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, destination)
	query.collision_mask = 1
	query.exclude = [get_rid()]
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		stable_time = 0.0
		rest_hint = "停歇空间不足 · 稍微离开角落再试"
		return
	# Check the entire approach now that a landing can start farther away.
	query.transform.origin = global_position
	query.motion = destination-global_position
	if get_world_3d().direct_space_state.cast_motion(query)[0] < 0.999:
		stable_time = 0.0
		rest_hint = "停歇路径有遮挡 · 换个角度接近"
		return
	resting = true
	_clear_lift()
	_landing_reset()
	boosting = false
	velocity = Vector3.ZERO
	global_position = destination
	surface_normal = normal
	_rest_collider = hit.collider
	_rest_contact = _rest_collider.capture_contact(hit.position,hit.get("face_index",-1)) if _rest_collider.has_method("capture_contact") else {}
	surface_name = str(_rest_collider.get_meta("surface_name", "表面"))
	bank = 0.0
	body_pitch = 0.0
	stable_time = 0.0
	rest_hint = "%s稳定停歇 · 空格起飞" % surface_name

func _take_off() -> void:
	resting = false
	body_pitch = 0.0
	rest_lock = takeoff_lock_seconds
	stable_time = 0.0
	# Use a collision sweep rather than teleporting through thin/corner geometry.
	move_and_collide(surface_normal * takeoff_clearance)
	_clear_lift()
	_launch_velocity = surface_normal*takeoff_speed
	velocity = _launch_velocity
	_rest_collider = null
	_rest_contact = {}
	rest_hint = "已起飞 · 停歇暂锁定"

func follow_rest_surface() -> void:
	if not resting or _rest_contact.is_empty() or not is_instance_valid(_rest_collider): return
	var pose: Dictionary = _rest_collider.contact_pose(_rest_contact)
	surface_normal = pose.normal
	global_position = pose.point+surface_normal*(body_radius+perch_clearance)
	_update_visual(0.0)

func is_sampling_attached() -> bool:
	return resting and is_instance_valid(_rest_collider) and _rest_collider.has_method("accepts_sample_hit") and _rest_collider.accepts_sample_hit(global_position-surface_normal*(body_radius+perch_clearance),surface_normal)

func reset_flight() -> void:
	_clear_lift()
	_landing_reset()
	global_position = spawn_position
	velocity = Vector3.ZERO
	heading = spawn_heading
	rotation = Vector3(0, heading, 0)
	bank = 0.0
	body_pitch = 0.0
	wing_drive = 0.0
	_wing_phase = 0.0
	stamina = stamina_max
	resting = false
	boosting = false
	surface_normal = Vector3.UP
	surface_name = ""
	stable_time = 0.0
	rest_lock = 0.0
	_candidate_id = 0
	_rest_collider = null
	_rest_contact = {}
	_update_visual(0.0)

func _clear_lift() -> void:
	_lift_velocity = 0
	_lift_hold = 0
	_lift_direction = 0
	_launch_velocity = Vector3.ZERO

func _landing_reset() -> void:
	landing_approach = false
	_thrust_hold = 0.0
	_thrust_direction = 0.0

func _update_visual(delta: float) -> void:
	if resting:
		wing_drive = 0.0
		_wing_phase = 0.0
		# Local Y points away from the surface; body lies in its tangent plane.
		var up := global_basis.inverse() * surface_normal
		var forward := Vector3.FORWARD.slide(up).normalized()
		if forward.length_squared() < 0.1:
			forward = Vector3.RIGHT.slide(up).normalized()
		var right := forward.cross(up).normalized()
		visual.basis = Basis(right, up, -forward).scaled(Vector3.ONE * visual_scale)
		# Bring the folded pose's feet to the surface while the sphere stays clear.
		visual.position = -up * (body_radius + perch_clearance - 0.115 * visual_scale)
	else:
		visual.position = Vector3.ZERO
		visual.rotation = Vector3(body_pitch, 0, bank)
		wing_drive = -body_pitch / deg_to_rad(pitch_limit_degrees)
		_wing_phase = fposmod(_wing_phase + delta * wingbeat_frequency * (1.3 if boosting else 1.0), 1.0)
	# A low working stroke and a raised return make the sweep direction readable.
	# Forward thrust sweeps rearward; reverse thrust sweeps forward. This is a
	# deliberately slowed visual cue, not a simulation of insect wingbeat rates.
	var working := _wing_phase < 0.65
	var progress := _wing_phase / 0.65 if working else (_wing_phase - 0.65) / 0.35
	var sweep := -cos(progress * PI) if working else cos(progress * PI)
	var sweep_angle := deg_to_rad(14.0 + 34.0 * sweep) * wing_drive
	var flap_angle := (-0.3 if working else 0.55) * sin(progress * PI)
	snout.rotation.x = -.63 if resting else -.23
	for j in legs.size():
		legs[j].rotation.x = 0.0 if resting else -.28+.035*sin(_wing_phase*TAU+j)
	for index in wing_roots.size():
		var side := -1.0 if index == 0 else 1.0
		wing_roots[index].rotation = Vector3(0, -side * (0.96 if resting else .14 + sweep_angle), side * (0.08 if resting else flap_angle))

func _build_visual() -> void:
	visual = Node3D.new()
	visual.name = "BodyVisual"
	visual.scale = Vector3.ONE * visual_scale
	add_child(visual)
	var blue = paint("546e91",.32)
	var dark = paint("293e59",.25)
	var mist = paint("92b5ca",.28)
	var glass = paint("aed6e5bb",.46)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var ink = paint("19263a",.26)
	var highlight = paint("eefafe",.6)
	# Slender, slightly drooping abdomen with a continuous taper.
	var tail = oval(visual,Vector3(0,-.023,.118),Vector3(.068,.065,.248),blue)
	tail.rotation.x = .22
	oval(visual,Vector3(0,.006,-.024),Vector3(.109,.117,.136),dark)
	oval(visual,Vector3(0,.050,-.026),Vector3(.058,.034,.089),blue)
	oval(visual,Vector3(0,.006,-.118),Vector3(.103,.095,.095),blue)
	snout = joint(visual,Vector3(0,-.006,-.154))
	rod(snout,Vector3.ZERO,Vector3(0,0,-.184),.008,.0025,ink)
	for side in [-1,1]:
		oval(visual,Vector3(side*.033,.012,-.144),Vector3(.041,.052,.038),ink)
		oval(visual,Vector3(side*.039,.023,-.159),Vector3.ONE*.011,highlight)
		var bend = Vector3(side*.028,.067,-.165)
		rod(visual,Vector3(side*.015,.04,-.136),bend,.004,.003,dark)
		rod(visual,bend,Vector3(side*.062,.093,-.21),.003,.0015,dark)
		for j in 3:
			var root = joint(visual,Vector3(side*.027,-.018,-.063+.036*j))
			legs.append(root)
			var knee = Vector3(side*(.062+.012*j),.031,-.058+.078*j)
			var heel = Vector3(side*(.094+.014*j),-.087,-.10+.126*j)
			var toe = Vector3(side*(.117+.012*j),-.095,-.135+.16*j)
			rod(root,Vector3.ZERO,knee,.007,.005,dark)
			rod(root,knee,heel,.005,.0036,ink)
			rod(root,heel,toe,.0036,.002,ink)
		var hinge = joint(visual,Vector3(side*.036,.041,-.019))
		hinge.name = "WingLeftHinge" if side<0 else "WingRightHinge"
		wing_roots.append(hinge)
		var wing = oval(hinge,Vector3(side*.127,.016,.046),Vector3(.274,.014,.085),glass)
		wing.name = "Wing"
		wing.rotation.y = -side*.35
		rod(hinge,Vector3.ZERO,Vector3(side*.246,.017,.074),.003,.001,mist)
		wings.append(wing)

var legs: Array[Node3D] = []
var snout: Node3D

func joint(parent,pos):
	var node = Node3D.new()
	parent.add_child(node)
	node.position = pos
	return node

func paint(hex_color,glow=0.0):
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(hex_color)
	mat.roughness = .46
	mat.emission_enabled = glow>0
	mat.emission = Color(hex_color)
	mat.emission_energy_multiplier = glow
	return mat

func piece(parent,mesh,pos,mat):
	var node = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	parent.add_child(node)
	node.position = pos
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func oval(parent,pos,dimensions,mat):
	var mesh = SphereMesh.new()
	mesh.radial_segments = 10
	mesh.rings = 5
	var obj = piece(parent,mesh,pos,mat)
	obj.scale = dimensions
	return obj

func rod(parent,a,b,r0,r1,mat):
	var mesh = CylinderMesh.new()
	mesh.radial_segments = 7
	mesh.rings = 0
	mesh.bottom_radius = r0
	mesh.top_radius = r1
	mesh.height = a.distance_to(b)
	piece(parent,mesh,(a+b)*.5,mat).quaternion = Quaternion(Vector3.UP,(b-a).normalized())

