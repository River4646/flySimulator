extends RefCounted
## CPU positions from the SAME Body mesh and Skin matrices used by the renderer.
## Used only for the two animated arms, contact anchors and clearance inspection.
var skeleton: Skeleton3D
var mesh: MeshInstance3D
var vertices: PackedVector3Array
var bones: PackedInt32Array
var weights: PackedFloat32Array
var triangles: PackedInt32Array
var stride: int
var bind_bones: PackedInt32Array

func setup(rig: Skeleton3D, body: MeshInstance3D) -> void:
	skeleton = rig
	mesh = body
	var arrays := mesh.mesh.surface_get_arrays(0)
	vertices = arrays[Mesh.ARRAY_VERTEX]
	bones = arrays[Mesh.ARRAY_BONES]
	weights = arrays[Mesh.ARRAY_WEIGHTS]
	triangles = arrays[Mesh.ARRAY_INDEX]
	stride = bones.size()/vertices.size()
	for bind in mesh.skin.get_bind_count():
		var bone := skeleton.find_bone(mesh.skin.get_bind_name(bind))
		bind_bones.append(bone if bone >= 0 else mesh.skin.get_bind_bone(bind))

func sample(ids: PackedInt32Array) -> Dictionary:
	var matrices := {}
	var output := {}
	for vertex in ids:
		if output.has(vertex): continue
		var point := Vector3.ZERO
		for influence in stride:
			var offset := vertex*stride+influence
			if weights[offset] <= 0: continue
			var bind := bones[offset]
			if not matrices.has(bind): matrices[bind] = skeleton.global_transform*skeleton.get_bone_global_pose(bind_bones[bind])*mesh.skin.get_bind_pose(bind)
			point += (matrices[bind]*vertices[vertex])*weights[offset]
		output[vertex] = point
	return output

func hand_triangles(side: String) -> PackedInt32Array:
	var names := PackedStringArray()
	for bone in skeleton.get_bone_count():
		var name := skeleton.get_bone_name(bone)
		if name.begins_with(side) and ("Hand" in name or "Index" in name or "Middle" in name or "Ring" in name or "Little" in name or "Thumb" in name): names.append(name)
	return bone_triangles(names)

func bone_triangles(names: PackedStringArray) -> PackedInt32Array:
	var selected := {}
	for vertex in vertices.size():
		var weight := 0.0
		for influence in stride:
			var offset := vertex*stride+influence
			var name := skeleton.get_bone_name(bind_bones[bones[offset]])
			if name in names: weight += weights[offset]
		if weight > 0.45: selected[vertex] = true
	var ids := PackedInt32Array()
	for index in triangles.size()/3:
		var a := triangles[index*3]
		var b := triangles[index*3+1]
		var c := triangles[index*3+2]
		if selected.has(a) and selected.has(b) and selected.has(c): ids.append_array([a,b,c])
	return ids

static func barycentric(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var x := b-a
	var y := c-a
	var z := p-a
	var denominator := x.dot(x)*y.dot(y)-x.dot(y)*x.dot(y)
	if absf(denominator)<0.0000000001: return Vector3(1,0,0)
	var v := (y.dot(y)*z.dot(x)-x.dot(y)*z.dot(y))/denominator
	var w := (x.dot(x)*z.dot(y)-x.dot(y)*z.dot(x))/denominator
	return Vector3(1-v-w,v,w)

static func closest_point(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b-a
	var ac := c-a
	var ap := p-a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1<=0 and d2<=0: return a
	var bp := p-b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3>=0 and d4<=d3: return b
	var vc := d1*d4-d3*d2
	if vc<=0 and d1>=0 and d3<=0: return a+ab*d1/(d1-d3)
	var cp := p-c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6>=0 and d5<=d6: return c
	var vb := d5*d2-d1*d6
	if vb<=0 and d2>=0 and d6<=0: return a+ac*d2/(d2-d6)
	var va := d3*d6-d5*d4
	if va<=0 and d4-d3>=0 and d5-d6>=0: return b+(c-b)*(d4-d3)/((d4-d3)+(d5-d6))
	var total := va+vb+vc
	if absf(total)<0.0000000001: return a
	return a+ab*(vb/total)+ac*(vc/total)
