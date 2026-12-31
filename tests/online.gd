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
	a.parts.player = "Kofi"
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

	_check("a friend is seen by name", await _until(func() -> bool: return fa.called() == "Kofi", 3.0) and b.online.name_of(0) == "Kofi" and fa._name.text.begins_with("Kofi"))
	_check("without a name it is the colour", fb.called() == "Aqua" and a.hud._said == "Aqua joined", a.hud._said)
	b.menu.settings()
	var box: LineEdit = b.menu._box.get_node("NameRow/Name")
	box.text = "  Ama ɛ "
	box.text_changed.emit(box.text)
	box.focus_exited.emit()
	_check("a new name is seen at once", await _until(func() -> bool: return fb.called() == "Ama ɛ", 3.0))
	_check("names from others are made safe", Friend.clean_name(7) == "" and Friend.clean_name(null) == "" and Friend.clean_name("a\nb\u202e" + "w".repeat(500)).length() == Friend.LONGEST)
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
	await _chat()
	await _bits()
	await _battle()
	# The passenger's position makes a round trip. Simulate a third of
	# a second each way, on top of the renderer's interpolation delay.
	for net: Net in [a.online.net, b.online.net]:
		net.lag = 0.33
	await _duos()
	for net: Net in [a.online.net, b.online.net]:
		net.lag = 0.12
	await _core_group()

	# bad moments
	await _until(func() -> bool: # as if the signal went away without a word
		b.online.net._quiet = 100.0
		return b.online.net.state == Net.State.AGAIN, 3.0)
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
	_check("leaving is seen at once", await _until(func() -> bool: return a.online.friends.is_empty(), 2.0))
	_check("last player has no co-op UI", not a.hud.signs_visible and not a.online.together.pairs[0].marker.visible and a.online.together.throws.is_empty())
	a.online.leave()
	if address.begins_with("ws://"): # real players may be on the shared maps of the live server
		await _shared()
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


## Typed messages: they arrive, they are cleaned, they can be muted, and they never steer.
func _chat() -> void:
	var fa: Friend = b.online.friends[0]
	await _sleep(0.3)
	_check("the chat button is there", a.hud.chat_ready and b.hud.chat_ready)
	a.hud.chat_pressed.emit()
	_check("it opens the writing box", a.chat.is_open and not a.hud.visible and a.chat._box.has_focus())
	var from: Vector3 = a.pos
	var held: String = a.kind
	for key: Key in [KEY_W, KEY_E, KEY_SPACE, KEY_3]: # letters of a message
		var e := InputEventKey.new()
		e.keycode = key
		e.physical_keycode = key
		e.pressed = true
		Input.parse_input_event(e)
		await _sleep(0.12)
		e = e.duplicate()
		e.pressed = false
		Input.parse_input_event(e)
	_check("typing does not move or throw", a.pos.distance_to(from) < 0.05 and a.it == a.It.POCKET and a.kind == held, "%.2f m" % a.pos.distance_to(from))
	a.chat._box.text = "  meet me at\nthe Core  "
	a.chat._send_box()
	_check("sending gives the game back", not a.chat.is_open and a.hud.visible)
	_check("a friend reads it", await _until(func() -> bool: return b.chat.lines.size() == 1 and b.chat.lines[0].text == "meet me at the Core" and b.chat.lines[0].id == 0, 3.0))
	_check("it stands over their head on both phones", fa.sign == "meet me at the Core" and a.online.together._label.visible)
	b.chat.send("ɛyɛ! 😀 " + "x".repeat(200))
	_check("letters of every language, up to a limit", await _until(func() -> bool: return a.chat.lines.size() == 2 and a.chat.lines[1].text.begins_with("ɛyɛ! 😀 xx"), 3.0) and a.chat.lines[1].text.length() == Chat.LONGEST)
	_check("hidden characters are removed", Chat.clean("a\u202eb\u200bc\td" + "\u0301".repeat(30)).length() == 7 and Chat.clean(" \n\u200b ") == "")
	var before: int = a.chat.lines.size()
	for bad_one: Variant in [5, null, ["x"], {"a": 1}, "", "   ", "y".repeat(900)]:
		b.online.net.tell({"t": "say", "x": bad_one})
	await _sleep(0.8)
	_check("wrong messages are ignored", a.chat.lines.size() == before and b.online.net.is_in())
	await _sleep(2.0)
	for i in 12:
		b.online.net.tell({"t": "say", "x": "flood %d" % i})
	await _sleep(1.0)
	_check("a flood is held back", a.chat.lines.size() - before <= Chat.BURST + 1 and a.chat.lines.size() > before, "%d of 12 shown" % (a.chat.lines.size() - before))
	a.chat.mute(1, true)
	await _sleep(3.0)
	b.chat.open()
	b.chat._box.text = "can you hear me"
	b.chat._send_box()
	b.chat.open()
	b.chat._box.text = "too quick"
	b.chat._send_box()
	_check("sent too quickly, the words stay in the box", b.chat.is_open and b.chat._box.text == "too quick")
	b.chat.close()
	await _sleep(1.2)
	_check("a muted friend is silent", a.chat.lines.all(func(l: Dictionary) -> bool: return l.id == 0) and a.online.friends[1].sign == "")
	_check("and their name is hidden too", a.online.name_of(1) == "Aqua")
	a.chat.mute(1, false)
	b.chat.send("and now")
	_check("and can be heard again", await _until(func() -> bool: return a.chat.lines.back().text == "and now", 3.0))
	a.parts.settings.chat = 0.0
	before = a.chat.lines.size()
	b.chat._sent_at = -10.0
	b.chat.send("switched off")
	await _sleep(0.8)
	_check("chat can be switched off", a.chat.lines.size() == before and not a.hud.chat_ready)
	a.parts.settings.chat = 1.0
	b.chat.open()
	b.menu.pause(1)
	b.menu.resume()
	b.chat.close()
	_check("the controls always come back", b.hud.visible and not b.chat.is_open and not paused)


