extends Node3D
var m
var p
var h
var cause = ""
var message = ""
var trapped = false
var taps = 0
var silk = 0.0
var webs = []
var caught
var bird = Node3D.new()
var wings = []
var dive = "idle"
var timer = 0.0
var aim = Vector3.ZERO
const PERCH = Vector3(-4.5,3.65,-4.95)
const FOOT = Vector3(0.83,0,-2.4)

func setup(mission):
	m = mission
	setup_sound()
	p = m.player
	h = m.human
	make_web(Vector3(-.64,4.97,-2.78),PI/2)
	make_web(Vector3(2.27,2.85,3.05),0)
	make_web(Vector3(-.76,3.04,-1.20),PI/2)
	make_web(Vector3(-4.2,3.25,-5.37),0)
	make_web(Vector3(-6.22,3.28,-1.66),PI/2)
	make_web(Vector3(.91,2.86,-1.31),0)
	make_web(Vector3(-.65,5.14,-4.52),PI/2)
	add_child(bird)
	oval(bird,Vector3.ZERO,Vector3(.27,.34,.43),"16868a")
	oval(bird,Vector3(0,.145,.12),Vector3(.26,.26,.26),"ffbd36")
	oval(bird,Vector3(0,.12,.26),Vector3(.105,.1,.12),"c34e23")
	oval(bird,Vector3(0,-.04,-.27),Vector3(.13,.07,.36),"235486")
	for side in [-1,1]:
		oval(bird,Vector3(.105*side,.17,.177),Vector3.ONE*.043,"162533")
		var joint = Node3D.new()
		bird.add_child(joint)
		wings.append(joint)
		oval(joint,Vector3(.19*side,0,-.05),Vector3(.37,.065,.23),"1fbba6")
		oval(joint,Vector3(.32*side,0,-.11),Vector3(.23,.05,.15),"274892")
	oval(self,PERCH-Vector3(0,.19,.81),Vector3(.1,.1,2.05),"986744")

func oval(parent,pos,size3,c):
	var a = MeshInstance3D.new()
	var mesh = SphereMesh.new()
	mesh.radial_segments = 10
	mesh.rings = 5
	a.mesh = mesh
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(c)
	a.material_override = mat
	parent.add_child(a)
	a.position = pos
	a.scale = size3
	return a

func make_web(pos,yaw):
	var web = Node3D.new()
	add_child(web)
	web.position = pos
	web.rotation.y = yaw
	webs.append(web)
	var mesh = ImmediateMesh.new()
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("c2dce5")
	mesh.surface_begin(Mesh.PRIMITIVE_LINES,mat)
	for i in 14:
		var v = Vector3.RIGHT.rotated(Vector3.BACK,TAU*i/14)
		mesh.surface_add_vertex(Vector3.ZERO)
		mesh.surface_add_vertex(v*.84)
		for j in range(1,7):
			mesh.surface_add_vertex(v*j*.125)
			mesh.surface_add_vertex(v.rotated(Vector3.BACK,TAU/14)*j*.125)
	mesh.surface_end()
	var lines = MeshInstance3D.new()
	lines.mesh = mesh
	web.add_child(lines)
	var spider = Node3D.new()
	spider.name = "Spider"
	web.add_child(spider)
	oval(spider,Vector3.ZERO,Vector3(.155,.21,.14),"271b30")
	oval(spider,Vector3(0,-.1,0),Vector3(.11,.1,.115),"b53926")
	for side in [-1,1]:
		for i in 4:
			var leg = oval(spider,Vector3(side*.108,(i-1.5)*.059,0),Vector3(.19,.022,.024),"221628")
			leg.rotation.z = side*(i-1.5)*.44

var immune = 0.0
var stun = 0.0
var alert = 0.0
var delay = 0.0
var extraction = false
var pursuit = 0.0
var origin = Vector3.ZERO
var patrol = 0
var clock = 0.0
var spider_target
var snap = 0.0
var attacks = 0
const STOPS = [Vector3(1.14,4.05,-2.44), Vector3(1,4.8,1.4), Vector3(-4.7,4.85,-.6), PERCH]

