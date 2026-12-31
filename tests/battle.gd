extends SceneTree
## Real fights in the Breakfield: weapons, Shards, vehicles, bursting and the portals.
##   godot --headless --fixed-fps 60 --path . -s tests/battle.gd

var g
var v: BattleView
var f: Fight
var c: Combat
var good := 0
var bad := 0


func _init() -> void:
	go.call_deferred()


func _check(what: String, ok: bool, note := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, note])
	good += int(ok)
	bad += int(not ok)


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _until(ok: Callable, n: int) -> bool:
	for i in n:
		if ok.call():
			return true
		await process_frame
	return ok.call()


func _touch(id: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.position = p
	e.pressed = down
	g.hud._input(e)


func _look(at: Vector3) -> void:
	var d: Vector3 = at - v.eye
	g.cam_yaw = atan2(d.x, d.z)
	g.cam_pitch = -atan2(d.y, Vector2(d.x, d.z).length())


## Everyone sleeps, except when a check wakes one.
func _calm() -> void:
	for s in c.shards.all:
		s.looked = 9999.0
		s.foe = -2
		s.wait = 9999.0


## A place with a free view of at least 30 m, and that direction.
func _open() -> Vector3:
	for spot in Breakfield.starts():
		g.pos = spot
		await _wait(3)
		for i in 24:
			var d := Vector3(sin(i * TAU / 24), 0.03, cos(i * TAU / 24)).normalized()
			if c.wall(v.eye, d, 40.0) > 30.0:
				return d
	return Vector3.ZERO


func _dummy(i: int, at: Vector3) -> Shards.Shard:
	var s := c.shards.all[i]
	s.pos = at
	s.home = at - Vector3.UP * 1.6
	s.vel = Vector3.ZERO
	s.health = s.most
	return s


func go() -> void:
	var save := "user://test_battle.cfg"
	DirAccess.remove_absolute(save)
	g = load("res://game/main.tscn").instantiate()
	g.parts.save_path = save
	root.add_child(g)
	v = g.battle
	f = v.fight
	c = g.combat
	await _wait(30)
	# ---- the way in
	_check("no weapon and no enemy in the city", not f.on and not c.visible and g.runner._weapon == "")
	g.pos = Portal.CITY + Vector3(4.0, 0, 0)
	g.cam_yaw = -PI / 2.0
	await _wait(5)
	g.hud.stick = Vector2(0, 1)
	_check("walking into the portal leads to the Breakfield", await _until(func() -> bool: return Breakfield.has_point(g.pos), 240))
	g.hud.stick = Vector2.ZERO
	await _wait(100)
	_check("on solid ground, clear of walls", absf(g.pos.y - Breakfield.ground(g.pos.x, g.pos.z)) < 0.1 and g._bump(g.pos, 0.4).distance_to(g.pos) < 0.01 and f.on and g.portal._rest <= 0.0)
	_check("the weapon is out", c.weapons._mine["snap"].visible and v.rig.visible)
	_calm()
	var ahead: Vector3 = await _open()
	_check("there is an open view", ahead != Vector3.ZERO)
	# ---- every weapon
	var side := Vector3(ahead.z, 0, -ahead.x).normalized()
	for id: String in Weapons.SPECS:
		f.weapon = id
		await _wait(40)
		_calm()
		var s := _dummy(0, v.eye + ahead * (2.2 if id == "breaker" else 8.0))
		_look(s.pos)
		await _wait(2)
		var had := s.health
		_touch(1, v.screen.point("fire"), true)
		var hurt := await _until(func() -> bool: return s.health < had, 40)
		_touch(1, v.screen.point("fire"), false)
		_check(id + " hits what it is aimed at", hurt, "%.0f damage" % (had - s.health))
		s = _dummy(0, v.eye + ahead * 8.0 + side * 5.0)
		had = s.health
		_look(v.eye + ahead * 8.0)
		v.pressed = true
		await _wait(60)
		_check(id + " misses what is beside it", s.health == had)
	# ---- rate, walls, far away
	f.weapon = "snap"
	await _wait(40)
	var shots := [0]
	var count := func(_a: Vector3, _b: Vector3, _w: String, by: String) -> void: shots[0] += int(by == "me")
	f.shot.connect(count)
	_touch(1, v.screen.point("fire"), true)
	await _wait(120)
	_touch(1, v.screen.point("fire"), false)
	_check("Snap keeps its rate while held", absi(shots[0] - 15) <= 2, "%d shots in 2 s" % shots[0])
	var box: AABB = g.world.field.cover[0]
	var mid := box.get_center()
	_check("walls stop shots", c.wall(mid + Vector3(box.size.x + 3.0, 0, 0), Vector3.LEFT, 50.0) < box.size.x + 3.0 and c.blocked(mid + Vector3(box.size.x + 3.0, 0, 0), mid - Vector3(box.size.x + 3.0, 0, 0)))
	_check("the ground stops shots", c.wall(v.eye, Vector3(0.5, -0.8, 0.1).normalized(), 50.0) < 4.0)
	# ---- breaking one
	g.bits.clear()
	g.parts.carried = 0
	var one := _dummy(1, v.eye + ahead * 9.0)
	f.weapon = "needle"
	f.broken = 0
	await _wait(100)
	_look(one.pos)
	await _wait(2)
	v.pressed = true
	_check("Needle breaks a Shard in one hit", await _until(func() -> bool: return one.health <= 0.0, 10) and f.broken == 1)
	_check("it leaves bits", g.bits.all.size() == Shards.WORTH)
	one.rest = 0.1
	_check("another one comes, not beside the player", await _until(func() -> bool: return one.health > 0.0, 60) and one.pos.distance_to(v.eye) > 25.0)
	# ---- they fight back
	_calm()
	var s := _dummy(2, v.eye + ahead * 14.0)
	s.looked = 0.0
	s.wait = 0.5
	f.safe = 0.0
	_check("a Shard sees the player and shoots", await _until(func() -> bool: return f.shield < Fight.SHIELD, 900), "%.0f shield" % f.shield)
	_calm()
	var rush := _dummy(9, v.eye + ahead * 12.0)
	rush.looked = 0.0
	rush.wait = 0.5
	f.shield = Fight.SHIELD
	_check("a gold one rushes in", await _until(func() -> bool: return rush.pos.distance_to(v.eye) < 3.2, 400))
	_check("and strikes", await _until(func() -> bool: return f.shield < Fight.SHIELD, 300))
	_calm()
	rush.health = 0.0
	rush.rest = 9999.0
	# a wall between them
	var hide := _dummy(3, mid + Vector3(0, 0, 0))
	hide.pos = Vector3(mid.x + box.size.x * 0.5 + 6.0, box.position.y + 2.6, mid.z)
	_check("they do not see through walls", not c.wall(hide.pos, Vector3.LEFT, 30.0) >= 30.0)
	# ---- bursting
	g.bits.clear()
	g.parts.carried = 31
	f.safe = 0.0
	c.hurt(500.0, v.eye + ahead * 5.0, "shard")
	_check("at zero the player bursts and half the bits spill", not f.standing() and g.parts.carried == 16 and g.bits.all.reduce(func(sum: int, b: Bits.Bit) -> int: return sum + b.worth, 0) == 15)
	_check("and is back after five seconds, whole", await _until(func() -> bool: return f.standing(), 330) and f.health == Fight.HEALTH and Breakfield.has_point(g.pos))
	c.hurt(50.0, v.eye, "shard")
	_check("safe for a moment", f.health == Fight.HEALTH and f.shield == Fight.SHIELD)
	# ---- vehicles
	_calm()
	g.pos = Breakfield.at(Breakfield.PAD)
	g.pick("car")
	g.adopt("car", Breakfield.at(Breakfield.PAD + Vector2(0, -16)) + Vector3.UP * 0.6, Basis.IDENTITY, Vector3(0, 0, 14), 1.0, false, "test")
	await _until(func() -> bool: return g.me == g.Me.DRIVE, 60)
	g.body.vel = Vector3(0, 0, 14)
	var r := _dummy(4, g.body.pos + Vector3(0, 1.0, 12.0))
	_check("a car breaks a Shard", await _until(func() -> bool: return r.health <= 0.0, 90))
	_check("no weapon in the car", g.runner._weapon == "")
	f.safe = 0.0
	c.hurt(40.0, g.body.pos + Vector3.RIGHT * 9.0, "shard")
	_check("the car takes the damage, not the driver", c.hull < Combat.HULL.car and f.health == Fight.HEALTH)
	c.hurt(200.0, g.body.pos + Vector3.RIGHT * 9.0, "shard")
	_check("a broken car flies apart", g.wrecked and g.me == g.Me.FOOT)
	await _until(func() -> bool: return g.it == g.It.POCKET, 200)
	# ---- the way out
	_calm()
	var gate: Vector3 = g.portal.gates[1].at
	g.pos = gate + Vector3(4.0, 0, 0)
	g.cam_yaw = -PI / 2.0
	await _wait(5)
	g.hud.stick = Vector2(0, 1)
	_check("the other portal leads home", await _until(func() -> bool: return g.pos.x < 400.0, 240))
	g.hud.stick = Vector2.ZERO
	await _wait(4)
	_check("and the city is safe again", not f.on and g.runner._weapon == "" and g.hud.visible and g.runner.visible and not c.visible)
	c.hurt(50.0, Vector3.ZERO, "shard")
	_check("nobody is hurt there", f.health == Fight.HEALTH)
	print("%d good, %d bad" % [good, bad])
	DirAccess.remove_absolute(save)
	quit(int(bad > 0))
