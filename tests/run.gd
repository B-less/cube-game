extends SceneTree
## Checks the open world and the driving without drawing anything.
##   godot --headless --path . -s tests/run.gd
## Leaves with code 1 when something is wrong, so the APK build stops.

const DT := 1.0 / 60.0

var map := WorldMap.new()
var bad := 0


func _init() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool, note := "") -> void:
	print("%s  %s  %s" % ["ok  " if ok else "FAIL", what, note])
	bad += int(not ok)


func _car(at: Vector3, yaw: float) -> CarPhysics:
	var c := CarPhysics.new()
	c.setup(map)
	c.place(at, yaw)
	return c


## The rules of a fight, without weapons or screens.
func _fight() -> void:
	var f := Fight.new()
	var heard := {"hurt": 0, "burst": 0, "back": 0, "close": 0}
	f.hurt.connect(func(_a: float, _f: Vector3, _s: bool) -> void: heard.hurt += 1)
	f.burst.connect(func(_by: String) -> void: heard.burst += 1)
	f.back.connect(func() -> void: heard.back += 1)
	f.close_call.connect(func(_a: Vector3, _b: Vector3, _g: float) -> void: heard.close += 1)
	_check("nobody is hurt in the city", f.damage(50.0, Vector3.ZERO) == 0.0 and heard.hurt == 0)
	f.enter()
	f.damage(70.0, Vector3.ONE)
	_check("the shield goes first", f.shield == 0.0 and f.health == 80.0)
	f.damage(NAN, Vector3.ONE)
	f.damage(-20.0, Vector3.ONE)
	_check("wrong damage does nothing", f.health == 80.0)
	for i in 480:
		f.frame(DT)
	_check("the shield returns, health does not", f.shield == Fight.SHIELD and f.health == 80.0)
	f.take("patch")
	_check("a patch heals, never too much", f.health == Fight.HEALTH)
	_check("a skill has to rest", f.use("surge") and not f.use("surge") and f.boost("speed") > 1.5)
	for i in 240:
		f.frame(DT)
	_check("and wears off", f.boost("speed") == 1.0 and f.waiting.has("surge"))
	f.incoming(Vector3(0, 2, 30), Vector3(1, 2, -30), "snap", "shard", Vector3(0, 2, 0))
	f.incoming(Vector3(0, 2, 30), Vector3(40, 2, 30), "snap", "shard", Vector3(0, 2, 0))
	_check("only a near shot is a close call", heard.close == 1)
	f.damage(500.0, Vector3.ONE, "shard")
	_check("then the player bursts, once", heard.burst == 1 and not f.standing() and f.damage(5.0, Vector3.ONE) == 0.0)
	for i in 310:
		f.frame(DT)
	_check("and comes back whole, safe for a moment", heard.back == 1 and f.health == Fight.HEALTH and f.damage(5.0, Vector3.ONE) == 0.0)


func _run() -> void:
	map.build(1)
	_fight()
	var closest := INF
	for w in map.walls_near(map.spawn):
		closest = minf(closest, map.spawn.distance_to(map.spawn.clamp(w.position, w.end)))
	_check("start is clear", closest > 6.0, "nearest wall %.0f m" % closest)

	var posts := 0
	for r in map.ramps: # nothing thin to crash into on the way to a ramp
		var way := Vector3(r.run.x, 0, r.run.y).normalized()
		for i in 24:
			for w in map.walls_near(r.a - way * float(i)):
				var off: Vector3 = w.get_center() - (r.a - way * float(i))
				posts += int(minf(w.size.x, w.size.z) < 1.0 and Vector2(off.x, off.z).length() < 3.5)
	_check("run-ups are clear of lamps and trees", posts == 0, "%d in the way" % posts)

	var up := 0
	for r in map.ramps: # every ramp must lead onto its roof
		var way := Vector3(r.run.x, 0, r.run.y).normalized()
		var c := _car(r.a - way * 7.0, atan2(way.x, way.z))
		for i in 600:
			c.step(DT, {"throttle": 0.8})
			if (c.pos - r.b).dot(way) > 2.0 and c.grounded >= 3 and absf(c.pos.y - 0.57 - r.b.y) < 0.5:
				up += 1
				break
	_check("ramps lead onto roofs", up >= map.ramps.size() - 1, "%d of %d (the long jump ramp ends in the air)" % [up, map.ramps.size()])

	for bike: bool in [false, true]: # thrown off the Core, also on a slow phone
		var sunk := 0
		var thrown := 0
		for fps: int in [60, 40, 30, 20]:
			for k in 24:
				var yaw := TAU * k / 24.0
				var out := Vector3(sin(yaw), 0, cos(yaw))
				var b := CarPhysics.new()
				b.setup(map)
				if bike:
					b.make_bike()
				b.throw_from(out * 18.0 + Vector3.UP * 43.3, yaw, 0.2 + 0.23 * (k % 4), out * 7.0)
				var deepest := INF
				for i in fps * 9:
					b.step(1.0 / fps, {"brake": 0.3})
					deepest = minf(deepest, b.pos.y - map.terrain(b.pos.x, b.pos.z))
				thrown += 1
				sunk += int(deepest < 0.1 or not b.pos.is_finite() or b.vel.length() > 3.0)
		_check(("bike" if bike else "car") + " thrown off the Core lands on the ground", sunk == 0, "%d of %d sank" % [sunk, thrown])

	var c := _car(Vector3(-69, map.ramps[0].b.y, -57), PI / 2.0)
	for i in 60:
		c.step(DT, {})
	for i in 40:
		c.step(DT, {"throttle": 1.0})
	_check("grip on a roof", c.vel.length() > 4.0, "%.1f m/s" % c.vel.length())

	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var deepest := 0.0
	var inside := 0
	var fast := 0.0
	for trip in 24: # wild driving all over the island
		var p := Vector3(rng.randf_range(-450, 420), 0, rng.randf_range(-450, 450))
		if not map._free(Vector2(p.x, p.z), 4.0):
			continue
		p.y = map.floor_at(p.x, p.z, 200.0) + 0.5
		c = _car(p, rng.randf() * TAU)
		for i in 1200:
			c.step(DT, {"throttle": 1.0 if (i / 200) % 4 < 3 else -1.0, "steer": sin(i * 0.013 + trip)})
			if c.pos.y < WorldMap.SEA - 1.0:
				break
			fast = maxf(fast, c.vel.length())
			deepest = maxf(deepest, map.terrain(c.pos.x, c.pos.z) - (c.pos.y - 0.57))
			for w in map.walls_near(c.pos):
				inside += int(minf(w.size.x, w.size.z) > 1.0 and w.grow(-0.4).has_point(c.pos))
			if not c.pos.is_finite():
				inside += 1000
				break
	_check("never sinks into the ground", deepest < 0.6, "%.2f m" % deepest)
	_check("never inside a building", inside == 0, "%d frames" % inside)
	_check("top speed is sane", fast > 25.0 and fast < 70.0, "%.0f km/h" % (fast * 3.6))

	var jump := map.ramps[map.ramps.size() - 2] # the long jump at the airfield
	c = _car(jump.a - Vector3(150, 0, 0), PI / 2.0)
	var made := false
	for i in 900:
		c.step(DT, {"throttle": 1.0})
		made = made or (c.pos.x > 15.0 and c.pos.x < 60.0 and c.grounded >= 2 and c.pos.y > 5.0)
	_check("long jump can be landed", made)
	quit(1 if bad > 0 else 0)
