extends SceneTree
## Plays the real game without a screen: throws every cube, rides what it builds
## and folds it again. Needs --fixed-fps 60, because waits are counted in frames.
##   godot --headless --fixed-fps 60 --path . -s tests/play.gd

var g: Node
var bad := 0
var save_path := "user://test_docks_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]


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


func _open_game() -> void:
	g = (load("res://game/main.tscn") as PackedScene).instantiate()
	g.parts.save_path = save_path # keep the player's own progress separate
	root.add_child(g)
	await _wait(100)


func _close_game() -> void:
	g.set_process(false)
	await _until(func() -> bool: return not g.world.loading(), 900)
	g.queue_free()
	await _wait(5)


func _go() -> void:
	await _open_game()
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
	await _shop()
	await _characters()
	await _bits()
	await _fingers()
	await _docks()
	await _crossings()
	await _core() # the old dive test can now earn a part
	await _close_game()
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	# The audio mixer runs on wall time even when --fixed-fps races ahead.
	# Let it release the final sound buffers before shutting down Godot.
	OS.delay_msec(240)
	await _wait(12)
	quit(1 if bad > 0 else 0)


## Win parts by finding places, fit them at Cube Works, and find them again after a restart.
func _shop() -> void:
	var file := "user://test_parts_%d.cfg" % Time.get_ticks_usec()
	g.restart()
	g.pick("car")
	var parts: Parts = g.parts
	parts.save_path = file
	for place: String in ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"]:
		parts.find_place(place)
	_check("finding places wins parts", parts.has("engine_turbo") and parts.has("paint_lime") and not parts.has("dock_wing"), "%d parts" % parts.owned.size())
	_check("a locked part cannot be fitted", not parts.win("no_such_part") and _try_fit("dock_wing") == "wing_stock")
	await _at(WorldMap.Downtown.COUNTER, 0.0)
	_check("the shop offers itself at the counter", g.hud.at_shop)
	_tap(g.hud._shop())
	await _wait(3)
	_check("the shop opens with the car on show", g.shop.visible and not g.hud.visible and g.garage["car"][0].visible)
	g.shop._open_slot("engine")
	(g.shop._list.get_node("engine_turbo") as Button).pressed.emit()
	g.shop._open_slot("wheels")
	(g.shop._list.get_node("wheels_light") as Button).pressed.emit()
	_check("a chosen part is fitted", parts.fitted("engine") == "engine_turbo" and g.garage["car"][1].boost > 1.2)
	g.shop.close()
	await _wait(3)
	_check("closing the shop gives the game back", g.hud.visible and not g.garage["car"][0].visible and g.me == g.Me.FOOT)
	var again := Parts.new()
	again.save_path = file
	again.load_file()
	_check("parts are still there next time", again.fitted("engine") == "engine_turbo" and again.fitted("wheels") == "wheels_light" and again.owned.size() == parts.owned.size() and again.found.size() == parts.found.size())
	var broken := FileAccess.open(file, FileAccess.WRITE)
	broken.store_string("[progress]\nowned=42\nfitted=[1]\nfound=\"x\"\nsettings=7\n")
	broken.close()
	var safe := Parts.new()
	safe.save_path = file
	safe.load_file()
	_check("a damaged save does not stop the game", safe.fitted("paint") == "paint_coral" and safe.found.is_empty())
	parts.save_path = save_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	for id: String in ["engine_stock", "wheels_steel"]:
		parts.fit(id)
	_tap(g.hud._small(0))
	await _wait(2)
	var where: Vector3 = g.pos
	_check("the menu pauses the game", paused and g.menu.visible and not g.hud.visible)
	g.menu.settings()
	g.menu.back()
	g.menu.resume()
	await _wait(2)
	_check("resume carries on", not paused and g.hud.visible and g.pos.distance_to(where) < 0.5)


func _try_fit(id: String) -> String:
	g.parts.fit(id)
	return g.parts.fitted(Parts.CATALOG[id].slot)


