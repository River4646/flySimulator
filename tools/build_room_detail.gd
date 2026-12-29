extends SceneTree
## Builds an editable layer for the room. Existing meshes, boundaries and lights stay in their scenes.
var detail := Node3D.new()
var colors := {}

func _initialize() -> void:
	call_deferred("build")

func build() -> void:
	detail.name = "RoomDetail"
	root.add_child(detail)
	for pair in [
		["oak","89674f"],["edge","b08968"],["walnut","4e403b"],
		["sage","647b72"],["cream","d7c9ac"],["cloth","a26c56"],
		["pale","b2aa91"],["clay","a76f58"],["leaf","678371"],
		["leaf_dark","486a60"],["soil","473d35"],["brass","be9e6e"],
		["sky","687a8a"],["far_hill","536b76"],["hill","354e57"],["moon","e2cfa7"],
		["canopy","748d87"],["canopy_hem","9cac97"],["strap","b6a076"],["paper","dccdb4"],
		["screen_linen","a7a590"],["screen_green","788e80"],["linen_amber","a16c53"]
	]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(pair[1])
		material.roughness = 0.89
		colors[pair[0]] = material
	make_trim()
	picture("BedLandscape",Vector3(4.4,5.22,-7.91),Vector2(3.10,1.78),0.0)
	picture("WestLandscape",Vector3(-9.91,4.8,-3.0),Vector2(1.44,1.70),PI/2.0)
	chair()
	trolley()
	plant()
	reading_lamp()
	dresser()
	bookcase()
	bed_curtains()
	foot_chest()
	folding_screens()
	laundry_rail()
	storage_stack()
	for child in detail.find_children("*","",true,false):
		child.owner = detail
	var scene := PackedScene.new()
	if scene.pack(detail)!=OK or ResourceSaver.save(scene,"res://scenes/art/room_detail.tscn")!=OK:
		push_error("Could not save editable room detail")
		quit(1)
	else:
		quit()

func make_trim() -> void:
	for part in [[Vector3(3.4,2.92,-7.945),Vector3(13.0,0.105,0.11)],
		[Vector3(-8.75,2.92,-7.945),Vector3(2.48,0.105,0.11)],
		[Vector3(9.945,2.92,0),Vector3(0.11,0.105,15.84)]]:
		box(detail,"ChairRail",part[0],part[1],"cream")
	for x in [-9.6,-8.5,-7.5,-2.8,-1.6,-0.4,0.8,2.0,3.2,4.4,5.6,6.8,8.0,9.2]:
		box(detail,"WallPanelSeam",Vector3(x,1.57,-7.972),Vector3(0.047,2.58,0.056),"pale")
	for z in [-7.32,-6.24,-5.16,-4.08,-3.0,-1.92,-0.84,0.24,1.32,2.4,3.48,4.56,5.64,6.72,7.8]:
		box(detail,"WallPanelSeam",Vector3(9.972,1.57,z),Vector3(0.056,2.58,0.047),"pale")

func picture(label: String, position: Vector3, size: Vector2, yaw: float) -> void:
	var frame := group(label,position)
	frame.rotation.y = yaw
	box(frame,"OuterFrame",Vector3.ZERO,Vector3(size.x,size.y,0.16),"walnut","画框")
	box(frame,"LinenMat",Vector3(0,0,0.084),Vector3(size.x-0.16,size.y-0.16,0.02),"cream")
	var w := size.x-0.33
	var h := size.y-0.33
	box(frame,"NightSky",Vector3(0,0,0.096),Vector3(w,h,0.018),"sky")
	var moon := turned_cylinder(frame,"PrintedMoon",Vector3(w*0.22,h*0.16,0.109),h*0.135,0.006,"moon")
	moon.rotation.x = PI/2.0
	ridge(frame,"DistantRidge",w,h,0.113,[-0.12,0.18,0.04,0.28,0.02,0.15,-0.11],"far_hill")
	ridge(frame,"NearRidge",w,h,0.116,[-0.12,0.03,-0.18,-0.04,-0.20,0.04,-0.05],"hill")