## Bits are counted once in the whole room, also when two grab at the same time.
func _bits() -> void:
	var total := func() -> int: return a.parts.carried + b.parts.carried + a.parts.bank + b.parts.bank
	for g: Node in [a, b]:
		g.restart()
		g.bits.clear()
		g.parts.carried = 0
		g.parts.bank = 0
	var spot := Vector3(0, 0, -150)
	_put(a, spot + Vector3(1.2, 0, 0))
	_put(b, spot - Vector3(1.2, 0, 0))
	await _sleep(1.0)
	a.bits.burst(spot + Vector3.UP, Vector3.ZERO, 30, 90)
	_check("a friend sees the same bits", await _until(func() -> bool: return b.bits.all.size() > 0, 2.0))
	await _until(func() -> bool: return a.bits.all.is_empty() and b.bits.all.is_empty(), 12.0)
	await _until(func() -> bool: return b.bits.asked.is_empty(), 4.0)
	for g: Node in [a, b]: # sweep up what rolled away
		_put(g, spot)
	await _sleep(1.0)
	var lost: int = a.bits.all.reduce(func(sum: int, x: Bits.Bit) -> int: return sum + x.worth, 0)
	_check("two grab together, every bit is counted once", total.call() + lost == 90 and a.parts.carried > 0 and b.parts.carried > 0, "%d and %d, %d left" % [a.parts.carried, b.parts.carried, lost])
	for g: Node in [a, b]:
		g.bits.clear()
	# a crash is seen by the friend, and what spills can be taken
	_put(a, Vector3(0, 0, -170))
	_put(b, Vector3(0, 0, -150))
	a.parts.carried = 40
	b.parts.carried = 0
	a.adopt("car", Vector3(0, 0.57, -170), Basis.IDENTITY, Vector3.ZERO, 1.0, false, "")
	await _until(func() -> bool: return a.me == a.Me.DRIVE, 3.0)
	await _sleep(0.8)
	a._crash(Vector3(0, 0, 12))
	var f: Friend = b.online.friends[0]
	_check("a friend sees the crash", await _until(func() -> bool: return f._wreck_t >= 0.0 and f.car.visible, 3.0))
	_check("half of it lies in the street", a.parts.carried == 20)
	_put(a, Vector3(0, 0, -240))
	_check("and the friend can take it", await _until(func() -> bool:
		if not b.bits.all.is_empty():
			b.pos = b.bits.all[0].pos * Vector3(1, 0, 1)
		return b.parts.carried >= 20, 12.0), "%d taken" % b.parts.carried)
	# parked cars
	var i := 5
	a.world.map.smash(i, false)
	b.world.map.smash(i, false)
	var t: Transform3D = a.world.map.parked[i]
	a.break_parked(i, Vector3(0, 0, 9))
	a.bits.burst(t.origin + Vector3.UP * 0.6, Vector3(0, 0, 6), 12, 12, {"car": i})
	_check("a smashed car is gone for both", await _until(func() -> bool: return b.world.map.smashed.has(i), 3.0))
	# cheating and nonsense
	await _sleep(1.0)
	var before: int = a.bits.all.size()
	var have: int = a.parts.carried
	for m: Dictionary in [{"t": "burst"}, {"t": "burst", "k": "0:1:1", "p": [0.0, 0.0, 0.0], "v": [0.0, 0.0, 0.0], "n": 5, "c": 5, "s": 5}, {"t": "burst", "k": "1:9:9", "p": [1e20, 0, 0], "v": [0, 0, 0], "n": 5, "c": 5, "s": 5},
			{"t": "burst", "k": "1:9:9", "p": [0, 0, 0], "v": [0, 0, 0], "n": 5000, "c": 5, "s": 5}, {"t": "want", "k": 4, "i": "x"}, {"t": "want", "k": "0:1:1", "i": [1e9, -4, null]}, {"t": "got", "k": "0:1:1", "w": 0, "i": [0, 1, 2]}]:
		b.online.net.tell(m)
	await _sleep(0.8)
	_check("false messages give nothing", a.bits.all.size() == before and a.parts.carried == have and a.pos.is_finite())
	for g: Node in [a, b]:
		g.bits.clear()
		g.restart()