## Up the Core by lift, then off the edge after a cube.
## Every character stands on the ground at the right height, moves, rides and is remembered.
func _characters() -> void:
	_check("a new player starts as Relay", Parts.new().fitted("runner") == "runner_relay")
	for id: String in Parts.CATALOG:
		if Parts.CATALOG[id].slot != "runner":
			continue
		await _at(WorldMap.Downtown.COUNTER, 0.0)
		_tap(g.hud._shop())
		await _wait(3)
		g.shop._open_slot("runner")
		(g.shop._list.get_node(id) as Button).pressed.emit()
		await _wait(5)
		var name_: String = Parts.CATALOG[id].name
		_check(name_ + " can be chosen and is shown", g.runner.who == id and g.runner.visible and not g.garage["car"][0].visible)
		g.shop.close()
		await _wait(2)
		_check(name_ + " is worn alone", g.runner._worn.size() == (1 if Runner.BODIES.has(id) else g.runner._worn.size()) and g.runner._dummies[0].visible == (id == Runner.SUIT))
		if Runner.BODIES.has(id):
			var body: MeshInstance3D = g.runner._worn[0]
			var fits := body.skin != null and body.skin.get_bind_count() == 20
			for i in (body.skin.get_bind_count() if fits else 0):
				var bone: int = g.runner.skeleton.find_bone(body.skin.get_bind_name(i))
				# the shape was made for this skeleton: at rest nothing may move
				fits = fits and bone >= 0
				if fits:
					var moved: Transform3D = g.runner.global_transform.affine_inverse() * g.runner.skeleton.global_transform * g.runner.skeleton.get_bone_global_rest(bone) * body.skin.get_bind_pose(i)
					fits = moved.is_equal_approx(Transform3D.IDENTITY) or (moved.origin.length() < 0.002 and moved.basis.x.distance_to(Vector3.RIGHT) < 0.002)
			var box: AABB = body.mesh.get_aabb()
			_check(name_ + " fits the skeleton", fits, "%.2f m tall, %d triangles, %d draw" % [box.end.y, body.mesh.get_faces().size() / 3, body.mesh.get_surface_count()])
			_check(name_ + " has the feet on the ground", absf(box.position.y) < 0.03 and box.end.y > 1.6 and box.end.y < 2.0)
		var saved := Parts.new()
		saved.save_path = save_path
		saved.load_file()
		_check(name_ + " is remembered", saved.fitted("runner") == id)
	g.parts.player = "Kofi"
	g.parts.save()
	var again := Parts.new()
	again.save_path = save_path
	again.load_file()
	_check("the player's name is remembered", again.player == "Kofi")
	g.menu.title() # from the start screen, and back to it
	g.title = true
	g.menu.character_pressed.emit()
	await _wait(3)
	_check("the start screen opens the characters", g.shop.visible and g.shop.slot == "runner" and not g.menu.visible)
	g.shop.close()
	_check("and comes back", g.menu.visible and g.menu.on_title and not g.hud.visible)
	g.menu.play_pressed.emit()
	g.menu.visible = false
	g.menu.on_title = false
	g.parts.fit("runner_comet")
	await _wait(3)