func ridge(parent: Node3D, label: String, w: float, h: float, z: float, heights: Array, ink: String) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for column in heights.size()-1:
		var left := (float(column)/float(heights.size()-1)-0.5)*w
		var right := (float(column+1)/float(heights.size()-1)-0.5)*w
		var a := Vector3(left,h*heights[column],z)
		var b := Vector3(right,h*heights[column+1],z)
		var c := Vector3(right,-h*0.5,z)
		var d := Vector3(left,-h*0.5,z)
		for point in [a,b,c,a,c,d]: mesh.add_vertex(point)
	mesh.generate_normals()
	mesh_node(parent,label,mesh.commit(),Vector3.ZERO,ink)

func chair() -> void:
	var prop := group("ReadingChair",Vector3(-1.8,0,2.45))
	prop.rotation.y = -0.22
	for x in [-0.68,0.68]:
		for z in [-0.59,0.59]:
			box(prop,"Leg",Vector3(x,0.62,z),Vector3(0.13,1.24,0.13),"walnut","阅读椅椅脚")
		box(prop,"Upright",Vector3(x,1.99,0.62),Vector3(0.15,1.68,0.15),"oak","阅读椅靠背")
		box(prop,"Armrest",Vector3(x,1.65,0.0),Vector3(0.16,0.13,1.32),"edge","阅读椅扶手")
	box(prop,"SeatFrame",Vector3(0,1.17,0),Vector3(1.55,0.23,1.50),"walnut","阅读椅座")
	box(prop,"SeatCushion",Vector3(0,1.34,0),Vector3(1.42,0.22,1.36),"sage","阅读椅坐垫")
	box(prop,"BackCushion",Vector3(0,2.11,0.58),Vector3(1.34,1.14,0.26),"sage","阅读椅靠垫")
	box(prop,"FoldedThrow",Vector3(0.34,1.47,-0.37),Vector3(0.54,0.07,0.56),"cloth")
	for z in [-0.55,-0.50,-0.34]:
		box(prop,"ThrowStripe",Vector3(0.34,1.507,z),Vector3(0.54,0.006,0.018),"cream")

func trolley() -> void:
	var prop := group("BookTrolley",Vector3(-6.2,0,-1.45))
	for x in [-0.94,0.94]:
		for z in [-0.51,0.51]:
			box(prop,"Post",Vector3(x,0.94,z),Vector3(0.13,1.88,0.13),"walnut","书架立柱")
	for y in [0.30,1.02,1.76]:
		box(prop,"Shelf",Vector3(0,y,0),Vector3(2.14,0.12,1.20),"oak","书架层板")
		box(prop,"ShelfEdge",Vector3(0,y,0.59),Vector3(2.14,0.13,0.053),"edge")
	for i in 6:
		var h := 0.40+float(i%3)*0.055
		box(prop,"StandingBook",Vector3(-0.71+float(i)*0.25,1.08+h/2.0,0.25),Vector3(0.225,h,0.46),["sage","cloth","cream","sky","walnut","leaf_dark"][i],"书脊")
		box(prop,"SpineMark",Vector3(-0.71+float(i)*0.25,1.14,0.482),Vector3(0.17,0.023,0.007),"cream")
	box(prop,"LiddedBasket",Vector3(0.42,0.52,-0.02),Vector3(0.92,0.30,0.76),"pale","藤篮")
	box(prop,"BasketHandle",Vector3(0.42,0.65,0.37),Vector3(0.27,0.05,0.045),"walnut")
	box(prop,"Journal",Vector3(-0.27,1.86,0.08),Vector3(0.84,0.08,0.56),"sky","手账")
	var cup := turned_cylinder(prop,"Tray",Vector3(0.64,1.84,0.05),0.25,0.04,"clay")
	collision_cylinder(cup,0.25,0.04,"小碟")

func plant() -> void:
	var prop := group("FloorPlant",Vector3(-7.45,0,2.55))
	var pot := turned_cylinder(prop,"Planter",Vector3(0,0.51,0),0.62,1.01,"clay",0.45)
	collision_cylinder(pot,0.57,1.01,"盆栽花盆")
	turned_cylinder(prop,"Rim",Vector3(0,0.96,0),0.66,0.09,"pale")
	turned_cylinder(prop,"Earth",Vector3(0,1.008,0),0.55,0.036,"soil")
	for i in 11:
		var angle := float(i)*2.39996
		var reach := 0.50+0.14*float(i%4)
		var leaf_point := Vector3(cos(angle)*reach,1.65+0.25*float(i%5),sin(angle)*reach)
		var origin := Vector3(0,0.97,0)
		var stem := turned_cylinder(prop,"Stem",(leaf_point+origin)/2.0,0.026,leaf_point.distance_to(origin),"leaf_dark")
		stem.basis = Basis(Quaternion(Vector3.UP,(leaf_point-origin).normalized()))
		var leaf_mesh := SphereMesh.new()
		leaf_mesh.radius = 0.5
		leaf_mesh.height = 1.0
		leaf_mesh.radial_segments = 7
		leaf_mesh.rings = 3
		var leaf := mesh_node(prop,"Leaf",leaf_mesh,leaf_point,"leaf" if i%3 else "leaf_dark")
		leaf.basis = Basis(Quaternion(Vector3.UP,Vector3(cos(angle),0.33,sin(angle)).normalized())).scaled_local(Vector3(0.35,0.83,0.15))

