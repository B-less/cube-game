extends SceneTree
## Two whole games in one room, through the real room server.
##   cd server && npm install && npm run dev      (in another window)
##   godot --headless --path . -s tests/online.gd
## Runs in real time, so do not use --fixed-fps. CUBE_SERVER picks another server.

var a: Node
var b: Node
var bad := 0
var address := "ws://127.0.0.1:8787"


func _init() -> void:
	Engine.max_fps = 60
	if OS.get_environment("CUBE_SERVER") != "":
		address = OS.get_environment("CUBE_SERVER")
	_go.call_deferred()


func _check(what: String, ok: bool, note := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, note])
	bad += int(not ok)


func _until(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < end:
		if done.call():
			return true
		await process_frame
	return false


func _sleep(seconds: float) -> void:
	await _until(func() -> bool: return false, seconds)


func _game() -> Node:
	var g: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	g.online.net.address = address
	return g


func _put(g: Node, p: Vector3, yaw := 0.0) -> void:
	g.pos = p
	g.vel = Vector3.ZERO
	g.yaw = yaw
	g.cam_yaw = yaw
	g.hud.stick = Vector2.ZERO


func _go() -> void:
	a = _game()
	b = _game()
	await _sleep(3.0)
	var why := [""]
	b.online.net.refused.connect(func(w: String) -> void: why[0] = w)
	b.online.net.join("ZZZZ")
	_check("a wrong code is explained", await _until(func() -> bool: return why[0] == "room", 8.0), why[0])
	a.online.net.make()
	_check("a room is made", await _until(func() -> bool: return a.online.net.is_in(), 8.0), a.online.net.code)
	a.parts.win("paint_aqua")
	b.online.net.join(a.online.net.code)
	_check("a friend joins with the code", await _until(func() -> bool: return b.online.net.is_in() and a.online.friends.has(1) and b.online.friends.has(0), 8.0))
	var fa: Friend = b.online.friends[0] # a, as b sees them
	var fb: Friend = a.online.friends[1]
	_check("each sees the other", await _until(func() -> bool: return fa.visible and fb.visible, 3.0))
	_check("they start side by side", a.pos.distance_to(b.pos) > 1.0 and a.pos.distance_to(b.pos) < 3.0, "%.1f m" % a.pos.distance_to(b.pos))
	_check("a friend wears their own paint", await _until(func() -> bool: return fa.parts.fitted("paint") == "paint_aqua", 3.0) and b.parts.fitted("paint") == "paint_coral")

	for net: Net in [a.online.net, b.online.net]: # from here on, a poor phone signal
		net.lag = 0.12
		net.jitter = 0.10
	var from: Vector3 = a.pos
	a.hud.stick = Vector2(0, 1)
	var rough := 0.0
	var last: Vector3 = fa.feet
	var end := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < end:
		await process_frame
		rough = maxf(rough, fa.feet.distance_to(last))
		last = fa.feet
	_check("a running friend moves smoothly on a poor line", rough < 1.0, "largest step %.2f m" % rough)
	a.hud.stick = Vector2.ZERO
	await _sleep(1.5)
	_check("and ends up in the right place", fa.feet.distance_to(a.pos) < 0.3 and a.pos.distance_to(from) > 10.0, "%.2f m off" % fa.feet.distance_to(a.pos))

	# drive, and look at the car from the other phone
	_put(a, Vector3(0, 0, -150))
	_put(b, Vector3(4, 0, -140))
	await _sleep(1.0)
	a.pick("car")
	a.hud.stick = Vector2(0, 1)
	a._throw(0.3, 0.0)
	_check("the throw is seen", await _until(func() -> bool: return fa.it == Friend.IT.AIR, 3.0))
	await _until(func() -> bool: return a.me == a.Me.DRIVE, 6.0)
	_check("the friend is seen driving", await _until(func() -> bool: return fa.me == 2 and fa.car.visible and fa.formed > 0.9, 3.0))
	a.hud.stick = Vector2(0, -1)
	await _until(func() -> bool: return a.body.vel.length() < 1.0, 8.0)
	a.hud.stick = Vector2.ZERO
	await _sleep(1.2)
	_check("the car stands where it really is", fa.pos.distance_to(a.body.pos) < 0.6, "%.2f m off" % fa.pos.distance_to(a.body.pos))

	# ride along
	_put(b, a.body.pos + a.body.rot * Vector3(-2.4, -0.5, 0))
	_check("the friend's car offers a seat", await _until(func() -> bool: return b.online.offer.get("act", "") == "ride", 3.0), str(b.online.offer.get("text", "")))
	b.online.accept()
	_check("the driver has a passenger", await _until(func() -> bool: return fb.me == 3 and fb.host == 0, 3.0))
	from = a.body.pos
	a.hud.stick = Vector2(0, 1)
	await _sleep(2.0)
	_check("the passenger is carried along", b.me == b.Me.RIDE and b.pos.distance_to(from) > 10.0, "%.0f m" % b.pos.distance_to(from))
	a.hud.stick = Vector2.ZERO
	a.fold()
	_check("folding puts both on their feet", await _until(func() -> bool: return a.me == 0 and b.me == 0, 4.0))
	await _until(func() -> bool: return a.it == a.It.POCKET, 4.0)

	# catch a friend's cube
	for kind: String in ["car", "bike", "robot"]:
		a.online.hop_off()
		_put(a, Vector3(0, 0, -170))
		_put(b, Vector3(0, 0, -150))
		await _sleep(1.0)
		a.pick(kind)
		a._throw(0.35, 0.0)
		await _until(func() -> bool: return a.it == a.It.AIR, 2.0)
		# b runs under it and presses the button as soon as it lights up
		var asked := await _until(func() -> bool:
			b.pos = Vector3(a.body.pos.x + 2.0, 0, a.body.pos.z)
			if b.online.offer.get("act", "") == "take":
				b.online.accept()
				return true
			return false, 9.0)
		_check("the %s offers itself to a friend" % kind, asked)
		_check("the friend catches the %s" % kind, await _until(func() -> bool: return b.me == b.Me.DRIVE and b.kind == kind, 5.0))
		_check("only one of them has it", a.it == a.It.POCKET and a.me == 0 and not a.car.visible)
		_check("the thrower sees the friend in it", await _until(func() -> bool: return fb.me == 2 and fb.kind == kind and fb.car.visible, 3.0))
		b.fold()
		await _until(func() -> bool: return b.it == b.It.POCKET and b.me == 0, 5.0)

	# a shared bridge
	_put(a, Vector3(-69, 6.4, 0))
	var gap: Dictionary = a.world.map.gaps[4]
	var way := Vector3(gap.b.x - gap.a.x, 0, gap.b.z - gap.a.z).normalized()
	_put(a, gap.a - way * 1.5, atan2(way.x, way.z))
	a.pick("bridge")
	await _sleep(0.3)
	a._throw(0.4, 0.0)
	var middle: Vector3 = (gap.a + gap.b) / 2.0
	_check("a friend's bridge holds", await _until(func() -> bool: return absf(b.world.map.floor_at(middle.x, middle.z, middle.y + 1.0) - middle.y) < 0.3, 4.0))
	await _until(func() -> bool: return a.it == a.It.READY, 5.0)
	_put(b, middle + Vector3.UP * 0.3)
	await _sleep(1.2)
	a.fold()
	_check("it cannot be folded under a friend", a.it == a.It.READY and absf(b.pos.y - middle.y) < 0.4)
	_put(b, gap.b + way * 4.0)
	await _sleep(1.2)
	a.fold()
	_check("folded, it is gone for both", await _until(func() -> bool: return b.world.map.friend_bridges.is_empty(), 3.0))

	# bad moments
	b.online.net._quiet = 100.0 # as if the signal went away without a word
	_check("a dropped line is noticed", await _until(func() -> bool: return b.online.net.state == Net.State.AGAIN, 6.0))
	_check("and the same seat comes back", await _until(func() -> bool: return b.online.net.is_in() and b.online.net.id == 1 and a.online.friends.has(1) and b.online.friends.has(0), 10.0))
	fb = a.online.friends[1]
	_check("the friend is seen again", await _until(func() -> bool: return fb.visible, 4.0))
	var wild := PackedByteArray()
	await _sleep(3.0)
	_check("the line stays up", b.online.net.is_in() and a.online.net.is_in())
	wild.resize(Friend.SIZE)
	wild.fill(255)
	b.online.net.send(wild)
	b.online.net.tell({"t": "give", "k": "car", "p": ["x"], "r": 4})
	b.online.net.tell({"t": "lay", "a": [1e30, 0, 0], "b": null})
	b.online.net.tell({"t": "look", "fit": {"paint": 7, "x": []}})
	b.online.net.tell({"t": "take"})
	await _sleep(0.6)
	_check("nonsense from a friend does no harm", a.me == 0 and a.pos.is_finite() and fb.pos.is_finite() and a.world.map.friend_bridges.is_empty())
	b.online.leave()
	_check("leaving is seen", await _until(func() -> bool: return a.online.friends.is_empty(), 4.0))
	a.online.leave()
	for g: Node in [a, b]:
		g.set_process(false)
		await _until(func() -> bool: return not g.world.loading(), 20.0)
		g.queue_free()
	await _sleep(0.3)
	quit(1 if bad > 0 else 0)
