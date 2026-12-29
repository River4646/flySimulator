extends Node3D
## Mattress-height origin below the head. Local +Z runs toward the feet.
## Static display geometry; the forearm marker carries no gameplay.

const SKIN := Color("cd9678")
const PAJAMAS := Color("3d607d")
const CUFF := Color("27435b")
const HAIR := Color("392b32")
const QUILT := Color("347874")
const THREAD := Color("b5d6bc")

func _ready() -> void:
	_oval(self, "Torso", Vector3(0, 0.38, 0.89), Vector3(1.65, 0.77, 1.77), PAJAMAS, true)
	_oval(self, "Neck", Vector3(0, 0.35, 0.39), Vector3(0.44, 0.45, 0.62), SKIN, true)
	_build_head()
	_segment("NearSleeve", Vector3(-0.61, 0.44, 0.48), Vector3(-1.19, 0.23, 1.08), 0.28, 0.20, PAJAMAS)
	_segment("NearCuff", Vector3(-1.17, 0.24, 1.01), Vector3(-1.19, 0.23, 1.12), 0.205, 0.197, CUFF)
	_segment("Forearm", Vector3(-1.19, 0.23, 1.10), Vector3(-1.19, 0.23, 2.0), 0.181, 0.136, SKIN)
	_oval(self, "NearHand", Vector3(-1.19, 0.198, 2.12), Vector3(0.34, 0.25, 0.46), SKIN, true)
	_oval(self, "Thumb", Vector3(-1.02, 0.217, 2.05), Vector3(0.17, 0.14, 0.27), SKIN, true)
	_segment("FarSleeve", Vector3(0.65, 0.45, 0.45), Vector3(0.98, 0.21, 1.16), 0.26, 0.18, PAJAMAS)
	_segment("FarArm", Vector3(0.98, 0.21, 1.16), Vector3(0.77, 0.29, 1.91), 0.157, 0.11, SKIN)
	var target := Marker3D.new()
	target.name = "ForearmTarget"
	target.position = Vector3(-1.345, 0.23, 1.59)
	add_child(target)
	_build_quilt()

func _build_head() -> void:
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 0.605, -0.04)
	head.rotation.z = 0.57 # Face rolls a little toward the open side of the bed.
	add_child(head)
	_oval(head, "Face", Vector3.ZERO, Vector3(0.85, 0.70, 0.99), SKIN, true)
	_oval(head, "Hair", Vector3(0, -0.07, -0.16), Vector3(0.94, 0.67, 0.94), HAIR, true)
	var fringe := _oval(head, "Fringe", Vector3(-0.065, 0.215, -0.325), Vector3(0.78, 0.28, 0.34), HAIR)
	fringe.rotation.y = 0.14
	for side in [-1.0, 1.0]:
		_oval(head, "Ear", Vector3(side * 0.415, -0.018, 0.015), Vector3(0.15, 0.23, 0.23), SKIN, true)
		var eye := _oval(head, "ClosedEye", Vector3(side * 0.185, 0.305, -0.003), Vector3(0.175, 0.037, 0.034), HAIR)
		eye.rotation.z = -side * 0.32
	_oval(head, "Nose", Vector3(0, 0.347, 0.133), Vector3(0.138, 0.155, 0.218), Color("dca88a"))
	_oval(head, "Mouth", Vector3(0, 0.29, 0.275), Vector3(0.17, 0.042, 0.04), Color("784c49"))

func _build_quilt() -> void:
	# A broad folded cover, tapering around the feet. Its hull is also solid.
	var z_rows := [1.40, 1.62, 2.6, 3.76, 4.16]
	var widths := [0.86, 0.99, 1.04, 0.94, 0.73]
	var heights := [0.42, 0.54, 0.48, 0.38, 0.20]
	var rows: Array[PackedVector3Array] = []
	for i in z_rows.size():
		var width: float = widths[i]
		var height: float = heights[i]
		var z: float = z_rows[i]
		rows.append(PackedVector3Array([
			Vector3(-width, 0.015, z), Vector3(-width, height * 0.58, z),
			Vector3(-width * 0.7, height, z), Vector3(0, height + 0.027, z),
			Vector3(width * 0.7, height * 0.98, z), Vector3(width, height * 0.53, z),
			Vector3(width, 0.015, z)
		]))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for i in rows.size() - 1:
		for j in 7:
			var k := (j + 1) % 7
			for point in [rows[i][j], rows[i][k], rows[i + 1][j], rows[i][k], rows[i + 1][k], rows[i + 1][j]]:
				surface.add_vertex(point)
	for j in range(1, 6):
		for point in [rows[0][0], rows[0][j + 1], rows[0][j], rows[-1][0], rows[-1][j], rows[-1][j + 1]]:
			surface.add_vertex(point)
	surface.generate_normals()
	_place(self, "Quilt", Vector3.ZERO, Basis.IDENTITY, surface.commit(), QUILT, true)
	_oval(self, "FoldedHem", Vector3(0, 0.413, 1.47), Vector3(1.74, 0.165, 0.22), THREAD)
	for side in [-1.0, 1.0]:
		for i in range(1, 4):
			var a := rows[i][2 if side < 0 else 4] + Vector3.UP * 0.013
			var b := rows[i + 1][2 if side < 0 else 4] + Vector3.UP * 0.013
			_segment("QuiltSeam", a, b, 0.017, 0.017, THREAD, false)

func _oval(parent: Node3D, label: String, at: Vector3, dimensions: Vector3, color: Color, solid := false) -> Node3D:
	var primitive := SphereMesh.new()
	primitive.radius = 0.5
	primitive.height = 1.0
	primitive.radial_segments = 12
	primitive.rings = 5
	return _place(parent, label, at, Basis.IDENTITY, _faceted(primitive, dimensions), color, solid)

func _segment(label: String, a: Vector3, b: Vector3, radius_a: float, radius_b: float, color: Color, solid := true) -> void:
	var primitive := CylinderMesh.new()
	primitive.bottom_radius = radius_a
	primitive.top_radius = radius_b
	primitive.radial_segments = 10
	primitive.rings = 0
	primitive.height = a.distance_to(b)
	var up := (b - a).normalized()
	var right := Vector3.FORWARD.cross(up).normalized() if absf(up.z) < 0.9 else Vector3.RIGHT.slide(up).normalized()
	_place(self, label, (a + b) * 0.5, Basis(right, up, right.cross(up)), _faceted(primitive, Vector3.ONE), color, solid)

func _faceted(primitive: PrimitiveMesh, dimensions: Vector3) -> ArrayMesh:
	var arrays := primitive.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for index in indices:
		surface.add_vertex(vertices[index] * dimensions)
	surface.generate_normals()
	return surface.commit()

func _place(parent: Node3D, label: String, at: Vector3, pose: Basis, geometry: ArrayMesh, color: Color, solid: bool) -> Node3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = geometry
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	mesh.material_override = material
	var node: Node3D = mesh
	if solid:
		var body := StaticBody3D.new()
		body.set_meta("can_perch", false)
		var collision := CollisionShape3D.new()
		collision.shape = geometry.create_convex_shape()
		body.add_child(collision)
		body.add_child(mesh)
		node = body
	node.name = label
	node.transform = Transform3D(pose, at)
	parent.add_child(node, true)
	return node