func dresser() -> void:
	var prop := group("DrawerAndCases",Vector3(8.35,0,3.30))
	box(prop,"Chest",Vector3(0,1.04,0),Vector3(1.88,1.96,2.66),"walnut","抽屉柜")
	box(prop,"Top",Vector3(0,2.08,0),Vector3(2.0,0.15,2.78),"edge","抽屉柜桌面")
	for y in [0.47,1.06,1.65]:
		box(prop,"Drawer",Vector3(-0.952,y,0),Vector3(0.1,0.52,2.49),"oak")
		box(prop,"Pull",Vector3(-1.036,y,0),Vector3(0.083,0.058,0.52),"brass")
	box(prop,"FabricCase",Vector3(-0.08,2.31,0.48),Vector3(1.19,0.33,1.03),"sage","布收纳盒")
	for z in [0.15,0.81]: box(prop,"CaseBand",Vector3(-0.08,2.486,z),Vector3(1.20,0.022,0.077),"pale")
	box(prop,"SmallCase",Vector3(-0.02,2.58,0.46),Vector3(0.86,0.18,0.71),"cloth","小收纳盒")

func bookcase() -> void:
	var prop := group("TallBookcase",Vector3(-9.32,0,-0.88))
	prop.rotation.y = PI/2
	box(prop,"Back",Vector3(0,2.32,-0.57),Vector3(2.58,4.58,0.13),"walnut","高书架背板")
	for x in [-1.26,1.26]:
		box(prop,"Side",Vector3(x,2.31,0),Vector3(0.17,4.62,1.23),"oak","高书架侧板")
	box(prop,"Crown",Vector3(0,4.67,0),Vector3(2.81,0.17,1.37),"edge","高书架顶板")
	for level in 5:
		var y := 0.25+0.9*float(level)
		box(prop,"Shelf%d"%level,Vector3(0,y,0),Vector3(2.46,0.12,1.20),"oak","高书架层板")
		box(prop,"ShelfLip%d"%level,Vector3(0,y,0.591),Vector3(2.46,0.102,0.045),"edge")
		var inks := ["sage","cloth","sky","cream","walnut","leaf_dark","clay"]
		if level==0:
			for side in [-1,1]:
				box(prop,"ArchiveBox",Vector3(0.59*side,y+0.285,0),Vector3(0.91,0.44,0.93),"pale","档案盒")
				box(prop,"LabelPlate",Vector3(0.59*side,y+0.31,0.470),Vector3(0.33,0.105,0.013),"paper")
			continue
		var left := -1.09 if level%2==0 else -0.69
		for i in (6 if level%2==0 else 5):
			var height := 0.43+0.075*float((i+level*2)%4)
			var x := left+0.27*float(i)
			var z := 0.12+0.045*float((i+level)%3)
			box(prop,"Book",Vector3(x,y+0.06+height/2,z),Vector3(0.23,height,0.59),inks[(i+level*2)%inks.size()],"高书架书脊")
			for band in [0.16,0.76]:
				box(prop,"BookBand",Vector3(x,y+0.06+height*band,z+0.298),Vector3(0.17,0.018,0.008),"paper")
		if level==2 or level==4:
			var vase := turned_cylinder(prop,"CeramicJar",Vector3(0.83,y+0.255,-0.02),0.142,0.39,"clay",0.20)
			collision_cylinder(vase,0.17,0.39,"书架陶罐")
			turned_cylinder(prop,"JarCap",Vector3(0.83,y+0.465,-0.02),0.181,0.056,"cream")