func reset():
	near_bird = false
	for channel in effects: channel.stop()
	cause = ""
	message = ""
	trapped = false
	immune = 0
	stun = 0
	alert = 0
	delay = 0
	extraction = false
	spider_target = null
	snap = 0
	clock = 0
	attacks = 0
	for web in webs:
		web.show()
		web.get_node("Spider").position = Vector3(0,.54,0)
	patrol = 0
	bird.position = STOPS[0]
	dive = "idle"
	timer = 3
	pursuit = 0
	m.orbit.camera.h_offset = 0

func clear_line(a,b):
	var query = PhysicsRayQueryParameters3D.create(a,b,1,[p.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func damage(direction,reason):
	if immune>0 or trapped or not m.is_running(): return
	m.health -= 1
	if m.health<=0:
		cause = reason
		m.finish("dead")
		return
	if p.resting: p._take_off()
	p._clear_lift()
	p.velocity = direction.normalized()*5.6
	stun = .6
	immune = 2
	m.sampling = false
	m.carried *= .8
	p.stamina = maxf(0,p.stamina-30)
	sound([155,72,49,990])
	print("FIRST_HIT ",reason)

func tick(dt):
	clock += dt
	immune = maxf(0,immune-dt)
	stun = maxf(0,stun-dt)
	m.orbit.camera.h_offset = sin(clock*85)*stun*.085
	message = ""
	var pos = p.global_position
	if trapped:
		silk -= dt
		if Input.is_action_just_pressed("ascend"):
			taps += 1
			effect("pluck",1,0.82+taps*.065)
		caught.get_node("Spider").position = Vector3(0,.54,0).lerp(caught.to_local(pos),1-silk/3)
		message = "蛛网！连按空格  %d / 8    %.1f 秒" % [taps,silk]
		if taps >= 8:
			trapped = false
			caught.hide()
			effect("tear",2)
			print("ESCAPED")
			p.stamina = maxf(0,p.stamina-25)
			message = "挣脱成功 · 体力 -25"
		elif silk<=0:
			cause = "被蜘蛛捕食"
			m.health = 0
			m.finish("dead")
		return
	if immune<=0: check_webs(dt,pos)
	if not trapped: fly_bird(dt,pos)
	if immune>0: message = "受击保护 %.1f 秒 · 仅剩一次机会" % immune
	elif message=="" and p.stamina<30 and not p.resting: message = "体力不足 · 靠近表面按住 E"

func check_webs(dt,pos):
	snap -= dt
	for web in webs:
		if not web.visible: continue
		var local = web.to_local(pos)
		var spider = web.get_node("Spider")
		var near = absf(local.z)<.5 and local.length()<.91 and clear_line(pos,spider.global_position)
		if near and snap<=0 and spider_target==null and dive=="idle":
			snap = .6
			spider_target = web
			effect("skitter",1)
		var grab = absf(local.z)<.11 and local.length()<.8
		if spider_target==web:
			message = "蜘蛛扑击 · 远离网面"
			spider.position = Vector3(0,.54,0).lerp(local.limit_length(.9),smoothstep(.23,0,snap))
			if snap<=0:
				grab = grab or near
				spider_target = null
				snap = 2
		else: spider.position = spider.position.move_toward(Vector3(.23*sin(clock),.38+.1*cos(clock*2),0),dt*.64)
		if grab:
			if p.resting: p._take_off()
			print("WEB ",web.position)
			trapped = true
			caught = web
			effect("stick",2)
			if dive in ["warn","strike"]: dive = "return"
			timer = maxf(2.0,timer)
			spider_target = null
			taps = 0
			silk = 3
			p.velocity = Vector3.ZERO
			p._clear_lift()
			message = "蛛网！连按空格挣脱"
			return

func fly_bird(dt,pos):
	timer -= dt
	pursuit -= dt
	for i in 2: wings[i].rotation.z = (1 if i else -1)*sin(clock*30)*.91
	var distance = pos.distance_to(bird.position)
	if distance>4.6: near_bird = false
	if not near_bird and distance<3.8 and clear_line(bird.position,pos):
		near_bird = true
		effect("call",0)
	var dest = bird.position
	match dive:
		"idle":
			dest = STOPS[patrol]
			if extraction:
				match str(m.exit_marker.name):
					"Window": dest = Vector3(-1.96,5.18,-3.30)
					"Shelf": dest = Vector3(-3.9,3.7,-.52)
					"Door": dest = Vector3(1.25,3.18,1.62)
			if not clear_line(bird.position,dest):
				dest = Vector3(bird.position.x,5.43,bird.position.z) if bird.position.y<5.3 else Vector3(dest.x,5.43,dest.z)
			if bird.position.distance_to(dest)<.15 and pursuit<=0:
				patrol = (patrol+1)%4
				pursuit = 1.4
			if pos.y>.7 and pos.distance_to(h.forearm_target.global_position)>1.45 and timer<=0 and immune<=0 and h.state<2 and spider_target==null and pos.distance_to(bird.position)<4 and clear_line(bird.position,pos):
				dive = "warn"
				effect("alarm",0)
				origin = bird.position
				aim = pos
				timer = 1.5
				attacks += 1
				print("BIRD_WARN ",pos)
		"warn":
			if timer>.8 and clear_line(origin,pos): aim = pos
			message = "鸟盯上你了…" if timer>.8 else "快闪！"
			if timer<=0:
				dive = "strike"
				effect("wings",3)
		"strike":
			dest = aim
			if bird.position.distance_to(pos)<.21 and clear_line(bird.position,pos):
				damage((aim-origin).normalized()+Vector3.UP*.32,"被鸟击中")
				dive = "return"
			elif bird.position.distance_to(aim)<.04: dive = "return"
		"return":
			dest = origin
			if bird.position.distance_to(origin)<.05:
				dive = "idle"
				timer = 5 if extraction else 6
	var step = bird.position.move_toward(dest,dt*(4.5 if dive=="strike" else 2.8))
	if step!=bird.position:
		bird.rotation.y = atan2(dest.x-bird.position.x,dest.z-bird.position.z)
		if clear_line(bird.position,step): bird.position = step
		elif dive=="strike": dive = "return"
		else:
			patrol = (patrol+1)%4
			dive = "idle"

var music = AudioStreamPlayer.new()
var buzz = AudioStreamPlayer.new()
var cue = AudioStreamPlayer.new()
var previous = ""
var best = 0
var summary = ""

func tone(notes,seconds,looping):
	var wav = AudioStreamWAV.new()
	wav.mix_rate = 16000
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	var data = PackedByteArray()
	var size = int(seconds*16000)
	data.resize(size*notes.size()*2)
	for j in notes.size():
		for i in size:
			var t = i/16000.0
			var phase = TAU*notes[j]*t
			var env = 1.0 if notes.size()==1 else minf(1,t*85)*exp(-6*t/seconds)
			data.encode_s16(2*(j*size+i),int(env*13500*(sin(phase)+.32*sin(phase*2)+.15*sin(phase*3))))
	wav.data = data
	if looping:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = size*notes.size()
	return wav

func setup_sound():
	for volume in [-3,-11,-5,-7]:
		var channel = AudioStreamPlayer.new()
		add_child(channel)
		channel.volume_db = volume
		effects.append(channel)
	for key in ["call","alarm","wings","stick","pluck","tear","skitter"]:
		clips[key] = synth(key)
	for channel in [music,buzz,cue]: add_child(channel)
	music.stream = tone([110,220,330,165,110,262,220,165,98,196,294,147,82,165,247,196],.32,true)
	music.volume_db = -15
	buzz.stream = tone([360],.1,true)
	buzz.volume_db = -19
	cue.volume_db = -10
	var cfg = ConfigFile.new()
	if FileAccess.file_exists("user://chase.cfg") and cfg.load("user://chase.cfg")==OK:
		best = cfg.get_value("record","points",0)

func sound(notes):
	cue.stream = tone(notes,.115,false)
	cue.play()

func _process(_delta):
	for channel in effects: channel.stream_paused = not m.is_running()
	if not m.is_running():
		music.stop()
		buzz.stop()
		previous = ""
		return
	if not music.playing: music.play()
	music.pitch_scale = 1.42 if extraction or m.remaining<20 else 1.0
	if trapped or p.resting or stun>0: buzz.stop()
	elif not buzz.playing: buzz.play()
	buzz.pitch_scale = .86+p.velocity.length()*.13+(sin(clock*30)*.09 if p.stamina<15 else 0.0)
	buzz.volume_db = -16 if p.boosting else -19
	var key = "danger" if trapped or h.state==3 or dive=="warn" else ("sample" if m.sampling else "flight")
	if key!=previous and stun<=0:
		if key=="danger" and h.state==3: sound([740,990,740])
		elif key=="sample": sound([330,494])
		previous = key

func score(success):
	m.orbit.camera.h_offset = 0
	var points = roundi(m.delivered*10+m.remaining*5) if success else 0
	if points>best:
		best = points
		var cfg = ConfigFile.new()
		cfg.set_value("record","points",points)
		cfg.save("user://chase.cfg")
	summary = "本局 %d 分　最高 %d 分" % [points,best]
	sound([330,494,660,988] if success else [220,165,98])

func _exit_tree():
	for channel in [music,buzz,cue]+effects:
		channel.stop()
		channel.stream = null

var near_bird = false
var effects = []
var clips = {}

func effect(key,slot,pitch=1.0):
	var channel = effects[slot]
	channel.pitch_scale = pitch
	channel.stream = clips[key]
	channel.play()

# Frequency sweeps for the bird, damped strings and filtered noise for silk.
func synth(key):
	var rng = RandomNumberGenerator.new()
	rng.seed = 523
	var wav = AudioStreamWAV.new()
	wav.mix_rate = 24000
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	var length = {"call":.62,"alarm":.81,"wings":.39,"stick":.32,"pluck":.095,"tear":.36,"skitter":.30}[key]
	var data = PackedByteArray()
	data.resize(2*int(length*wav.mix_rate))
	var phase = 0.0
	var low = 0.0
	for i in data.size()/2:
		var t = float(i)/wav.mix_rate
		var u = t/length
		var noise = rng.randf_range(-1,1)
		low = lerpf(low,noise,.28)
		var v = 0.0
		match key:
			"call","alarm":
				var n = t/(.31 if key=="call" else .27)
				var x = fmod(n,1.0)
				var freq = 1650+440*floor(n)+975*sin(PI*x*1.44)+115*sin(t*195)
				phase += TAU*freq/wav.mix_rate
				v = pow(maxf(0,sin(PI*minf(x/.76,1))),.65)*(.65*sin(phase)+.21*sin(2*phase)+.08*noise)
			"wings": v = low*pow(sin(PI*u*3),2)*1.6
			"skitter": v = noise*exp(-10*fmod(u*5,1.0))*.68
			"tear": v = (noise*.54+low*.35)*exp(-3*u)*(.5+.5*absf(sin(87*u)))
			_:
				phase += TAU*(130+850*exp(-6*u))/wav.mix_rate
				v = (.66*sin(phase)+.2*sin(phase*2.04)+low*.42)*exp(-4*u)
		data.encode_s16(i*2,int(32000*clampf(v,-1,1)*minf(1,t*600)*minf(1,(length-t)*200)))
	wav.data = data
	return wav
