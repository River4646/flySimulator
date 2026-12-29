extends Node3D
## World-space orbit: follows position, independent of body yaw/tilt.

@export var distance: float = 0.7
@export var sensitivity: float = 0.003
@export var minimum_view_distance: float = 0.45
@export var opening_yaw: float = 0.0
@export var opening_pitch: float = -0.22
@export var near_clip: float = 0.025
@export var sweep_radius: float = 0.055
@export var sweep_margin: float = 0.035
@onready var target: CharacterBody3D = $"../Mosquito"
var yaw: float = 0.0
var pitch: float = -0.22
var arm: SpringArm3D
var camera: Camera3D
var _capture_started_msec := 0

func _ready() -> void:
	yaw = opening_yaw
	pitch = opening_pitch
	arm = SpringArm3D.new()
	arm.spring_length = distance
	arm.margin = sweep_margin
	arm.collision_mask = 1
	var shape := SphereShape3D.new()
	shape.radius = sweep_radius
	arm.shape = shape
	add_child(arm)
	arm.add_excluded_object(target.get_rid())
	camera = Camera3D.new()
	camera.near = near_clip
	camera.fov = 78
	arm.add_child(camera)
	camera.current = true
	_capture_started_msec = Time.get_ticks_msec()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_update_pose()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_capture_started_msec = Time.get_ticks_msec()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# Ignore the capture/focus warp briefly so every launch keeps its composition.
		if Time.get_ticks_msec()-_capture_started_msec >= 200:
			observe_mouse(event.relative)
	if event.is_action_pressed("center_camera"):
		yaw = target.heading
		pitch = -0.22

func observe_mouse(relative: Vector2) -> void:
	yaw = wrapf(yaw - relative.x * sensitivity, -PI, PI)
	pitch = clampf(pitch - relative.y * sensitivity, -1.15, 1.15)

func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("reset"):
		yaw = opening_yaw
		pitch = opening_pitch
	_update_pose()

func _update_pose() -> void:
	global_position = target.global_position
	rotation = Vector3(pitch, yaw, 0)
	var back := global_basis.z
	var query := PhysicsRayQueryParameters3D.create(global_position, global_position + back * distance, 1, [target.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and global_position.distance_to(hit.position) < minimum_view_distance + 0.1:
		# At a nearby wall/ceiling, keep a usable view from the exposed side.
		back = (back.slide(hit.normal) * 0.35 + hit.normal).normalized()
	var camera_up := Vector3.UP if absf(back.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	arm.global_basis = Basis.looking_at(-back, camera_up)
	# Sphere sweep handles the remaining obstructions, including screen edges.