func foot_chest() -> void:
	var prop := group("FootChest",Vector3(4.48,0,1.64))
	# The low chest can be flown over or used as an extra resting surface.
	box(prop,"WovenChest",Vector3(0,0.56,0),Vector3(2.52,1.02,0.98),"walnut","床尾收纳凳")
	for slat in 7:
		box(prop,"WovenSlat",Vector3(0,0.19+0.12*slat,0.496),Vector3(2.40,0.058,0.023),"edge" if slat%2==0 else "oak")
	box(prop,"PaddedLid",Vector3(0,1.12,0),Vector3(2.61,0.19,1.02),"canopy","收纳凳软盖")
	box(prop,"Handle",Vector3(0,0.82,0.525),Vector3(0.35,0.058,0.069),"strap")

func folding_screens() -> void:
	# Offset two three-leaf dividers across the window and shelf sightlines.
	folding_screen("BedsideFoldingScreen",Vector3(-0.66,0,-3.57),4.22,4.47,"screen_linen")
	folding_screen("WindowFoldingScreen",Vector3(-2.92,0,-5.28),3.86,4.28,"screen_green")

func folding_screen(label: String, at: Vector3, span: float, height: float, fabric: String) -> void:
	var frame := group(label,at)
	var width := span/3.0
	for i in 3:
		var leaf_panel := Node3D.new()
		leaf_panel.name = "Leaf%d" % (i+1)
		frame.add_child(leaf_panel)
		leaf_panel.position = Vector3(0.102 if i==1 else 0.0,0,(i-1)*width)
		leaf_panel.rotation.y = -0.16 if i==1 else 0.16
		box(leaf_panel,"LinenPanel",Vector3(0,height*0.5+0.12,0),Vector3(0.096,height-0.36,width-0.04),fabric,"折叠屏风")
		for edge in [-1.0,1.0]:
			box(leaf_panel,"Edge",Vector3(0,height*0.5,edge*(width*0.5-0.065)),Vector3(0.138,height,0.13),"walnut","屏风边框")
		for y in [0.22,height*0.50,height-0.055]:
			box(leaf_panel,"Crossbar",Vector3(0,y,0),Vector3(0.145,0.11,width),"oak","屏风横档")
		for y in [0.81,height-0.78]:
			var hinge := turned_cylinder(leaf_panel,"Hinge",Vector3(0.074,y,width*0.48),0.027,0.15,"brass")
			hinge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for x in [-0.052,0.052]:
			for v in [-1.0,0.0,1.0]:
				box(leaf_panel,"WovenStripe",Vector3(x,height*0.73+v*0.11,0),Vector3(0.014,0.024,width-0.18),"paper")
	for end in [-1.0,1.0]:
		box(frame,"Foot",Vector3(0,0.055,end*(span*0.5-0.12)),Vector3(0.62,0.11,0.27),"walnut","屏风底座")

func laundry_rail() -> void:
	var prop := group("LaundryRail",Vector3(0,0,3.05))
	for x in [0.76,4.45]:
		box(prop,"Foot",Vector3(x,0.085,0),Vector3(0.20,0.17,0.78),"oak","衣架底座")
		box(prop,"Upright",Vector3(x,2.22,0),Vector3(0.10,4.44,0.10),"walnut","挂衣架立柱")
	box(prop,"Rail",Vector3(2.605,4.40,0),Vector3(3.86,0.10,0.11),"edge","挂衣杆")
	# Different hem heights create a side gap and a second lower route.
	hung_fabric(prop,"OchreThrow",0.91,2.02,1.56,4.30,"linen_amber")
	hung_fabric(prop,"SageLinen",3.14,4.33,1.94,4.30,"screen_green")

func hung_fabric(parent: Node3D, label: String, left: float, right: float, hem_y: float, top_y: float, ink: String) -> void:
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	for strip in 32:
		var u := float(strip)/32.0
		var v := float(strip+1)/32.0
		var a := Vector3(lerpf(left,right,u),top_y,0.038*cos(u*TAU*4.0))
		var b := Vector3(lerpf(left,right,v),top_y,0.038*cos(v*TAU*4.0))
		var c := Vector3(b.x,hem_y+0.09*sin(v*PI),b.z*2.0)
		var d := Vector3(a.x,hem_y+0.09*sin(u*PI),a.z*2.0)
		for point in [a,b,c,a,c,d]: cloth.add_vertex(point)
	cloth.generate_normals()
	var fabric := mesh_node(parent,label,cloth.commit(),Vector3.ZERO,ink)
	var material: StandardMaterial3D = colors[ink].duplicate()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	fabric.material_override = material
	var shape := fabric.mesh.create_trimesh_shape()
	shape.backface_collision = true
	add_collider(fabric,shape,"晾挂织物")
	for fraction in [0.11,0.36,0.62,0.89]:
		box(parent,"Clothespin",Vector3(lerpf(left,right,fraction),top_y+0.06,0),Vector3(0.049,0.18,0.10),"strap")

