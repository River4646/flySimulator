extends SceneTree
var errors = 0
func check(ok,label):
	print(label, " ",ok)
	if not ok: errors += 1
func _initialize(): run.call_deferred()
func run():
	var r=load("res://scenes/main.tscn").instantiate()
	root.add_child(r)
	await physics_frame
	var m=r.get_node("Mission")
	var a=m.hunt
	var p=m.player
	m.start_run()
	p.global_position=Vector3(0,3,0)
	for i in 60: p._physics_process(1.0/60)
	check(abs(p.stamina-94)<.01,"flight")
	m.carried=100
	m._physics_process(.016)
	check(a.extraction and m.remaining==45,"45 seconds")
	m._on_human_hit()
	check(m.health==1 and m.carried==80 and p.velocity.length()>5 and abs(p.stamina-64)<.1,"first hit")
	m._on_human_hit()
	check(m.health==1,"immunity")
	a.tick(2.1)
	a.damage(Vector3.UP,"bird")
	check(m.health==0 and m.delivered==0,"shared life")
	m.restart_run()
	m.start_run()
	check(m.health==2 and not a.extraction and a.immune==0,"restore")
	p.global_position=a.webs[0].position
	a.tick(.02)
	check(a.trapped,"web")
	check(not m.human.skin.get_node("SamplingSkinTint").visible,"bare skin")
	check(a.effects[2].stream==a.clips.stick,"sticky cue")
	for i in 8:
		Input.action_press("ascend")
		await physics_frame
		Input.action_release("ascend")
		await physics_frame
	check(a.effects[1].stream==a.clips.pluck and a.effects[2].stream==a.clips.tear,"struggle and escape cues")
	check(not a.trapped and p.stamina<=75,"escape")
	p.global_position=a.webs[1].position
	a.tick(.02)
	a.tick(3.1)
	check(m.health==0,"spider")
	m.restart_run()
	m.start_run()
	p.global_position=a.bird.position+Vector3.RIGHT*.6
	a.timer = 0
	for i in 120:
		if m.is_running(): a.tick(1.0/60)
	check(m.health==1,"bird")
	m.restart_run()
	m.start_run()
	p.global_position=a.bird.position+Vector3.RIGHT*.6
	a.timer = 1
	a.tick(.01)
	check(a.effects[0].stream==a.clips.call,"near bird call")
	a.timer = 0
	a.tick(.01)
	check(a.effects[0].stream==a.clips.alarm,"bird alarm")
	check(a.dive=="warn","warning")
	for i in 51: a.tick(1.0/60)
	p.global_position=Vector3(0,3,0)
	for i in 160: a.tick(1.0/60)
	check(a.dive=="idle" and m.health==2,"dodge")
	m.carried=110
	p.global_position=m.beacon.global_position
	Input.action_press("extract")
	await physics_frame
	await physics_frame
	Input.action_release("extract")
	check(m.delivered==110,"exit")
	r.queue_free()
	await process_frame
	await create_timer(.45).timeout
	quit(errors)
