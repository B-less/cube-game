extends SceneTree
## Plays the real game without a screen: throws every cube, rides what it builds
## and folds it again. Needs --fixed-fps 60, because waits are counted in frames.
##   godot --headless --fixed-fps 60 --path . -s tests/play.gd

var g: Node
var bad := 0


func _init() -> void:
	_go.call_deferred()


func _check(what: String, ok: bool, note := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, note])
	bad += int(not ok)


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _until(done: Callable, n: int) -> bool:
	for i in n:
		if done.call():
			return true
		await process_frame
	return false


func _at(p: Vector3, yaw: float) -> void:
	g.pos = p
	g.vel = Vector3.ZERO
	g.cam_yaw = yaw
	g.yaw = yaw
	await _wait(5)


func _fold(kind: String) -> void:
	g.hud.stick = Vector2.ZERO
	g.fold()
	_check(kind + " folds back into the cube", await _until(func() -> bool: return g.it == 0, 400))


func _go() -> void:
	g = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await _wait(100)
	for kind: String in ["car", "bike"]:
		g.restart()
		g.pick(kind)
		g.hud.stick = Vector2(0, 1)
		await _wait(30)
		g._throw(0.4, 0.0)
		_check(kind + " is caught on the run", await _until(func() -> bool: return g.me == 2, 700), "%.2f s" % (g.time - g.threw))
		await _wait(120)
		_check(kind + " drives", g.body.vel.length() > 12.0, "%.0f km/h" % (g.body.vel.length() * 3.6))
		await _fold(kind)

	g.restart()
	g.pick("glider")
	await _at(Vector3(-200, 0, -361), PI / 2.0) # the runway
	g.hud.stick = Vector2(0, 1)
	await _wait(20)
	g._throw(0.4, 0.0)
	_check("glider is caught on the run", await _until(func() -> bool: return g.me == 2, 400), "%.2f s" % (g.time - g.threw))
	var from: Vector3 = g.body.pos
	g.hud.stick = Vector2(0, -0.6)
	await _wait(150)
	var up: float = g.body.pos.y - from.y
	g.hud.stick = Vector2(0.5, 0.0)
	await _wait(60)
	_check("glider climbs and stays up", g.me == 2 and up > 4.0 and g.body.pos.distance_to(from) > 40.0, "%.0f m up, %.0f m away" % [up, g.body.pos.distance_to(from)])
	await _fold("glider")
	await _wait(240)
	_check("runner lands after folding in the air", g.pos.y < g.world.map.floor_at(g.pos.x, g.pos.z, g.pos.y + 1.0) + 0.2)

	g.pick("bridge")
	await _at(Vector3(-69, 5, -52), 0.0) # a roof edge
	g._throw(0.4, 0.0)
	_check("bridge reaches the next roof", await _until(func() -> bool: return g.it == 3, 400), "%.0f m long" % g.bridge.length)
	g.hud.stick = Vector2(0, 1)
	await _wait(260)
	_check("runner crosses the bridge", g.pos.y > 3.5 and g.pos.z > -52.0 + g.bridge.length, "at %s" % g.pos.snappedf(0.1))
	await _fold("bridge")

	g.restart()
	g.pick("robot")
	await _wait(20)
	g._throw(0.5, 0.0)
	_check("robot forms", await _until(func() -> bool: return g.car.formed >= 1.0, 900), "%.1f s" % (g.time - g.threw))
	g.hud.stick = Vector2(0, 1)
	_check("robot can be boarded", await _until(func() -> bool: return g.me == 2, 700))
	from = g.body.pos
	await _wait(120)
	_check("robot walks", g.body.pos.distance_to(from) > 12.0, "%.0f m in 2 s" % g.body.pos.distance_to(from))
	var low: float = g.body.pos.y
	var high := low
	g._jump()
	for i in 60:
		await process_frame
		high = maxf(high, g.body.pos.y)
	_check("robot jumps", high - low > 3.0, "%.1f m" % (high - low))
	await _fold("robot")
	quit(1 if bad > 0 else 0)