## Crashes, parked cars, and what the bits are good for.
func _bits() -> void:
	g.parts.carried = 0
	g.parts.bank = 0
	g.pick("car")
	var i := 0 # a parked car with a free street before it
	var t: Transform3D
	for k in g.world.map.parked.size():
		t = g.world.map.parked[k]
		if t.origin.length() < 200.0 and absf(t.basis.z.z) > 0.9:
			i = k
			break
	t = g.world.map.parked[i]
	var cells := func() -> int: return g.world.map.walls_near(t.origin).count(g.world.map.parked_boxes[i])
	g.adopt("car", t.origin + Vector3(0, 0.57, -16), Basis.IDENTITY, Vector3(0, 0, 18), 1.0, false, "test")
	await _until(func() -> bool: return g.me == g.Me.DRIVE, 60)
	g.body.vel = Vector3(0, 0, 18)
	_check("a parked car bursts into bits", await _until(func() -> bool: return g.world.map.smashed.has(i), 160) and g.bits.all.size() == 12 and cells.call() == 0)
	_check("and the player drives on", g.me == g.Me.DRIVE and g.body.vel.length() > 10.0, "%.0f m/s" % g.body.vel.length())
	_check("the bits come to rest on the street", await _until(func() -> bool: return g.bits.all.all(func(b: Bits.Bit) -> bool: return b.rest or b.pull), 300) and g.bits.all.all(func(b: Bits.Bit) -> bool: return b.pos.is_finite() and b.pos.y < 3.0))
	g.restart()
	g.parts.carried = 0
	g.bits.clear()
	g.bits.burst(g.pos + Vector3.UP, Vector3.ZERO, 10, 25)
	_check("bits fly to the player and are counted", await _until(func() -> bool:
		if not g.bits.all.is_empty() and g.bits.all[0].rest: # go and get the ones that rolled away
			g.pos = Vector3(g.bits.all[0].pos.x, 0, g.bits.all[0].pos.z)
		return g.parts.carried == 25, 600), str(g.parts.carried))
	g.parts.carried = 41
	g.bits.clear()
	# into a big wall at speed
	var wall: AABB
	for w: AABB in g.world.map.big:
		if w.position.length() < 260.0 and w.size.x > 14.0 and g.world.map.walls_near(Vector3(w.get_center().x, 0, w.position.z - 6.0)).filter(func(o: AABB) -> bool: return o.has_point(Vector3(w.get_center().x, 1.0, w.position.z - 6.0))).is_empty():
			wall = w
			break
	for speed: float in [8.0, 27.0]:
		g.restart()
		g.adopt("car", Vector3(wall.get_center().x, 0.57, wall.position.z - 12.0), Basis.IDENTITY, Vector3(0, 0, speed), 1.0, false, "test")
		await _until(func() -> bool: return g.me == g.Me.DRIVE, 60)
		g.body.pos = Vector3(wall.get_center().x, 0.57, wall.position.z - 7.0)
		g.body.vel = Vector3(0, 0, speed)
		var hit := await _until(func() -> bool: return g.wrecked, 80)
		_check("a %d km/h hit %s" % [speed * 3.6, "wrecks it" if speed > 20.0 else "only scrapes"], hit == (speed > 20.0))
	_check("half of what was carried spills", g.parts.carried == 21 and g.bits.all.reduce(func(sum: int, b: Bits.Bit) -> int: return sum + b.worth, 0) == 26, "%d kept" % g.parts.carried)
	_check("the player rolls clear", g.me == g.Me.FOOT and g.car.visible and not g.car._whole.visible)
	_check("and the cube comes back", await _until(func() -> bool: return g.it == g.It.POCKET and not g.car.visible, 700))
	await _until(func() -> bool: return g.pos.y < 0.2, 300)
	_check("nobody is left inside the wall", not wall.has_point(g.pos + Vector3.UP * 0.5))
	g._throw(0.3, 0.0)
	_check("and can be thrown whole again", await _until(func() -> bool: return g.car.formed >= 1.0, 500) and g.car._whole.visible)
	g.restart()
	g.bits.clear()
	g.parts.carried = 70
	await _at(WorldMap.Downtown.COUNTER, 0.0)
	_check("Cube Works keeps them safe", g.parts.carried == 0 and g.parts.bank == 70)
	_tap(g.hud._shop())
	await _wait(3)
	g.shop._open_slot("paint")
	var tap := func(id: String) -> void: (g.shop._list.get_node(id) as Button).pressed.emit()
	tap.call("paint_violet")
	tap.call("paint_violet")
	_check("too dear is not sold", not g.parts.has("paint_violet") and g.parts.bank == 70)
	tap.call("paint_ice")
	_check("one tap only asks", not g.parts.has("paint_ice"))
	tap.call("paint_ice")
	_check("the second tap buys and fits it", g.parts.fitted("paint") == "paint_ice" and g.parts.bank == 10 and g.parts.score().y == 19)
	var again := Parts.new()
	again.save_path = save_path
	again.load_file()
	_check("bits and what they bought are remembered", again.bank == 10 and again.has("paint_ice"))
	g.shop.close()
	g.world.map.smashed[i] = 100.0
	g.world.focus = Vector3(0, 0, 400)
	g.world._park_again(0.1)
	_check("a new car parks there later", not g.world.map.smashed.has(i) and cells.call() == 1)
	await _wait(3)


