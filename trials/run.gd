extends SceneTree
## Scores the entries of one AI. Same tests, same numbers, for everybody.
##   godot --headless --path . -s trials/run.gd -- claude
##   godot --headless --path . -s trials/run.gd -- gpt
## Writes trials/scores/auto_<name>.json. Each part gives up to 60 points here;
## the other AI gives up to 40 more by reading the code (see TRIALS.md).

const World := preload("res://trials/shared/test_world.gd")
const Parts := preload("res://trials/shared/car_parts.gd")
const DT := 1.0 / 60.0

var who := "claude"
var rows: Array[Dictionary] = []


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		who = args[0]
	var report := {"entry": who, "godot": Engine.get_version_info().string}
	for part: String in ["physics", "map", "forming"]:
		rows = []
		var path := "res://trials/%s/%s.gd" % [who, part]
		var script: GDScript = load(path) if FileAccess.file_exists(path) else null
		if script and script.can_instantiate():
			call("_test_" + part, script)
		else:
			_mark("entry loads", 60, false, "missing or does not compile: " + path)
		var total := 0.0
		for r in rows:
			total += r.points
		report[part] = {"score": snappedf(total, 0.1), "out_of": 60, "tests": rows}
		print("\n%s / %s: %.1f of 60" % [who, part, total])
		for r in rows:
			print("  %4.1f/%-4.0f %-34s %s" % [r.points, r.max, r.test, r.note])
	var f := FileAccess.open("res://trials/scores/auto_%s.json" % who, FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  ") + "\n")
	quit()


func _mark(test: String, points: float, got: Variant, note := "") -> void:
	var share := clampf(float(got), 0.0, 1.0)
	if is_nan(share):
		share = 0.0
	rows.append({"test": test, "max": points, "points": snappedf(points * share, 0.1), "note": note})


## 1 inside the good range, falling to 0 over `soft` outside it.
func _range(v: float, lo: float, hi: float, soft: float) -> float:
	if not is_finite(v):
		return 0.0
	return clampf(1.0 - maxf(lo - v, v - hi) / soft, 0.0, 1.0)


# ------------------------------------------------------------------ physics
func _car(script: GDScript, kind := "flat", walls: Array[AABB] = []) -> RefCounted:
	var w := World.new()
	w.kind = kind
	w.walls = walls
	var car: RefCounted = script.new()
	car.setup(w)
	car.place(Vector3.ZERO, 0.0)
	return car


func _drive(car: RefCounted, seconds: float, input := {}) -> Dictionary:
	for i in int(seconds / DT):
		car.step(DT, input)
	return car.state()


func _ok(s: Dictionary) -> bool:
	return s.pos.is_finite() and s.velocity.is_finite() and s.basis.y.y > 0.8


func _test_physics(script: GDScript) -> void:
	var car := _car(script)
	car.place(Vector3(0, 1.5, 0), 0.4)
	var s := _drive(car, 2.0)
	var settled: bool = _ok(s) and s.velocity.length() < 0.1 and absf(s.pos.y) < 0.15
	_mark("drops and settles in 2 s", 8, settled, "speed %.3f, height %.3f" % [s.velocity.length(), s.pos.y])

	var reach: Array[float] = []
	var upright := true
	for power: float in [0.2, 0.5, 0.8]:
		car = _car(script)
		car.throw_from(Vector3(0, 1.5, 0), 0.0, power, Vector3(0, 0, 8))
		var down := 99.0
		for i in 150:
			car.step(DT, {})
			if car.state().wheels_on_ground >= 3 and down > 90.0:
				down = i * DT
				reach.append(car.state().pos.z)
		upright = upright and down < 2.5 and _ok(car.state())
	var further: bool = reach.size() == 3 and reach[0] + 1.0 < reach[1] and reach[1] + 1.0 < reach[2]
	_mark("fair throws land on wheels", 8, 0.6 * float(upright) + 0.4 * float(further), "landed at %s m" % str(reach.map(func(v: float) -> float: return snappedf(v, 0.1))))

	car = _car(script)
	var t100 := 99.0
	for i in 900:
		car.step(DT, {"throttle": 1.0})
		if car.state().velocity.length() >= 27.8:
			t100 = i * DT
			break
	_mark("0 to 100 km/h in 3 to 7 s", 6, _range(t100, 3.0, 7.0, 4.0), "%.2f s" % t100)

	var from: Vector3 = car.state().pos
	var stop := 0.0
	for i in 600:
		car.step(DT, {"brake": 1.0})
		if car.state().velocity.length() < 0.3:
			break
	s = car.state()
	stop = s.pos.distance_to(from)
	var straight: float = 1.0 - clampf(absf(rad_to_deg(s.basis.z.signed_angle_to(Vector3.BACK, Vector3.UP))) / 10.0, 0.0, 1.0)
	_mark("brakes straight, under 45 m", 6, _range(stop, 5.0, 45.0, 30.0) * straight * float(s.velocity.length() < 0.5), "%.1f m" % stop)

	car = _car(script)
	_drive(car, 1.8, {"throttle": 0.8})
	var turned := 0.0
	var far := 0.0
	var last: Vector3 = car.state().basis.z
	for i in 240:
		var v: float = car.state().velocity.length()
		car.step(DT, {"throttle": clampf((12.0 - v) * 0.4, -1.0, 1.0), "steer": 1.0})
		turned += last.signed_angle_to(car.state().basis.z, Vector3.UP)
		last = car.state().basis.z
		far += car.state().velocity.length() * DT
	var radius := far / maxf(absf(turned), 0.01)
	_mark("tight turn at 12 m/s, right is right", 8, _range(radius, 6.0, 16.0, 12.0) * float(turned < 0.0) * float(_ok(car.state())), "radius %.1f m" % radius)

	car = _car(script)
	_drive(car, 7.0, {"throttle": 1.0})
	var lean := 1.0
	for i in 480:
		car.step(DT, {"throttle": 0.6, "steer": 1.0 if (i / 45) % 2 == 0 else -1.0})
		lean = minf(lean, car.state().basis.y.y)
	s = car.state()
	var slip: float = absf(s.velocity.normalized().dot(s.basis.x)) if s.velocity.length() > 1.0 else 1.0
	_mark("fast slalom without spin or roll", 6, float(lean > 0.8) * _range(slip, 0.0, 0.35, 0.4), "lean %.0f deg, slide %.2f" % [rad_to_deg(acos(clampf(lean, -1, 1))), slip])

	var wall: Array[AABB] = [AABB(Vector3(-30, 0, 60), Vector3(60, 20, 4))]
	var deepest := 0.0
	var speed_in := 0.0
	for angle: float in [0.0, 0.5, -0.9]:
		car = _car(script, "flat", wall)
		car.throw_from(Vector3(-sin(angle) * 30.0, 0.6, 20), angle, 0.5, Vector3(sin(angle), 0, cos(angle)) * 45.0)
		speed_in = maxf(speed_in, car.state().velocity.length())
		for i in 240:
			car.step(DT, {"throttle": 1.0})
			s = car.state()
			if absf(s.pos.x) < 29.0:
				var nose: Vector3 = s.pos + s.basis.z * 2.3
				deepest = maxf(deepest, maxf(nose.z, s.pos.z) - 60.0)
			if not s.pos.is_finite():
				deepest = 99.0
	_mark("never drives through a wall", 8, _range(deepest, -99.0, 0.3, 0.7), "deepest %.2f m, hit at %.0f m/s" % [deepest, speed_in])

	car = _car(script, "ramp")
	var top := 0.0
	for i in 780:
		car.step(DT, {"throttle": 1.0 if car.state().pos.z < 72.0 else 0.0})
		top = maxf(top, car.state().pos.y)
	s = car.state()
	_mark("jumps a ramp, lands upright", 6, float(_ok(s) and s.pos.z > 80.0) * _range(top, 2.0, 12.0, 2.0), "top %.1f m, ended at %.0f m" % [top, s.pos.z])

	var ends: Array = []
	for k in 2:
		car = _car(script, "bumps")
		_drive(car, 5.0, {"throttle": 0.9, "steer": 0.3})
		ends.append(car.state().pos)
	_mark("same input, same result", 2, ends[0] == ends[1] and ends[0].is_finite())
	var t0 := Time.get_ticks_usec()
	_drive(car, 10.0, {"throttle": 0.7, "steer": 0.2})
	var cost := (Time.get_ticks_usec() - t0) / 600.0
	_mark("cheap enough: under 200 us a step", 2, _range(cost, 0.0, 200.0, 300.0), "%.0f us here" % cost)


# ------------------------------------------------------------------ map
func _hits_road(m: Dictionary, r: Rect2) -> bool:
	for road: Rect2 in m.roads:
		if road.grow(-0.05).intersects(r):
			return true
	return false


func _flat(b: AABB) -> Rect2:
	return Rect2(b.position.x, b.position.z, b.size.x, b.size.z)


func _test_map(script: GDScript) -> void:
	var t0 := Time.get_ticks_usec()
	var m: Dictionary = script.new().build(1)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var keys := ["half", "roads", "buildings", "ramps", "gaps", "plazas", "props", "landmarks", "spawn", "spawn_yaw"]
	_mark("complete data, built under 200 ms", 6, float(m.has_all(keys)) * _range(ms, 0, 200, 400), "%.1f ms" % ms)
	if not m.has_all(keys):
		return
	var again: Dictionary = script.new().build(1)
	var other: Dictionary = script.new().build(2)
	_mark("same seed same city, new seed new city", 6, 0.5 * float(str(m) == str(again)) + 0.5 * float(str(m) != str(other)))

	var spawn := Vector2(m.spawn.x, m.spawn.z)
	var clear := true
	for b: Dictionary in m.buildings:
		clear = clear and not _flat(b.aabb).grow(6.0).has_point(spawn)
	_mark("clear space at the start", 4, clear and _hits_road(m, Rect2(spawn, Vector2(0.1, 0.1))))

	# roads: flood fill on a 2 m grid from the start
	var road := {}
	for r: Rect2 in m.roads:
		for x in range(int(ceil(r.position.x / 2)), int(floor(r.end.x / 2)) + 1):
			for z in range(int(ceil(r.position.y / 2)), int(floor(r.end.y / 2)) + 1):
				road[Vector2i(x, z)] = true
	var start := Vector2i((spawn / 2.0).round())
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if road.has(c + d) and not seen.has(c + d):
				seen[c + d] = true
				queue.append(c + d)
	var joined := float(seen.size()) / maxf(road.size(), 1.0)
	_mark("every road can be reached", 12, _range(joined, 0.98, 2.0, 0.3) * float(road.has(start)), "%.0f%%" % (joined * 100))

	var bad := 0
	for b: Dictionary in m.buildings:
		bad += int(_hits_road(m, _flat(b.aabb)))
	for r: Dictionary in m.ramps:
		var strip := Rect2(Vector2(r.a.x, r.a.z), Vector2.ZERO).expand(Vector2(r.b.x, r.b.z)).grow(r.width / 2.0 - 0.1)
		for b: Dictionary in m.buildings:
			bad += int(b.aabb.size.y > 1.0 and _flat(b.aabb).grow(-0.1).intersects(strip) and (r.b - r.a).slide(Vector3.UP).length() > 0.0 and _ramp_blocked(r, b.aabb))
	_mark("nothing built on roads or ramps", 8, _range(bad, 0, 0, 6), "%d problems" % bad)

	# roofs: reach them by ramp, then hop across gaps
	var reached := {}
	for r: Dictionary in m.ramps:
		var run: float = (r.b - r.a).slide(Vector3.UP).length()
		if rad_to_deg(atan2(r.b.y - r.a.y, run)) > 35.0 or r.width < 3.0 or r.a.y > 0.5:
			continue
		for i in m.buildings.size():
			var b: AABB = m.buildings[i].aabb
			if absf(b.end.y - r.b.y) < 0.6 and _flat(b).grow(3.0).has_point(Vector2(r.b.x, r.b.z)):
				reached[i] = true
	var links: Array[Vector2i] = []
	for g: Dictionary in m.gaps:
		var wide: float = (g.b - g.a).slide(Vector3.UP).length()
		if wide < 6.0 or wide > 20.0 or absf(g.a.y - g.b.y) > 3.0:
			continue
		var ia := -1
		var ib := -1
		var blocked := false
		for i in m.buildings.size():
			var b: AABB = m.buildings[i].aabb
			if absf(b.end.y - g.a.y) < 0.6 and _flat(b).grow(1.0).has_point(Vector2(g.a.x, g.a.z)):
				ia = i
			elif absf(b.end.y - g.b.y) < 0.6 and _flat(b).grow(1.0).has_point(Vector2(g.b.x, g.b.z)):
				ib = i
			elif b.intersects_segment(g.a + Vector3.UP, g.b + Vector3.UP):
				blocked = true
		if ia >= 0 and ib >= 0 and not blocked:
			links.append(Vector2i(ia, ib))
	for pass_ in 12:
		for l in links:
			if reached.has(l.x) or reached.has(l.y):
				reached[l.x] = true
				reached[l.y] = true
	_mark("roofs you can reach and bridge", 10, 0.5 * minf(links.size() / 6.0, 1.0) + 0.5 * minf(reached.size() / 8.0, 1.0), "%d good gaps, %d roofs reached" % [links.size(), reached.size()])

	var longest := 0.0
	for r: Rect2 in m.roads:
		longest = maxf(longest, maxf(r.size.x, r.size.y))
	var open := 0
	for p: Rect2 in m.plazas:
		var free := minf(p.size.x, p.size.y) >= 14.0
		for b: Dictionary in m.buildings:
			free = free and not _flat(b.aabb).intersects(p)
		open += int(free)
	_mark("long straights and landing space", 6, 0.5 * _range(longest, 150, 99999, 100) + 0.5 * minf(open / 4.0, 1.0), "%.0f m, %d open areas" % [longest, open])
	_mark("fits a phone", 4, _range(m.buildings.size(), 40, 400, 200) * _range(m.props.size(), 0, 1500, 1000), "%d buildings, %d props" % [m.buildings.size(), m.props.size()])
	var sums := {}
	for b: Dictionary in m.buildings:
		if not sums.has(b.district):
			sums[b.district] = Vector2.ZERO
		sums[b.district] += Vector2(b.aabb.size.y, 1)
	var means: Array = sums.values().map(func(v: Vector2) -> float: return v.x / v.y)
	means.sort()
	var steps := 1
	for i in range(1, means.size()):
		steps += int(means[i] > means[i - 1] * 1.12)
	_mark("districts look different", 4, steps / 4.0, str(means.map(func(v: float) -> int: return roundi(v))) + " m average heights")


## A ramp may lean against the building it serves, but not pass through others.
func _ramp_blocked(r: Dictionary, b: AABB) -> bool:
	for k in 9:
		var p: Vector3 = r.a.lerp(r.b, k / 8.0)
		if b.grow(-0.1).has_point(p + Vector3.UP * 0.8):
			return true
	return false


# ------------------------------------------------------------------ forming
func _test_forming(script: GDScript) -> void:
	var parts := Parts.make()
	var f: RefCounted = script.new()
	f.setup(parts)
	var n := parts.size()
	var exact := 0
	var tucked := 0
	for i in n:
		exact += int(f.pose(i, 1.0).is_equal_approx(parts[i].rest))
		var a: Transform3D = f.pose(i, 0.0)
		tucked += int(a.origin.distance_to(Vector3(0, 0.55, 0)) < 0.35 and a.basis.get_scale().length() < 0.2)
	_mark("finishes exactly in place", 12, float(exact) / n, "%d of %d" % [exact, n])
	_mark("starts inside the cube", 8, float(tucked) / n, "%d of %d" % [tucked, n])
	var steps := 75 # 1.25 s at 60 frames a second
	var jump := 0.0
	var low := 9.0
	var width := 0.0
	var arrive := {}
	var done_half := 0
	for i in n:
		var prev: Transform3D = f.pose(i, 0.0)
		var landed := 0.0
		for k in range(1, steps + 1):
			var t := float(k) / steps
			var now: Transform3D = f.pose(i, t)
			if not now.is_finite():
				jump = 99.0
			jump = maxf(jump, now.origin.distance_to(prev.origin))
			low = minf(low, now.origin.y)
			width = maxf(width, now.origin.distance_to(parts[i].rest.origin))
			if now.origin.distance_to(parts[i].rest.origin) > 0.05 or now.basis.get_scale().x < 0.9:
				landed = t
			prev = now
		if landed < 0.5:
			done_half += 1
		if not arrive.has(parts[i].group):
			arrive[parts[i].group] = []
		arrive[parts[i].group].append(landed)
	_mark("no popping between frames", 10, _range(jump, 0.0, 0.6, 0.8), "biggest step %.2f m" % jump)
	var half := float(done_half) / n
	_mark("builds up over time", 8, _range(half, 0.10, 0.70, 0.25), "%.0f%% in place at half time" % (half * 100))
	_mark("pieces really fly", 6, _range(width, 1.5, 5.0, 1.0), "%.1f m out" % width)
	var mean := {}
	for g: String in arrive:
		mean[g] = arrive[g].reduce(func(a: float, b: float) -> float: return a + b) / arrive[g].size()
	_mark("frame, then body, then lights", 6, 0.5 * float(mean.frame < mean.body) + 0.5 * float(mean.body < mean.light), "%.2f, %.2f, %.2f" % [mean.frame, mean.body, mean.light])
	_mark("stays above the ground", 4, low >= 0.0, "lowest %.2f m" % low)
	var t0 := Time.get_ticks_usec()
	for k in 200:
		for i in n:
			f.pose(i, k / 200.0)
	var cost := (Time.get_ticks_usec() - t0) / (200.0 * n)
	_mark("cheap: under 8 us a piece", 6, _range(cost, 0.0, 8.0, 12.0), "%.1f us here" % cost)