func storage_stack() -> void:
	var prop := group("LinenBasketsAndBoxes",Vector3(-4.63,0,-0.80))
	box(prop,"BottomCase",Vector3(0,0.40,0),Vector3(1.46,0.80,1.10),"walnut","叠放木箱")
	box(prop,"MiddleCase",Vector3(0.09,1.04,0.13),Vector3(1.15,0.48,0.92),"oak","叠放木箱")
	box(prop,"FabricCase",Vector3(-0.12,1.54,0.14),Vector3(0.80,0.52,0.74),"screen_green","布面收纳箱")
	for y in [0.30,1.05,1.55]:
		box(prop,"Label",Vector3(0.01,y,0.603),Vector3(0.30,0.085,0.024),"paper")
	var basket := turned_cylinder(prop,"LaundryBasket",Vector3(0.91,0.48,0.72),0.47,0.93,"edge",0.34)
	collision_cylinder(basket,0.42,0.93,"洗衣篮")
	turned_cylinder(prop,"BasketLip",Vector3(0.91,0.94,0.72),0.49,0.07,"strap")

func bed_curtains() -> void:
	var frame := group("BedCurtains",Vector3.ZERO)
	for x in [1.78,6.68]:
		for z in [-6.54,0.66]:
			box(frame,"Post",Vector3(x,2.82,z),Vector3(0.19,5.64,0.19),"walnut","床帘立柱")
			box(frame,"PostFoot",Vector3(x,0.26,z),Vector3(0.27,0.50,0.27),"oak")
			turned_cylinder(frame,"Finial",Vector3(x,5.72,z),0.128,0.18,"strap",0.095)
		box(frame,"SideRail",Vector3(x,5.49,-2.94),Vector3(0.135,0.16,7.20),"edge","床帘杆")
	for z in [-6.54,0.66]:
		box(frame,"CrossRail",Vector3(4.23,5.49,z),Vector3(5.10,0.16,0.135),"edge","床帘杆")
	# Keep the west side by the forearm open. The tied panels sit near the east foot.
	curtain_panel(frame,"FootPanel",Vector3(5.32,0,0.66),Vector3.RIGHT,Vector3.BACK,1.36,2.54)
	curtain_panel(frame,"EastPanel",Vector3(6.68,0,-1.05),Vector3.BACK,Vector3.RIGHT,1.70,2.17)
	add_valance(frame,Vector3(1.86,0,0.66),4.74)

func curtain_panel(parent: Node3D, label: String, start: Vector3, along: Vector3, outward: Vector3, span: float, bottom: float) -> void:
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var strips := 28
	var rows := 16
	for row in rows:
		for strip in strips:
			var u0 := float(strip)/float(strips)
			var u1 := float(strip+1)/float(strips)
			var v0 := float(row)/float(rows)
			var v1 := float(row+1)/float(rows)
			var a := curtain_point(start,along,outward,span,bottom,u0,v0)
			var b := curtain_point(start,along,outward,span,bottom,u1,v0)
			var c := curtain_point(start,along,outward,span,bottom,u1,v1)
			var d := curtain_point(start,along,outward,span,bottom,u0,v1)
			for vertex in [a,b,c,a,c,d]: cloth.add_vertex(vertex)
	cloth.generate_normals()
	var fabric := mesh_node(parent,label,cloth.commit(),Vector3.ZERO,"canopy")
	var material: StandardMaterial3D = colors["canopy"].duplicate()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	fabric.material_override = material
	var shape := fabric.mesh.create_trimesh_shape()
	shape.backface_collision = true
	add_collider(fabric,shape,"床帘")
	# The tie straddles the gathered waist.
	var tie := box(parent,"Tieback",curtain_point(start,along,outward,span,bottom,0.68,0.52),Vector3(0.38,0.075,0.154),"strap")
	if absf(along.z)>0.5: tie.rotation.y = PI/2
	for i in 6:
		var t := (float(i)+0.5)/6.0
		var hook := start+along*span*t+Vector3.UP*5.38
		turned_cylinder(parent,"CurtainHook",hook,0.033,0.11,"strap")