## Two players on the Breakfield: the same Shards, and each other.
func _battle() -> void:
	var fa: Friend = b.online.friends[0] # as they see each other
	var fb: Friend = a.online.friends[1]
	b.portal.travel(true)
	await _sleep(0.8)
	_check("alone in the field, b thinks for the Shards", b.combat.shards.leading() and fb.field)
	a.portal.travel(true)
	_check("both are seen in the field with a weapon", await _until(func() -> bool: return fa.field and fb.field and fa.runner._weapon == "snap", 3.0))
	_check("now a thinks for the Shards", a.combat.shards.leading() and not b.combat.shards.leading())
	for s: Shards.Shard in a.combat.shards.all:
		s.looked = 9999.0
		s.foe = -2
		s.wait = 9999.0
	var spot: Vector3 = a.pos
	_put(b, spot + Vector3(6.0, 0, 0))
	a.battle.fight.safe = 0.0
	b.battle.fight.safe = 0.0
	await _sleep(1.0)
	var sa: Shards.Shard = a.combat.shards.all[2]
	var sb: Shards.Shard = b.combat.shards.all[2]
	_check("both see the same Shards", await _until(func() -> bool: return sa.pos.distance_to(sb.pos) < 1.5, 3.0), "%.1f m apart" % sa.pos.distance_to(sb.pos))
	b.combat.strike("shard", 2, 40.0, sb.pos, "snap")
	_check("a hit by b counts", await _until(func() -> bool: return is_equal_approx(sa.health, 20.0), 2.0) and b.combat.fight.broken == 0)
	b.combat.strike("shard", 2, 40.0, sb.pos, "snap")
	_check("and b gets the point for breaking it", await _until(func() -> bool: return sa.health <= 0.0 and sb.health <= 0.0 and b.combat.fight.broken == 1, 2.0) and a.combat.fight.broken == 0)
	_check("its bits are there for both", await _until(func() -> bool: return b.bits.all.size() >= 5 or b.parts.carried > 0, 2.0))
	# a Shard shoots at b: a decides, b is hurt
	var before: float = b.combat.fight.shield
	a.combat.shards._zap(spot + Vector3(0, 3, 8), b.battle.eye, 1, 7.0)
	_check("a Shard can hurt b", await _until(func() -> bool: return is_equal_approx(b.combat.fight.shield, before - 7.0), 2.0) and a.combat.fight.shield == Fight.SHIELD)
	# each other, with the real aim
	_put(a, spot)
	_put(b, spot + Vector3(7.0, 0, 0))
	await _sleep(1.2)
	for g: Node in [a, b]:
		g.combat.fight.shield = Fight.SHIELD
	var to: Vector3 = fb.feet + Vector3.UP * 1.05 - a.battle.eye
	a.cam_yaw = atan2(to.x, to.z)
	a.cam_pitch = -atan2(to.y, Vector2(to.x, to.z).length())
	a.combat.fight.weapon = "scatter"
	await _sleep(1.0)
	a.battle.pressed = true
	_check("a hits b with a real shot", await _until(func() -> bool: return b.combat.fight.shield < Fight.SHIELD, 2.0), "%.0f shield left" % b.combat.fight.shield)
	_check("a sees b's health fall", await _until(func() -> bool: return fb.health + b.combat.fight.shield < 150.0, 2.0))
	# everybody shoots at once: the messages must stay far below what the server allows
	var most := 0
	for i in 40:
		for k in 6:
			a.combat.shards._zap(spot + Vector3(0, 9, 30), spot + Vector3(9, 9, 30), -5, 0.0)
		a.combat.duel._pew = 0.0
		a.combat.duel.shot(spot, spot + Vector3.UP, "snap")
		a.online.net.post({"t": "hit", "w": "snap", "d": 0.0}, 1)
		await _sleep(0.05)
		most = maxi(most, a.online.net.sent)
	_check("a busy fight stays below the server's limit", most <= 34 and a.online.net.is_in(), "%d messages a second" % most)
	# false hits. First let the busy second pass, or the live server would see one flood
	await _sleep(1.5)
	b.combat.fight.shield = Fight.SHIELD
	b.combat.fight.health = Fight.HEALTH
	for m: Dictionary in [{"t": "hit", "w": "snap", "d": 500.0}, {"t": "hit", "w": "bomb", "d": 5.0}, {"t": "hit", "w": "snap", "d": -5.0}, {"t": "hit"}, {"t": "vit", "h": "x"}, {"t": "herd", "s": [1]}, {"t": "zap", "a": 1}, {"t": "nick", "i": 99, "d": 5}, {"t": "fell", "i": -4}, {"t": "pew"}, {"t": "down"}, {"t": "rule", "on": 5}]:
		a.online.net.post(m)
	for i in 12:
		a.online.net.post({"t": "hit", "w": "needle", "d": 78.0})
	await _sleep(0.7)
	_check("impossible hits are held back", b.combat.fight.standing() == false or b.combat.fight.health + b.combat.fight.shield >= 0.0)
	_check("b burst once at most", b.combat.fight.out <= Fight.AWAY)
	_check("a gets the point", await _until(func() -> bool: return a.combat.fight.broken >= 1 and fb.out, 2.0))
	_check("b is back", await _until(func() -> bool: return b.combat.fight.standing() and not fb.out, 8.0))
	# as a team
	b.combat.duel.set_rule(false)
	_check("the rule is for the whole room", await _until(func() -> bool: return not a.combat.duel.on, 2.0))
	b.combat.fight.safe = 0.0
	a.online.net.tell({"t": "hit", "w": "snap", "d": 11.0})
	await _sleep(0.6)
	_check("friends cannot hurt each other then", b.combat.fight.shield == Fight.SHIELD and a.combat.duel.alive().is_empty())
	# the thinking phone leaves
	a.portal.travel(false)
	_check("b carries on with the Shards", await _until(func() -> bool: return b.combat.shards.leading(), 3.0))
	b.portal.travel(false)
	_check("both are out of the field", await _until(func() -> bool: return not fa.field and not fb.field and fa.runner._weapon == "", 3.0))
	for g: Node in [a, b]:
		g.bits.clear()
		g.parts.carried = 0


