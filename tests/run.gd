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


func _run() -> void:
	map.build(1)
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
