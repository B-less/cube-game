extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tests/breakfield.gd
var g
var count := 0
var bad := 0


func _init() -> void:
	call_deferred("go")


func check(ok: bool, label: String) -> void:
	count += 1
	if not ok: bad += 1
	print("PASS " if ok else "FAIL ", label)


func touch(id: int, p: Vector2, down := true) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.position = p
	e.pressed = down
	g.hud._input(e)


func go() -> void:
	g = load("res://game/main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	var v: BattleView = g.battle
	v.preview = true # these check the screens, with a pretend battle
	var f := v.fight
	var h := v.screen
	var m: WorldMap = g.world.map
	var field: Breakfield = g.world.field
	var home: Sky = g.look.env.sky
	var hud: Hud = g.hud
	await process_frame
	check(not Breakfield.has_point(g.pos) and not f.on, "city is safe")
	var clear := true
	var points := Breakfield.starts() + Breakfield.shard_spots()
	for pair: Vector2 in Breakfield.STORES: points.append(Breakfield.at(pair))
	for p in points:
		if not Breakfield.has_point(p) or absf(m.floor_at(p.x, p.z, 100) - p.y) > .01 or p.y <= WorldMap.SEA or g._bump(p, .4).distance_to(p) > .01:
			print("bad location ", p)
			clear = false
	check(clear and Breakfield.starts().size() >= 8 and Breakfield.shard_spots().size() >= 12, "starts, Shards and drops are on clear ground")
	var prev := m.height(450, 80)
	for x in range(451, 776):
		var y := m.height(x, 80)
		if y < 0 or absf(y - prev) > .25 or g._bump(Vector3(x, y, 80), 1.6).x != x: clear = false
		prev = y
	check(clear, "clear 312 m bridge from the quay")
	var sheet: Variant = field._ruin[1].get_shader_parameter("surfaces") if field._ruin.size() == 2 else null
	check(sheet is TextureLayered and sheet.get_layers() == 12 and field._ruin[1].get_shader_parameter("relief") is TextureLayered, "photo surfaces are cut into layers")
	var takes: Dictionary = g.sounds._clips
	check(["step", "dirt", "crash", "shot_snap", "shot_scatter", "shot_needle", "shot_shard", "draw", "impact", "far", "flyby", "bit"].all(func(id: String) -> bool: return takes.get(id, []).size() >= 2), "recorded sounds, several takes of each")
	var furthest := 0.0
	var far := Vector2.ZERO
	# Mark distances locally, including all cover within 20 m of each metre sample.
	var distances := PackedFloat32Array()
	distances.resize(357 * 357)
	distances.fill(400)
	for obstacle in field.cover:
		var c := Vector2(obstacle.get_center().x - 900, obstacle.get_center().z)
		var half := Vector2(obstacle.size.x, obstacle.size.z) * .5
		for z in range(maxi(-178, floori(c.y - half.y) - 20), mini(179, ceili(c.y + half.y) + 21)):
			for x in range(maxi(-178, floori(c.x - half.x) - 20), mini(179, ceili(c.x + half.x) + 21)):
				var n := (z + 178) * 357 + x + 178
				var d := ((Vector2(x, z) - c).abs() - half).max(Vector2.ZERO)
				distances[n] = minf(distances[n], d.length_squared())
	for x in range(-178, 179):
		for z in range(-178, 179):
			if x * x + z * z > 178 * 178: continue
			var d := distances[(z + 178) * 357 + x + 178]
			if d > 225: print("gap ", x, " ", z)
			if d > furthest:
				furthest = d
				far = Vector2(x, z)
	print("Farthest sample from cover ", sqrt(furthest), " at ", far)
	check(sqrt(furthest) <= 15.0, "cover within 15 m on 1 m sample grid")
	g.menu.field_pressed.emit()
	g._process(.016)
	check(f.on and v.foot and v.first and v.rig.visible and not g.runner.visible and g.look.env.sky != home, "entry switches eyes and sky")
	check(v.aim()[0].distance_to(g.cam.position) < .01 and v.aim()[1].dot(-g.cam.basis.z) > .999, "eye ray matches reticle")
	touch(0, Vector2(123, 469))
	touch(1, h.point("fire"))
	touch(2, h.point("scope"))
	touch(3, h.point("one"))
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = Vector2(123, 403)
	hud._input(e)
	e.index = 1
	e.position = h.point("fire") + Vector2(10, 7)
	hud._input(e)
	g._process(.016)
	check(v.trigger and v.sighted and hud.stick.y > .6 and f.boost("speed") > 1 and g.cam_yaw < PI / 2, "four fingers move, aim, fire and use a skill")
	touch(2, Vector2.ZERO, false)
	g._process(.016)
	check(v.trigger and not v.sighted and hud.stick.y > .6, "a released finger leaves others alone")
	touch(1, Vector2.ZERO, false)
	touch(0, Vector2.ZERO, false)
	touch(3, Vector2.ZERO, false)
	h.job(h.point("swap"))
	check(f.weapon == "scatter", "swap cycles the placeholder")
	h.job(h.point("camera"))
	g._process(.016)
	check(not v.first and g.runner.visible and not v.rig.visible, "third person")
	var box: AABB = field.cover[0]
	var a := Vector3(box.position.x - 1, box.position.y + 4, box.get_center().z)
	var stop := v.pull_back(a, a + Vector3.RIGHT * 4)
	check(stop.x < box.position.x - .1 and stop.x > a.x, "camera sweep stops short of tower")
	h.job(h.point("gear"))
	h.job(h._choice(2))
	h.job(h.point("calm"))
	h.job(h.point("done"))
	check(v.reduced() and v.powers.chosen == ["lift", "brace"] and not h.choosing, "choose a unique pair and reduce effects")
	f.incoming(v.eye + Vector3.LEFT * 9, v.eye + Vector3.RIGHT * 8, "snap", "demo", v.eye)
	f.landed(v.eye, 10, false)
	f.damage(80, v.eye + Vector3.LEFT)
	check(h.whizz > 0 and h.cracked > 0 and h.confirmed > 0 and v.lines[0].visible, "trails, close call, shield and confirmation")
	v.powers.use(1, g)
	check(f.shield == 24 and not f.use("brace"), "brace respects cooldown")
	for drop in v.powers.drops.slice(0, 5):
		f.health = 50
		f.shield = 1
		v.powers.frame(.016, drop.p, true)
		check(drop.wait > 0 and not drop.obj.visible, "take "+drop.id)
	check(f.boost("rate") > 1 and f.boost("damage") > 1, "multipliers exposed to Fight")
	f.damage(500, v.eye)
	check(f.out == 5 and not v.trigger, "five-second return and no held fire")
	for i in 301: f.frame(1.0 / 60)
	check(f.standing() and f.safe > 0 and Breakfield.has_point(g.pos), "back on island")
	g.pos = Breakfield.starts()[0]
	v.powers.use(0, g)
	check(g.vel.y > 10 and f.waiting.has("lift"), "glider lift from ground")
	g.vel = Vector3.ZERO
	v.powers.chosen[0] = "mend"
	f.health = 28
	v.powers.use(0, g)
	check(f.health == 50 and f.waiting.has("mend"), "mend heals once")
	g.me = g.Me.DRIVE
	g.body.pos = g.pos + Vector3.UP
	v.frame(.016)
	check(f.on and not v.foot and not v.rig.visible and g.cam.near > .1, "vehicle keeps normal camera and controls")
	g.me = g.Me.FOOT
	g.pos = Vector3(899, -6, 190)
	g._out_of_water()
	check(Breakfield.has_point(g.pos), "water rescue on island")
	g.pos = Vector3(662, 1, 80)
	g._process(.016)
	check(not f.on and not h.visible and g.look.env.sky == home and not v.rig.visible, "leaving restores the safe view")
	g.restart()
	g._process(.016)
	check(not f.on and hud.visible and g.runner.visible, "city after restart")
	for i in 200:
		if not g.world.loading(): break
		await process_frame
	# Give the dummy audio thread time to finish the flyby even at uncapped test speed.
	OS.delay_msec(300)
	for sound: AudioStreamPlayer in g.sounds.get_children(): sound.stop()
	OS.delay_msec(90)
	for i in 8: await process_frame
	g.queue_free()
	for i in 6: await process_frame
	print(count - bad, "/", count, " Breakfield checks")
	quit(int(bad > 0))