func curtain_point(start: Vector3, along: Vector3, outward: Vector3, span: float, bottom: float, u: float, v: float) -> Vector3:
	var gather := exp(-pow((v-0.52)*4.2,2.0))*0.64
	var along_offset := lerpf(u,0.74,gather)*span
	var pleat := cos(u*TAU*6.0)*lerpf(0.069,0.039,gather)
	var hem_sag := sin(u*PI)*0.11*v*v
	return start+along*along_offset+outward*pleat+Vector3.UP*(lerpf(5.35,bottom,v)-hem_sag)

func add_valance(parent: Node3D, start: Vector3, width: float) -> void:
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 48:
		var u := float(i)/48.0
		var v := float(i+1)/48.0
		var a := start+Vector3(width*u,5.43,cos(u*TAU*12.0)*0.044)
		var b := start+Vector3(width*v,5.43,cos(v*TAU*12.0)*0.044)
		var c := Vector3(b.x,5.06-cos(v*TAU*3.0)*0.068,b.z+0.028)
		var d := Vector3(a.x,5.06-cos(u*TAU*3.0)*0.068,a.z+0.028)
		for vertex in [a,b,c,a,c,d]: cloth.add_vertex(vertex)
	cloth.generate_normals()
	var valance := mesh_node(parent,"ScallopedValance",cloth.commit(),Vector3.ZERO,"canopy_hem")
	var material: StandardMaterial3D = colors["canopy_hem"].duplicate()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	valance.material_override = material
	var shape := valance.mesh.create_trimesh_shape()
	shape.backface_collision = true
	add_collider(valance,shape,"床帘横幅")

func reading_lamp() -> void:
	var prop := group("ReadingLamp",Vector3(-7.8,0,0.10))
	var foot := turned_cylinder(prop,"LampFoot",Vector3(0,0.10,0),0.49,0.16,"walnut")
	collision_cylinder(foot,0.49,0.16,"落地灯底座")
	var pole := turned_cylinder(prop,"LampPole",Vector3(0,1.84,0),0.052,3.48,"brass")
	collision_cylinder(pole,0.052,3.48,"落地灯支架")
	var shade := turned_cylinder(prop,"LinenShade",Vector3(0,3.85,0),0.40,0.77,"cream",0.68)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fabric: StandardMaterial3D = colors["cream"].duplicate()
	fabric.emission_enabled = true
	fabric.emission = Color("c7a683")
	fabric.emission_energy_multiplier = 0.23
	shade.material_override = fabric
	var light := OmniLight3D.new()
	light.name = "WarmReadingLight"
	light.position = Vector3(0,3.55,0)
	light.light_color = Color("ffe0b8")
	light.light_energy = 0.42
	light.omni_range = 7.2
	prop.add_child(light)

func group(label: String, position: Vector3) -> Node3D:
	var parent := Node3D.new()
	parent.name = label
	parent.position = position
	detail.add_child(parent)
	return parent

func box(parent: Node3D, label: String, at: Vector3, size: Vector3, color: String, surface := "") -> MeshInstance3D:
	var cube := BoxMesh.new()
	cube.size = size
	var mesh := mesh_node(parent,label,cube,at,color)
	if not surface.is_empty():
		var shape := BoxShape3D.new()
		shape.size = size
		add_collider(mesh,shape,surface)
	return mesh

func turned_cylinder(parent: Node3D, label: String, at: Vector3, radius: float, height: float, color: String, lower := -1.0) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = lower if lower>0 else radius
	cylinder.height = height
	cylinder.radial_segments = 14
	cylinder.rings = 1
	return mesh_node(parent,label,cylinder,at,color)

func mesh_node(parent: Node3D, label: String, mesh: Mesh, at: Vector3, ink: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.position = at
	node.material_override = colors[ink]
	parent.add_child(node,true)
	return node

func collision_cylinder(parent: Node3D, radius: float, height: float, surface: String) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	add_collider(parent,shape,surface)

func add_collider(parent: Node3D, shape: Shape3D, surface: String) -> void:
	var body := StaticBody3D.new()
	body.set_meta("surface_name",surface)
	parent.add_child(body)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