## Two different rooms on one map.
func _shared() -> void:
	for g: Node in [a, b]:
		g.online.leave()
		g.restart()
	await _sleep(0.5)
	a.parts.player = "Kofi"
	a.online.net.make(true)
	await _until(func() -> bool: return a.online.net.is_in(), 8.0)
	b.online.net.make(true)
	_check("two open rooms are on one map", await _until(func() -> bool: return b.online.net.is_in() and a.online.everyone.size() == 1 and b.online.everyone.size() == 1, 8.0), "%s and %s" % [a.online.net.code, b.online.net.code])
	_check("with their own codes and places", a.online.net.code != b.online.net.code and a.online.net.open and b.online.net.id == 4 and a.pos.distance_to(b.pos) > 1.0)
	_check("they are not friends", a.online.friends.is_empty() and b.online.friends.is_empty() and not a.hud.chat_ready and not a.hud.signs_visible)
	var sb: Friend = a.online.everyone[4]
	var sa: Friend = b.online.everyone[0]
	_check("but they see each other", await _until(func() -> bool: return sa.visible and sb.visible, 3.0))
	await _sleep(0.6)
	_check("as a colour, not by the typed name", sa.called() == "Red 1" and sa.nick == "" and sb.called() == "Blue 1", sa.called())
	a.online.net.tell({"t": "say", "x": "psst"}, 4) # even from a changed game
	a.online.net.tell({"t": "look", "n": "Rude"}, 4)
	a.online.net.tell({"t": "rule", "on": true}, 4)
	await _sleep(0.6)
	_check("strangers cannot write to them", b.chat.lines.is_empty() and sa.called() == "Red 1" and not b.combat.duel.on)
	var c := _game()
	await _sleep(0.5)
	c.online.net.join(a.online.net.code)
	_check("a friend joins the open room", await _until(func() -> bool: return c.online.friends.has(0) and c.online.everyone.size() == 2 and a.online.friends.has(1) and b.online.everyone.size() == 2, 8.0))
	_check("and reads the name", await _until(func() -> bool: return c.online.name_of(0) == "Kofi", 3.0))
	a.chat.send("only for us")
	_check("chat stays in the room", await _until(func() -> bool: return c.chat.lines.size() == 1, 3.0) and b.chat.lines.is_empty())
	# a stranger's cube is not theirs to take
	_put(b, a.pos + Vector3(2, 0, 0))
	a._throw(0.2, 0.0)
	await _sleep(1.6)
	b.online.net.tell({"t": "take", "k": a.kind}, 0)
	await _sleep(0.5)
	_check("a stranger cannot take a vehicle", b.online.offer.is_empty() and a.it != a.It.POCKET)
	a.restart()
	# enemies on the Breakfield, whatever the rule between friends is
	a.portal.travel(true)
	b.portal.travel(true)
	c.portal.travel(true)
	_check("an open room starts as a team", not a.combat.duel.on and not c.combat.duel.on)
	b.combat.duel.set_rule(true)
	await _sleep(0.5)
	_check("one room's rule is not the other's", not a.combat.duel.on and not c.combat.duel.on)
	await _until(func() -> bool: return sb.field and sa.field and a.online.everyone[1].field, 4.0)
	var seen: Array = a.combat.duel.alive().map(func(t: Dictionary) -> int: return t.id)
	_check("only the other room is an enemy", seen == [4], str(seen))
	for g: Node in [a, b, c]:
		g.combat.fight.safe = 0.0
	# a hit from somebody who still seems to be in the city is refused, so wait until they are seen here
	await _until(func() -> bool: return sa.feet.distance_to(b.pos) < 30.0 and sb.feet.distance_to(a.pos) < 30.0, 5.0)
	a.combat.strike("friend", 4, 20.0, sb.feet, "snap") # too much for one shot: refused
	a.combat.strike("friend", 4, 11.0, sb.feet, "snap")
	_check("a hits the stranger", await _until(func() -> bool: return is_equal_approx(b.combat.fight.shield, 39.0), 3.0), "%.0f shield" % b.combat.fight.shield)
	_check("all three see the same Shards", c.combat.shards.leading() == false and b.combat.shards.leading() == false and a.combat.shards.leading())
	# the line drops
	var code: String = b.online.net.code
	b.online.net._line.close(3000, "test")
	_check("a lost player comes back to the same map", await _until(func() -> bool: return b.online.net.state == Net.State.AGAIN, 5.0) and await _until(func() -> bool: return b.online.net.is_in() and b.online.net.code == code and b.online.everyone.size() == 2, 12.0), "%s seat %d" % [b.online.net.code, b.online.net.id])
	b.online.leave()
	_check("one room leaves, the other stays", await _until(func() -> bool: return a.online.everyone.size() == 1 and a.online.friends.size() == 1, 3.0))
	c.online.leave()
	a.online.leave()
	c.set_process(false)
	await _until(func() -> bool: return not c.world.loading(), 20.0)
	c.queue_free()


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