func _core() -> void:
	for kind: String in ["car", "bike", "glider"]:
		g.restart()
		g.pick(kind)
		var l: Dictionary = g.world.map.lifts[0]
		await _at(l.at + Vector3(0, 0.3, 0), 0.0)
		var up := await _until(func() -> bool: return g.pos.y > 41.9 and l.going == 0, 900)
		_check("the lift carries the runner to the deck", up, "%.1f m" % g.pos.y)
		g.hud.stick = Vector2(0, 1)
		await _wait(45)
		_check("the runner walks from the lift onto the deck", absf(g.pos.y - 42.0) < 0.1 and g.pos.z > -17.5, str(g.pos.snappedf(0.1)))
		g.cam_yaw = -PI / 2.0 # west, over the edge
		g.yaw = g.cam_yaw
		g.pos = Vector3(-10.0, 42.0, 0.0)
		g.hud.stick = Vector2(0, 1)
		await _wait(20)
		g._throw(0.35, 0.0)
		var caught := await _until(func() -> bool: return g.me == g.Me.DRIVE, 400)
		_check(kind + " is caught after the jump", caught and g.body.pos.y > 4.0, "%.0f m above the street" % g.body.pos.y)
		g.hud.stick = Vector2(0, 0.6) if kind != "glider" else Vector2.ZERO
		await _wait(240)
		_check(kind + " survives the drop", g.me == g.Me.DRIVE and g.body.rot.y.y > 0.5 and g.body.pos.is_finite(), "at %s, %.0f km/h" % [g.body.pos.snappedf(0.1), g.body.vel.length() * 3.6])
		await _fold(kind)
	g.hud.stick = Vector2.ZERO


