extends Node3D
## F3 cycles explicitly labeled showcase cameras and returns to normal play.
var camera: Camera3D
var index := -1
var view_name := ""
@onready var player: CharacterBody3D = $"../Mosquito"
@onready var orbit: Node3D = $"../OrbitCamera"
var views := [
	["房间全景 · 展示镜头",Vector3(9.0,7.0,2.8),Vector3(-1.4,2.5,-0.5)],
	["床边近景 · 展示镜头",Vector3(1.7,4.0,-2.7),Vector3(3.9,2.25,-4.15)],
	["窗边低机位 · 展示镜头",Vector3(-1.65,2.2,-3.3),Vector3(-4.55,4.7,-7.3)],
	["门与衣柜 · 展示镜头",Vector3(5.5,6.0,-5.7),Vector3(-3.1,2.9,6.1)]
]

func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "ShowcaseCamera"
	camera.fov = 60
	camera.near = 0.02
	add_child(camera)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		select_view(index+1)
	if index >= 0 and event.is_action_pressed("reset"): select_view(-1)

func select_view(next: int) -> void:
	var mission := get_parent().get_node_or_null("Mission")
	if next >= 0 and mission and not mission.can_showcase(): return
	index = next if next < views.size() else -1
	player.set_physics_process(index < 0)
	orbit.set_physics_process(index < 0)
	orbit.set_process_unhandled_input(index < 0)
	if index < 0:
		view_name = ""
		orbit.camera.current = true
	else:
		view_name = views[index][0] + "（F3 下一景，R 返回）"
		camera.fov = 70 if index == 0 else 60
		camera.position = views[index][1]
		camera.look_at(views[index][2])
		camera.current = true
	if mission and mission.is_node_ready():
		mission.sync_controls()
		if index < 0: mission.show_intro_view()
