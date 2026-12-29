extends StaticBody3D
const SkinPose = preload("res://scripts/skin_pose.gd")
## Only hits on this exposed skin patch are eligible. Geometry is posed VRM skin.
@export var patch_center := Vector3.ZERO
@export var patch_normal := Vector3.UP
@export var arm_axis := Vector3.FORWARD
@export var half_length := 0.28
@export var half_width := 0.14
@export var surface_depth := 0.055
var skin_reader: RefCounted
var face_ids := PackedInt32Array()
var current_faces := PackedVector3Array()
var marked_faces := PackedInt32Array()
var center_contact: Dictionary
var deformation_revision := 0
var _shape: ConcavePolygonShape3D

func _ready() -> void:
	var rig: Skeleton3D = get_parent().get_node("M1SleepingPose/GeneralSkeleton")
	skin_reader = SkinPose.new()
	skin_reader.setup(rig,rig.get_node("Body"))
	var all_ids := PackedInt32Array()
	for i in skin_reader.vertices.size(): all_ids.append(i)
	var posed: Dictionary = skin_reader.sample(all_ids)
	var elbow := rig.global_transform*rig.get_bone_global_pose(rig.find_bone("RightLowerArm")).origin
	var wrist := rig.global_transform*rig.get_bone_global_pose(rig.find_bone("RightHand")).origin
	var axis := (wrist-elbow).normalized()
	for triangle in skin_reader.triangles.size()/3:
		var ids: PackedInt32Array = skin_reader.triangles.slice(triangle*3,triangle*3+3)
		var center: Vector3 = (posed[ids[0]]+posed[ids[1]]+posed[ids[2]])/3.0
		var along := (center-elbow).dot(axis)
		if along >= -0.005 and along <= wrist.distance_to(elbow)+0.005 and (center-elbow-axis*along).length() <= 0.18:
			face_ids.append_array(ids)
	current_faces = get_node("PosedSkinCollision").shape.get_faces()
	center_contact = capture_contact(to_global(patch_center))
	for face in current_faces.size()/3:
		var a := to_global(current_faces[face*3])
		var b := to_global(current_faces[face*3+1])
		var c := to_global(current_faces[face*3+2])
		if accepts_sample_hit((a+b+c)/3.0,(c-a).cross(b-a).normalized()): marked_faces.append(face)
	assert(face_ids.size() == current_faces.size())
	_shape = get_node("PosedSkinCollision").shape.duplicate()
	get_node("PosedSkinCollision").shape = _shape

func update_deformation() -> void:
	var points: Dictionary = skin_reader.sample(face_ids)
	for i in face_ids.size(): current_faces[i] = to_local(points[face_ids[i]])
	_shape.set_faces(current_faces)
	var pose := contact_pose(center_contact)
	patch_center = to_local(pose.point)
	patch_normal = (global_basis.inverse()*pose.normal).normalized()
	var rig: Skeleton3D = skin_reader.skeleton
	var elbow := rig.global_transform*rig.get_bone_global_pose(rig.find_bone("RightLowerArm")).origin
	var wrist := rig.global_transform*rig.get_bone_global_pose(rig.find_bone("RightHand")).origin
	arm_axis = (global_basis.inverse()*(wrist-elbow)).normalized()
	get_parent().get_node("ForearmTarget").global_position = pose.point
	deformation_revision += 1

func capture_contact(world_point: Vector3, face := -1, only_patch := false) -> Dictionary:
	var point := to_local(world_point)
	var nearest := INF
	var result := {}
	for index in current_faces.size()/3:
		if face >= 0 and face != index: continue
		if only_patch and index not in marked_faces: continue
		var a := current_faces[index*3]
		var b := current_faces[index*3+1]
		var c := current_faces[index*3+2]
		var contact := SkinPose.closest_point(point,a,b,c)
		if contact.distance_squared_to(point) < nearest:
			nearest = contact.distance_squared_to(point)
			result = {"face":index,"bary":SkinPose.barycentric(contact,a,b,c)}
	return result

func contact_pose(binding: Dictionary) -> Dictionary:
	var face: int = binding.face
	var bary: Vector3 = binding.bary
	var a := current_faces[face*3]
	var b := current_faces[face*3+1]
	var c := current_faces[face*3+2]
	return {"point":to_global(a*bary.x+b*bary.y+c*bary.z),"normal":(global_basis*(c-a).cross(b-a)).normalized()}

func rig_contact_pose(binding: Dictionary) -> Dictionary:
	var offset: int = binding.face*3
	var ids := face_ids.slice(offset,offset+3)
	var points: Dictionary = skin_reader.sample(ids)
	var a: Vector3 = points[ids[0]]
	var b: Vector3 = points[ids[1]]
	var c: Vector3 = points[ids[2]]
	var bary: Vector3 = binding.bary
	return {"point":a*bary.x+b*bary.y+c*bary.z,"normal":(c-a).cross(b-a).normalized()}

func accepts_sample_hit(world_point: Vector3, world_normal: Vector3) -> bool:
	var point := to_local(world_point)-patch_center
	var normal := (global_basis.inverse()*world_normal).normalized()
	var across := arm_axis.cross(patch_normal).normalized()
	return absf(point.dot(arm_axis)) <= half_length and absf(point.dot(across)) <= half_width and absf(point.dot(patch_normal)) < surface_depth and normal.dot(patch_normal) > 0.5
