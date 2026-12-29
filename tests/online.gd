extends SceneTree
## Two to four whole games in one room, through the real room server.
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

	_check("a friend is seen as their character", fa.runner.who == "runner_relay" and fb.runner.who == "runner_relay")
	b.parts.fit("runner_comet")
	_check("and changes while you play", await _until(func() -> bool: return fb.runner.who == "runner_comet", 3.0) and a.runner.who == "runner_relay")
	fb.wear({"paint": "paint_coral"})
	_check("an older game still shows as the suit", fb.runner.who == Runner.SUIT)
	fb.wear({"runner": "runner_comet"})
	fb.wear({"runner": "engine_turbo"})
	_check("a wrong character changes nothing", fb.runner.who == "runner_comet")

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

	# Joint crossings and the Core use real throws on the same delayed line.
	await _signs()
	# The passenger's position makes a round trip. Simulate a third of
	# a second each way, on top of the renderer's interpolation delay.
	for net: Net in [a.online.net, b.online.net]:
		net.lag = 0.33
	await _duos()
	for net: Net in [a.online.net, b.online.net]:
		net.lag = 0.12
	await _core_group()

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
	_check("last player has no co-op UI", not a.hud.signs_visible and not a.online.together.pairs[0].marker.visible and a.online.together.throws.is_empty())
	a.online.leave()
	for g: Node in [a, b]:
		g.set_process(false)
		await _until(func() -> bool: return not g.world.loading(), 20.0)
		g.queue_free()
	await _sleep(0.3)
	quit(1 if bad > 0 else 0)


func _duos() -> void:
	a.restart()
	b.restart()
	var together = a.online.together
	var link = together.pairs[0].route
	var sky = together.pairs[1].route
	var forward := Vector2(0, 1)
	var span: Dictionary = link.legs[0]
	_put(b, span.a - link.way * 5)
	b.pick("bridge")
	b._throw(0.4, 0)
	_put(a, link.start)
	a.pick("car")
	_check("the Link bridge snaps to both roofs", await _until(func() -> bool: return b.it == b.It.READY and a.online.friends[1].it == Friend.IT.READY, 4.0))
	b.online.net.tell({"t": "link"}, 0)
	await _sleep(0.6)
	_check("a bridge or a message alone wins nothing", not a.parts.has("link_glow") and not b.parts.has("link_glow"))
	a.hud.stick = forward
	a._throw(0.25, 0)
	var won := await _until(func() -> bool: return a.parts.has("link_glow") and b.parts.has("link_glow"), 9.0)
	_check("driver and builder both earn Link glow", won, str(a.body.pos))
	_check("Cube Works fits both glows", a.parts.fitted("glow") == "link_glow" and b.parts.fitted("glow") == "link_glow")
	a.restart()
	b.restart()
	_put(a, sky.start, -PI / 2)
	_put(b, sky.start + Vector3(0, 0, 3), -PI / 2)
	a.pick("robot")
	a._throw(0.3, 0)
	await _until(func() -> bool: return a.car.formed == 1, 9.0)
	a.hud.stick = forward
	await _until(func() -> bool: return a.me == a.Me.DRIVE, 6.0)
	a.hud.stick = Vector2.ZERO
	await _sleep(1.0)
	_put(b, a.body.pos + Vector3(0, 0, 2))
	if await _until(func() -> bool: return b.online.offer.get("act") == "ride", 4.0):
		b.online.accept()
	_check("the second player rides Robot", await _until(func() -> bool: return a.online.friends[1].me == a.Me.RIDE, 3.0))
	a.hud.stick = forward
	await _until(func() -> bool: return a.body.pos.x < sky.legs[0].a.x + 4.5, 7.0)
	a._jump()
	won = await _until(func() -> bool: return a.parts.has("sky_rims") and b.parts.has("sky_rims"), 7.0)
	_check("robot pilot and passenger both earn Sky rims", won, str(a.body.pos))
	_check("Cube Works fits both rims", a.parts.fitted("wheels") == "sky_rims" and b.parts.fitted("wheels") == "sky_rims")
	a.restart()
	b.restart()


func _signs() -> void:
	var fa: Friend = b.online.friends[0]
	a.hud.stick = Vector2(0.1, 0)
	for i in Hud.SIGNS.size():
		a.hud._press(7, a.hud._sign(i).get_center())
		a.hud._release(7)
		_check("one tap shows " + Hud.SIGNS[i], await _until(func() -> bool: return fa.sign == Hud.SIGNS[i], 3.0) and a.online.together._label.text == Hud.SIGNS[i] and a.hud.stick.x > 0)
	a.hud.stick = Vector2.ZERO
	for i: Variant in [-1, 4, 0.5, "Nice!", false, [], null]:
		a.online.net.tell({"t": "sign", "i": i})
	a.online.net.tell({"t": "sign", "i": 0, "name": "x"})
	a.online.net.tell({"t": "chorus"})
	await _sleep(0.7)
	_check("invalid signs and street throws are ignored", fa.sign == "Nice!" and b.online.together.throws.is_empty())
	_check("signs fade", await _until(func() -> bool: return fa.sign == "" and not a.online.together._label.visible, 4.5))
	for title: String in ["DOCKS LINK", "SPIRE LIFT", "NIA", "KILNS"]:
		a.hud.map_tapped.emit()
		await process_frame
		_check("map points to " + title, a.hud.dock_title.begins_with(title))


func _core_group() -> void:
	var group := [a, b]
	for count in [2, 3, 4]:
		if count > 2:
			var other := _game()
			other.online.net.join(a.online.net.code)
			group.append(other)
			_check("room has %d players" % count, await _until(func() -> bool:
				return group.all(func(g: Node) -> bool: return g.online.friends.size() == count - 1), 8.0))
		for i in count:
			var g: Node = group[i]
			g.restart()
			g.world.core.calm = 0.0
			g.pick("car")
			var yaw: float = i * PI * 0.5
			_put(g, Vector3(-13 * sin(yaw), 42, -13 * cos(yaw)), yaw)
		await _sleep(1.2)
		if count == 2:
			b.online.net.tell({"t": "chorus"})
			await _sleep(0.7)
			_check("a message without throwing on deck is ignored", a.online.together.throws.is_empty())
		a._throw(0.4, 0)
		await _sleep(0.5)
		a._throw(0.4, 0)
		for i in range(1, count - 1):
			group[i]._throw(0.4, 0)
		await _sleep(2.6)
		_check("one seat cannot fill two places in %d" % count, group.all(func(g: Node) -> bool:
			return g.online.together.throws.size() == count - 1 and g.world.core.calm <= 0))
		group.back()._throw(0.4, 0)
		_check("%d throw together and Nia quiets the Core" % count, await _until(func() -> bool:
			return group.all(func(g: Node) -> bool: return g.world.core.calm > 0 and g.it == g.It.POCKET and g.hud._said.contains("Nia")), 5.0))
	for g: Node in group.slice(2):
		g.online.leave()
		g.set_process(false)
		await _until(func() -> bool: return not g.world.loading(), 20.0)
		g.queue_free()
	await _until(func() -> bool: return a.online.friends.size() == 1, 5.0)