func _touch(id: int, p: Vector2, down: bool, canceled := false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.position = p
	e.pressed = down
	e.canceled = canceled
	g.hud._input(e)


func _slide(id: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = id
	e.position = p
	g.hud._input(e)


## Seven fingers at once, none of them getting in another's way.
func _fingers() -> void:
	g.restart()
	g.pick("car")
	await _wait(5)
	var h: Hud = g.hud
	var s: Vector2 = h.size
	var left := Vector2(s.x * 0.12, s.y * 0.8)
	var pad: Vector2 = h._pad().get_center()
	_touch(0, left, true)
	_slide(0, left + Vector2(0, -200))
	_touch(1, pad, true)
	_slide(1, pad + Vector2(0, -90))
	var pulled: float = h.power
	_touch(2, pad + Vector2(20, 20), true) # a second finger on the cube
	_touch(3, h._jump().get_center(), true)
	_check("move, aim and jump at the same time", h.stick.y > 0.95 and h.aiming and h.power == pulled and g.vel.y > 0.0)
	_touch(4, Vector2(s.x * 0.55, s.y * 0.4), true)
	_touch(5, Vector2(s.x * 0.60, s.y * 0.3), true)
	_touch(6, Vector2(s.x * 0.30, s.y * 0.3), true)
	h.look = Vector2.ZERO
	_slide(4, Vector2(s.x * 0.50, s.y * 0.4))
	_check("a fifth finger turns the camera", h.look.x < 0.0 and h.stick.y > 0.95 and h.aiming)
	_touch(2, pad, false)
	_touch(5, Vector2.ZERO, false)
	_check("lifting other fingers does not throw", h.aiming and g.it == g.It.POCKET)
	_touch(1, pad, false, true)
	await _wait(3)
	_check("a touch the phone takes away does not throw", not h.aiming and g.it == g.It.POCKET)
	_touch(6, Vector2.ZERO, false)
	_touch(5, Vector2(s.x * 0.60, s.y * 0.4), true)
	_slide(5, Vector2(s.x * 0.70, s.y * 0.4))
	_check("pinching moves the camera closer", h.zoom < 0.95, "%.2f" % h.zoom)
	h.look = Vector2.ZERO
	_touch(4, Vector2.ZERO, false)
	_touch(5, Vector2.ZERO, false)
	_slide(3, h._jump().get_center() + Vector2(-60, 0))
	_slide(3, h._jump().get_center() + Vector2(-90, 0))
	_check("a finger on Jump can turn the camera", h.look.x < 0.0)
	_touch(1, pad, true)
	_touch(1, pad, false)
	await _wait(12)
	_check("the cube still flies with a tap", g.it == g.It.AIR and h.stick.y > 0.95)
	h.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check("leaving the game lets go of everything", h.stick == Vector2.ZERO and h._fingers.is_empty())
	h.zoom = 1.0


func _tap(button: Rect2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.position = button.get_center()
	touch.index = 2
	touch.pressed = true
	g.hud._input(touch)
	touch.pressed = false
	g.hud._input(touch)


func _enter(kind: String) -> void:
	g.restart()
	g.pick(kind)
	g.hud.stick = Vector2(0, 1)
	await _until(func() -> bool: return g.pos.z >= g.docks.path.start.z, 100)


func _finish(kind: String) -> void:
	var won := await _until(func() -> bool: return g.docks.phase == g.docks.Phase.WON, 650)
	_check(kind + " clears the Docks gap", won and g.docks.method == kind, str(g.world.focus.snappedf(0.1)))
	g.hud.stick = Vector2.ZERO


func _docks() -> void:
	# Every attempt starts at spawn, including the failed one.
	await _enter("car")
	_check("walking into the gate starts a run", g.docks.phase == g.docks.Phase.APPROACH and g.hud.dock_retry)
	var missed := await _until(func() -> bool: return g.docks.phase == g.docks.Phase.MISSED, 750)
	_check("falling short gives no part", missed and not g.docks.earned and not g.parts.has("dock_wing"))
	_tap(g.hud._small(1))
	await _wait(2)
	_check("Retry returns to the gate with hands free", g.docks.phase == g.docks.Phase.IDLE and
		g.pos.distance_to(g.world.map.spawn) < 0.1 and g.hud.stick == Vector2.ZERO and g.it == g.It.POCKET)

	g.hud.stick = Vector2(0, 1)
	await _until(func() -> bool: return g.pos.z >= g.docks.path.start.z, 100)
	_tap(g.hud._pad())
	await _finish("car")
	var wing: MeshInstance3D = g.docks.wing
	_check("wing flies in on landing", g.docks.earned and wing.is_visible_in_tree() and
		wing.position.distance_to(g.docks.SOCKET) > 1.0)
	await _wait(60)
	_check("wing locks to the moving car", wing.get_parent() == g.car and wing.position.is_equal_approx(g.docks.SOCKET))
	await _close_game()
	await _open_game()
	_check("a new game loads the wing", g.docks.earned and not g.docks.wing.visible)
	_tap(g.hud._pad())
	await _wait(220)
	_check("the next car wears the wing", g.docks.wing.is_visible_in_tree() and
		g.docks.wing.position.is_equal_approx(g.docks.SOCKET))

	await _enter("bike")
	_tap(g.hud._pad())
	await _finish("bike")

	await _enter("robot")
	g.hud.stick = Vector2.ZERO
	_tap(g.hud._pad())
	await _until(func() -> bool: return g.car.formed >= 1.0, 500)
	g.hud.stick = Vector2(0, 1)
	await _until(func() -> bool: return g.me == g.Me.DRIVE and g.body.pos.z >= g.docks.path.lip.z - 4.0, 800)
	_tap(g.hud._jump())
	await _finish("robot")

	await _enter("glider")
	await _until(func() -> bool: return g.pos.z >= g.docks.path.ramp.z + 10.0, 600)
	_tap(g.hud._pad())
	await _until(func() -> bool: return g.me == g.Me.DRIVE, 200)
	g.hud.stick = Vector2.ZERO
	await _finish("glider")

	await _enter("bridge")
	await _until(func() -> bool: return g.pos.z >= g.docks.path.crest.z + 2.0, 650)
	g.hud.stick = Vector2.ZERO
	_tap(g.hud._pad())
	await _until(func() -> bool: return g.it == g.It.READY, 300)
	g.hud.stick = Vector2(0, 1)
	await _until(func() -> bool: return g.pos.z >= g.docks.path.lip.z + 4.0, 160)
	_tap(g.hud._pad())
	_check("bridge stays solid underfoot", g.it == g.It.READY and g._on_bridge())
	await _finish("bridge")
	await _wait(60)
	_check("bridge folds itself after the last step", g.it == g.It.POCKET and g.world.map.bridge.is_empty())


func _crossings() -> void:
	g.restart()
	var map_point: Vector2 = Vector2(80, 80) * g.hud._unit
	_touch(3, map_point, true)
	_touch(3, map_point, false, true)
	await _wait(2)
	_check("a cancelled tap leaves navigation alone", g.hud.dock_title == "DOCKS CROSSING")
	_touch(3, map_point, true)
	_slide(3, map_point + Vector2(0, -150))
	_check("dragging on the map still moves", g.hud.stick.y > 0.95)
	_touch(3, map_point, false)
	_touch(3, map_point, true)
	_touch(3, map_point, false)
	await _wait(2)
	_check("tap the map for Kilns", g.hud.dock_title.begins_with("KILNS"))
	var forward := Vector2(0, 1)
	g.restart()
	g.pick("car")
	await _at(g.crossings.routes[0].start, PI / 2.0)
	g.hud.stick = forward
	var failed := await _until(func() -> bool: return g.crossings.phase == g.crossings.Phase.MISSED, 660)
	_check("running off the Kilns roof gives no part", failed and g.crossings.earned.is_empty())
	for r in g.crossings.routes:
		g.restart()
		g.pick({"forge": "robot", "bloom": "bridge", "swift": "glider", "tide": "bridge",
			"jet": "car", "pulse": "bike"}[r.part])
		var yaw := atan2(r.way.x, r.way.z)
		if r.part == "bloom":
			await _at(r.approach, PI)
			g.hud.stick = forward
			await _until(func() -> bool: return g.pos.z < 58, 400)
			g.hud.stick = Vector2.ZERO
			g.cam_yaw = yaw
			await _wait(12)
		else:
			await _at(r.start, yaw)
		_check(r.title + " starts on foot", g.crossings.active == r)
		if r.part == "forge":
			_tap(g.hud._pad())
			await _until(func() -> bool: return g.car.formed == 1, 500)
			g.hud.stick = forward
			await _until(func() -> bool: return g.me == g.Me.DRIVE and g.body.pos.x >= -53, 700)
			_tap(g.hud._jump())
		elif r.part == "swift":
			g.hud.stick = forward
			await _until(func() -> bool: return g.pos.x < 78, 400)
			_tap(g.hud._pad())
			await _until(func() -> bool: return g.me == g.Me.DRIVE, 200)
			g.hud.stick = Vector2.ZERO
		elif g.kind == "bridge":
			for i in r.legs.size():
				var edge: Vector3 = r.legs[i].a
				g.hud.stick = forward
				await _until(func() -> bool: return (edge - g.pos).dot(r.way) < 6, 600)
				g.hud.stick = Vector2.ZERO
				_tap(g.hud._pad())
				await _until(func() -> bool: return g.it == g.It.READY, 160)
				g.hud.stick = forward
				if i == 0 and r.legs.size() > 1:
					await _until(func() -> bool: return g.crossings.leg == 1, 280)
					_check("one stack is only halfway", g.crossings.leg == 1 and not g.crossings.earned.has(r.part))
		else:
			g.hud.stick = forward
			await _wait(18)
			_tap(g.hud._pad())
		var won := await _until(func() -> bool: return g.crossings.phase == g.crossings.Phase.WON, 970)
		g.hud.stick = Vector2.ZERO
		_check(r.title + " earns " + r.prize, won and g.crossings.earned.has(r.part), str(g.world.focus.snappedf(0.1)))
		await _wait(145)
		_check(r.title + " plays Nia's transmission", g.hud.dock_hint == r.radio)
		if r.part == "pulse":
			await _wait(176)
			_check("Nia explains the Core", g.hud.dock_hint == r.reply)
		_tap(g.hud._small(1))
		_check(r.title + " retries locally", g.pos.distance_to(r.start) <= 3.1 and g.it == g.It.POCKET)
	await _close_game()
	await _open_game()
	_check("all parts survive reopening with Dock Wing", g.crossings.earned.size() == 6 and g.docks.earned)
	_check("wheel and arm fittings follow the moving joints", g.car._groups.FL.has_node("tide") and g.garage.robot[0]._groups.foreR.has_node("forge"))
	_check("car has Bloom paint and Pulse lights", g.parts.fitted("paint") == "bloom" and g.car._groups.base.has_node("pulse"))
	g.parts.fit("wheels_steel")
	_check("Cube Works can take a won part off", not g.car._groups.FL.get_node("tide").visible and g.car._groups.base.get_node("jet").visible)
	g.parts.fit("tide")
	_check("and put it back on", g.car._groups.FL.get_node("tide").visible)
	_check("wings and boosters fitted", g.garage.glider[0]._groups.base.has_node("swift") and g.car._groups.base.has_node("jet"))
