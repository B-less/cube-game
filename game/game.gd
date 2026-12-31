extends Node3D
## The cube game: pick a cube, run, throw it, catch what it builds, ride it, fold it.

enum Me { FOOT, LEAP, DRIVE, RIDE } # RIDE: in a friend's vehicle
enum It { POCKET, WIND, AIR, READY, ROOF, DRIVE, FOLD }

const GRAVITY := 17.0
const RUN := 8.2

var battle := BattleView.new()
var combat := Combat.new()
var portal := Portal.new()
var parts := Parts.new()
var shop := Shop.new()
var chat := Chat.new()
var bits := Bits.new()
var menu := Menu.new()
var title := false # the start screen is up
var crossings := preload("res://game/crossings/crossings.gd").new()
var docks := preload("res://game/docks_run.gd").new()
var online := Online.new()
var look := Look.new()
var world := World.new()
var kind := "car"
var car: Vehicle # what the cube is right now
var body: Variant # its physics: car, bike, glider or robot, all with the same functions
var bridge := Bridge.new()
var garage := {} # kind -> [Vehicle, physics]
var runner := Runner.new()
var sounds := Sounds.new()
var hud := Hud.new()
var cam := Camera3D.new()

# runner
var me := Me.FOOT
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var flip := 0.0
var me_t := 0.0
var step_t := 0.0
var side := 1.0
var leap_from := Vector3.ZERO
var mid_air := false
var gift := "" # who threw what the player is getting into
# cube and car
var it := It.POCKET
var it_t := 0.0
var aim := Vector2.ZERO
var clicks := 0
var landed := false
var fold_from := Transform3D.IDENTITY
var fold_vel := Vector3.ZERO
var threw := 0.0
var best := {} # quickest catch for each vehicle
var time := 0.0
var slow := 1.0
var hop := false # the robot should jump
var stomp := 0.0
var wrecked := false # it is coming home in pieces
var crash_t := 0.0 # slow motion left after a crash
var _junk := Vehicle.new("car") # the pieces of a parked car
var _junk_t := 9.0
var _unsaved := 0.0 # seconds since bits were picked up
# camera
var cam_yaw := 0.0
var cam_pitch := 0.2
var cam_at := Vector3.ZERO
var cam_far := 5.0
var cam_side := 0.45
var cam_low := 0.0
var cam_idle := 9.0
var shake := 0.0
var punch := 0.0

var _cube := Node3D.new()
var _arc: MultiMeshInstance3D
var _mark := MeshInstance3D.new()
var _sparks: Array[CPUParticles3D] = []
var _spark_i := 0
var _keys_t := 0.0
var _ready_to_play := false


func _ready() -> void:
	add_child(look)
	add_child(world)
	world.setup(look, 1)
	for id: String in Vehicle.KINDS:
		var v := Vehicle.new(id)
		var b: Variant = {"glider": GliderPhysics, "robot": RobotPhysics}.get(id, CarPhysics).new()
		b.setup(world.map)
		if id == "bike":
			b.make_bike()
		add_child(v)
		garage[id] = [v, b]
	car = garage["car"][0]
	body = garage["car"][1]
	add_child(_junk)
	_junk.own_paint()
	add_child(bits)
	bits.setup(self)
	bits.collected.connect(_got_bits)
	add_child(bridge)
	add_child(runner)
	add_child(sounds)
	add_child(cam)
	cam.far = 900.0
	cam.near = 0.12
	_make_cube()
	_make_aim()
	_make_sparks()
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	layer.add_child(chat)
	layer.add_child(shop)
	layer.add_child(menu)
	_make_menus()
	hud.map = world.map
	hud.thrown.connect(_throw)
	hud.tapped.connect(fold)
	hud.jumped.connect(_jump)
	hud.reset_pressed.connect(crossings.retry.bind(self))
	hud.picked.connect(pick)
	hud.quality_pressed.connect(func() -> void:
		look.set_quality((look.quality + 1) % 3)
		hud.say(Look.NAMES[look.quality] + " graphics", "", 1.4))
	look.quality_changed.connect(func(q: int) -> void: hud.quality = Look.NAMES[q])
	look.load_quality()
	hud.quality = Look.NAMES[look.quality]
	if get_tree().current_scene == self: # a real game, not a test that builds its own
		parts.save_path = "user://progress.cfg"
	parts.load_file()
	if get_tree().current_scene == self:
		parts.import_old("user://docks.cfg")
	docks.setup(self)
	crossings.setup(self)
	add_child(online)
	online.setup(self)
	_make_online()
	add_child(battle)
	battle.setup(self)
	add_child(combat)
	combat.setup(self)
	add_child(portal)
	portal.setup(self)
	menu.field_pressed.connect(func() -> void: portal.travel(true))
	restart()
	if get_tree().current_scene == self:
		_show_title()


func _make_menus() -> void:
	shop.setup(parts)
	menu.setup(parts)
	parts.changed.connect(_wear_parts)
	hud.menu_pressed.connect(func() -> void:
		menu.pause(look.quality)
		hud.visible = false
		hud.clear_input())
	hud.shop_pressed.connect(_open_shop)
	shop.bought.connect(func() -> void: sounds.play("lock", -3.0, 1.3))
	shop.closed.connect(func() -> void:
		for id: String in garage:
			(garage[id][0] as Vehicle).show_at(0.0)
		cam.h_offset = 0.0
		cam_at = pos + Vector3.UP * 1.4
		if title:
			menu.title()
		else:
			hud.visible = true)
	menu.resumed.connect(func() -> void: hud.visible = true)
	menu.restart_pressed.connect(restart)
	menu.title_pressed.connect(_show_title)
	menu.character_pressed.connect(func() -> void:
		menu.visible = false
		shop.slot = "runner"
		_open_shop())
	menu.quality_picked.connect(func(q: int) -> void: look.set_quality(q))
	menu.play_pressed.connect(func() -> void:
		title = false
		hud.visible = true)


func _make_online() -> void:
	menu.online = online
	online.chat = chat
	chat.setup(online, parts)
	hud.chat_pressed.connect(chat.open)
	chat.opened.connect(func() -> void: # the game goes on, but the fingers write
		hud.visible = false
		hud.clear_input())
	chat.closed.connect(func() -> void: hud.visible = not title and not menu.visible and not shop.visible)
	hud.offer_pressed.connect(online.accept)
	online.net.joined.connect(func() -> void:
		menu.close_for_play()
		title = false
		hud.visible = true
		restart()
		pos += Vector3(1.4 * (online.net.id % Net.SEATS - 1.5), 0, -2.4 * (online.net.id / Net.SEATS)) # side by side at the start, one row for each room
		var hint := "You are %s. Give your friends the code" % online.name_of(online.net.id)
		if online.net.open:
			hint = "You are the %s room. Friends can join with the code" % Friend.TEAMS[online.net.id / Net.SEATS]
		hud.say("Room " + online.net.code, hint, 5.0))
	menu.visit_pressed.connect(visit)


## Go and stand next to a friend.
func visit(id: int) -> void:
	if not online.friends.has(id):
		return
	var f: Friend = online.friends[id]
	restart()
	var there: Vector3 = f.pos if f.me == 2 else f.feet
	pos = Vector3(there.x + 2.2, 0, there.z)
	pos.y = world.map.floor_at(pos.x, pos.z, there.y + 1.5)
	cam_at = pos + Vector3.UP * 1.4


## A friend's vehicle is now the player's: get in.
func adopt(id: String, at: Vector3, turn: Basis, v: Vector3, formed: float, air: bool, from: String) -> void:
	if me != Me.FOOT or it != It.POCKET:
		return
	if id != kind:
		_hold(id)
	body.place(at, atan2(turn.z.x, turn.z.z))
	body.pos = at
	body.vel = v
	if id in ["car", "bike"]:
		body.rot = turn
	it = It.AIR if air else It.READY
	it_t = 1.0
	landed = not air
	clicks = 24
	car.formed = formed
	car.door = Vector2.ZERO
	threw = time
	gift = from
	_get_in()


## Everything that follows from the parts and settings the player has chosen.
func _wear_parts() -> void:
	for id: String in garage:
		(garage[id][0] as Vehicle).dress(parts)
	runner.become(parts.fitted("runner"))
	crossings.wear(self)
	garage["car"][1].boost = parts.info("engine").push
	hud.turn_speed = parts.settings.look
	hud.found = parts.found
	best = parts.best
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, parts.settings.volume)))


func _show_title() -> void:
	online.leave()
	restart()
	title = true
	hud.visible = false
	menu.set_quality(look.quality)
	menu.title()


func _open_shop() -> void:
	if me != Me.FOOT or it != It.POCKET:
		return
	hud.visible = false
	hud.clear_input()
	vel = Vector3.ZERO
	runner.visible = false
	_cube.visible = false
	shop.open()


## Whatever the part belongs to turns slowly in front of the shop.
func _show_room(dt: float) -> void:
	time += dt
	var on: String = {"robot": "robot", "glider": "glider", "runner": ""}.get(shop.slot, "car")
	for id: String in garage:
		if id != on:
			(garage[id][0] as Vehicle).show_at(0.0)
	runner.visible = on == ""
	if on == "": # the player's own character
		var stand := WorldMap.Downtown.COUNTER + Vector3(0.0, 0.03, -3.0)
		runner.grip(false, dt)
		runner.transform = Transform3D(Basis(Vector3.UP, time * 0.5 + 2.9), stand)
		runner.move(0.0, false, false, dt)
		docks.wear(self, dt)
		cam.fov = 44.0
		cam.position = stand + Vector3(0.5, 1.35, -3.3)
		cam.look_at(stand + Vector3.UP * 0.95)
		cam.h_offset = -0.78
		return
	var v: Vehicle = garage[on][0]
	var spot := WorldMap.Downtown.COUNTER + Vector3(0.0, 0.03, -3.6 if on == "car" else -7.5)
	v.transform = Transform3D(Basis(Vector3.UP, time * 0.45 + 2.6), spot)
	v.show_at(1.0)
	docks.wear(self, dt)
	var far: float = {"car": 7.4, "glider": 11.5, "robot": 13.0}[on]
	cam.fov = 52.0
	cam.position = spot + Vector3(1.6, {"car": 2.1, "glider": 3.0, "robot": 4.6}[on], -far)
	cam.look_at(spot + Vector3.UP * {"car": 0.75, "glider": 1.5, "robot": 4.0}[on])
	cam.h_offset = -0.236 * far # leaves room for the list on the left


func _title_view(dt: float) -> void:
	time += dt
	var a := time * 0.06
	cam.fov = 58.0
	cam.position = pos + Vector3(-1.4 + sin(a) * 0.8, 1.5, -4.6)
	cam.look_at(pos + Vector3(4.0 + sin(a) * 1.5, 4.2, 20.0))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and _unsaved > 0.0: # the phone may never come back to us
		_unsaved = 0.0
		parts.save()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST: # the phone's back button
		if chat.is_open:
			chat.close()
		elif shop.visible:
			shop.close()
		elif menu.visible:
			if menu.on_title:
				get_tree().quit()
			else:
				menu.resume()
		else:
			hud.menu_pressed.emit()


func restart() -> void:
	battle.leave()
	online.ride = -1
	gift = ""
	wrecked = false
	crash_t = 0.0
	docks.reset()
	crossings.reset()
	hud.clear_input()
	cam_pitch = 0.2
	cam_far = 4.0
	cam_low = 0.0
	cam_side = 0.5
	shake = 0.0
	punch = 0.0
	slow = 1.0
	flip = 0.0
	hop = false
	me = Me.FOOT
	it = It.POCKET
	pos = world.map.spawn
	pos.y = world.map.height(pos.x, pos.z)
	vel = Vector3.ZERO
	yaw = world.map.spawn_yaw
	cam_yaw = yaw
	cam_at = pos + Vector3.UP * 1.4
	car.show_at(0.0)
	_clear_bridge()
	hud.clock = ""


# ================================================================ actions
func pick(id: String) -> void:
	if id == kind:
		return
	if it != It.POCKET:
		hud.say("Fold it first", "Then choose another cube", 1.6)
		return
	_hold(id)
	sounds.play("catch", -10.0, 1.3)
	hud.say({"car": "Car", "bike": "Bike", "glider": "Glider", "robot": "Giant robot", "bridge": "Bridge"}[id], {
		"car": "Fast, and strong on ramps", "bike": "Quick to form, turns in tight streets",
		"glider": "Throw it after you jump off a roof, or take off from the ground",
		"robot": "Takes 6 seconds to form. It steps over cars and jumps high",
		"bridge": "Stand at a roof edge, face the gap and throw"}[id], 3.2)


func _hold(id: String) -> void:
	kind = id
	hud.kind = id
	if id != "bridge":
		car = garage[id][0]
		body = garage[id][1]
	(look.mats["cube"] as StandardMaterial3D).albedo_color = hud.COLORS[id]
	(look.mats["cube"] as StandardMaterial3D).emission = hud.COLORS[id]


func _shot(power: float, turn: float) -> Dictionary:
	return {"yaw": cam_yaw - turn, "from": _hand() + Vector3.UP * 0.35, "power": power, "run": Vector3(vel.x, 0, vel.z)}


func _throw(power: float, turn: float) -> void:
	if it != It.POCKET or me != Me.FOOT:
		return
	it = It.WIND
	it_t = 0.0
	aim = Vector2(minf(power, 0.92) if kind in ["glider", "robot", "bridge"] else power, turn)
	yaw = cam_yaw - turn
	runner.play("throw")
	sounds.play("throw", -4.0)


func _launch() -> void:
	var s := _shot(aim.x, aim.y)
	if online.together.throw_at_core(s.yaw):
		it = It.POCKET
		return
	if kind == "bridge":
		_lay_bridge(s.yaw)
		return
	body.throw_from(s.from, s.yaw, s.power, s.run)
	it = It.AIR
	it_t = 0.0
	clicks = 0
	landed = false
	car.formed = 0.0
	car.door = Vector2.ZERO
	threw = time
	if maxf(absf(pos.x), absf(pos.z)) < 110.0:
		world.core.burst()


## Joins the marked roof edges when one is close, or runs straight ahead when not.
func _lay_bridge(way: float) -> void:
	var f := Vector3(sin(way), 0, cos(way))
	var a := pos + f * 0.8
	var b := pos + f * 15.0
	var closest := 11.0
	for g in world.map.gaps:
		for ends: Array in [[g.a, g.b], [g.b, g.a]]:
			var from: Vector3 = ends[0]
			var to: Vector3 = ends[1]
			var gap := Vector2(from.x - pos.x, from.z - pos.z).length()
			if gap < closest and absf(from.y - pos.y) < 1.5 and (to - from).normalized().dot(f) > 0.5:
				closest = gap
				var over := _flat(to - from)
				a = from - over * 1.2
				b = to + over * 1.2
	if closest == 11.0:
		var far := world.map.floor_at(b.x, b.z, pos.y + 2.5)
		b.y = far if absf(far - pos.y) < 2.5 else pos.y
	a.y += 0.10
	b.y += 0.10
	bridge.lay(a, b)
	var run := Vector2(b.x - a.x, b.z - a.z)
	world.map.bridge = {"a": a, "b": b, "width": Bridge.WIDTH, "run": run, "length2": run.length_squared()}
	it = It.AIR
	it_t = 0.0
	clicks = 0
	threw = time


func _on_bridge() -> bool:
	return absf(world.map.bridge_top(pos.x, pos.z) - pos.y) < 1.2


func _clear_bridge() -> void:
	world.map.bridge = {}
	bridge.show_at(0.0, Vector3.ZERO)


func _jump() -> void:
	if me == Me.DRIVE and kind == "robot":
		hop = true
		return
	if me == Me.FOOT and _on_ground():
		vel.y = 6.2
		sounds.play("step", 0.0, 0.8)


func fold() -> void:
	if me == Me.RIDE:
		online.hop_off()
		return
	fold_vel = Vector3.ZERO
	if kind == "bridge":
		if it != It.READY:
			return
		if _on_bridge():
			hud.say("Step off first", "It stays solid while you are on it", 1.6)
			return
		if online.someone_on_bridge():
			hud.say("Wait", "A friend is still on it", 1.6)
			return
		it = It.FOLD
		it_t = 0.0
		clicks = 24
		sounds.play("fold", -4.0)
		return
	if me == Me.DRIVE and kind != "car":
		var f := _flat(body.rot.z)
		me = Me.FOOT
		me_t = 0.0
		match kind:
			"bike":
				pos = body.pos + _flat(body.rot.x) * 0.9
				vel = f * clampf(body.vel.dot(f) * 0.6, -3.0, 12.0) + Vector3.UP * 4.6
				fold_vel = body.vel * 0.9
			"glider": # let go and fall, with the speed it had
				pos = body.pos - Vector3.UP * 0.5
				vel = Vector3(body.vel.x, clampf(body.vel.y, -6.0, 6.0) + 2.0, body.vel.z)
			"robot":
				pos = body.pos + body.rot * Vector3(0, 4.6, 2.6)
				vel = f * 4.0 + Vector3.UP * 4.0
		yaw = atan2(f.x, f.z)
		flip = 0.001 if kind != "glider" else 0.0
	elif me == Me.DRIVE:
		var f := _flat(body.rot.z)
		var left := _flat(body.rot.x)
		me = Me.FOOT
		me_t = 0.0
		pos = body.pos + left * 1.75 - f * 1.0
		vel = f * clampf(body.vel.dot(f) * 0.55, -3.0, 11.0) + left * 1.8 + Vector3.UP * 4.9
		yaw = atan2(f.x, f.z)
		flip = 0.001 if body.vel.length() > 6.0 else 0.0
		fold_vel = body.vel * 0.95
		car.door.x = 1.0
	elif it != It.READY and it != It.ROOF:
		return
	it = It.FOLD
	it_t = 0.0
	clicks = 24
	fold_from = car.transform
	sounds.play("fold", -3.0)
	Input.vibrate_handheld(20)


func _get_in() -> void:
	me = Me.LEAP
	me_t = 0.0
	var local: Vector3 = body.rot.transposed() * (pos - body.pos)
	side = -1.0 if local.x < -0.25 else 1.0
	if kind != "car":
		side = 1.0
	leap_from = pos
	mid_air = not landed or car.formed < 1.0


func _seated() -> void:
	me = Me.DRIVE
	me_t = 0.0
	it = It.DRIVE
	car.formed = 1.0
	var f: Vector3 = body.rot.z
	match kind:
		"car", "bike":
			var go := 26.0 if mid_air else 12.0
			body.vel += f * maxf(0.0, go - body.vel.dot(f))
		"glider":
			var low: bool = body.pos.y - world.map.floor_at(body.pos.x, body.pos.z, body.pos.y) < 3.5
			body.launch(low)
			if low and not hud.dock_retry:
				hud.say("Take off", "Stick down to climb, up to dive", 2.6)
	shake = 0.35
	if kind == "glider" and not mid_air:
		return
	if gift != "":
		hud.say("Nice catch!", "%s threw it" % gift, 2.4)
		gift = ""
		return
	var took := time - threw
	if not hud.dock_retry: # leave the view clear for the crossing
		if mid_air:
			hud.say("Caught in mid-air", "%.2f seconds after the throw" % took)
		elif took < best.get(kind, INF):
			hud.say("New best", "%.2f seconds after the throw" % took)
	best[kind] = minf(best.get(kind, INF), took)
	parts.save()
	hud.clock = "Best %s catch %.2f s" % [kind, best[kind]]


# ================================================================ every frame
func _process(real: float) -> void:
	real = minf(real, 0.05)
	if not _ready_to_play:
		world.focus = pos
		_ready_to_play = not world.loading()
	online.frame(real)
	if title and not shop.visible:
		world.focus = pos
		_place_runner(real)
		_title_view(real)
		return
	if shop.visible:
		_show_room(real)
		return
	if battle.fight.out <= 0 and not battle.screen.choosing:
		_keys(real)
	var want := 1.0
	crash_t = maxf(0.0, crash_t - real)
	if crash_t > 0.0:
		want = 0.22
	elif hud.aiming:
		want = 0.45
	elif it == It.AIR and it_t > 0.2 and it_t < 0.62 and kind in ["car", "bike"]:
		want = 0.40
	slow = lerpf(slow, want, 1.0 - exp(-12.0 * real))
	var dt := real * slow
	time += dt
	me_t += dt
	it_t += dt
	world.core.update(self, dt)
	if battle.fight.out <= 0:
		_move_me(dt)
	if me == Me.FOOT and (pos.x > 610 or (pos.x > 450 and absf(pos.z - 80) < 15)) and pos.y < WorldMap.SEA - 1.5:
		_out_of_water()
	_smash_cars(dt)
	_move_it(dt)
	_place_runner(dt)
	bits.frame(dt, real)
	_bits_step(dt, real)
	_draw_cube(dt)
	_draw_aim()
	portal.frame(real)
	battle.frame(real)
	if not battle.preview:
		combat.frame(real)
	if not battle.foot:
		_camera(real)
	_places()
	world.focus = body.pos if me == Me.DRIVE else pos
	docks.update(self, real)
	hud.at_shop = me == Me.FOOT and it == It.POCKET and pos.distance_to(WorldMap.Downtown.COUNTER) < 3.4
	hud.new_parts = parts.fresh.size()
	if hud.at_shop and parts.carried > 0:
		hud.say("%d bits are safe" % parts.put_away(), "Spend them at Cube Works", 2.6)
		sounds.play("found", -6.0)
	crossings.update(self, real)
	online.together.update()
	hud.chat_ready = chat.ready_to_use()
	hud.at = world.focus
	hud.yaw = cam_yaw
	hud.driving = me == Me.DRIVE or me == Me.RIDE
	hud.can_throw = it == It.POCKET
	hud.pilot = kind if me == Me.DRIVE else "ride" if me == Me.RIDE else ""
	hud.speed = online.friends[online.ride].vel.length() if me == Me.RIDE else body.vel.length()
	sounds.motor(me == Me.DRIVE and kind != "robot", body.vel.length(), maxf(0.0, hud.stick.y), real, {"bike": 1.45, "glider": 0.62}.get(kind, 1.0))
	sounds.field(battle.fight.on, world.field.fire_near(cam.position) if battle.fight.on else 999.0, real)


func _keys(dt: float) -> void: # for playing on a computer
	if chat.is_open: # those letters are words
		return
	var k := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_down", "ui_up"))
	k += Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S)))
	if k != Vector2.ZERO:
		hud.stick = k.limit_length(1.0)
		_keys_t = 0.1
	elif _keys_t > 0.0:
		_keys_t -= dt
		hud.stick = Vector2.ZERO


func _unhandled_key_input(e: InputEvent) -> void:
	if chat.is_open:
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			chat.close()
		return
	if battle.fight.out > 0 or battle.screen.choosing:
		return
	if not (e is InputEventKey) or e.echo or (title and not shop.visible) or menu.visible:
		return
	if shop.visible:
		if e.pressed and e.keycode == KEY_ESCAPE:
			shop.close()
		return
	if battle.foot and e.pressed: # fighting on a computer. F fires and Shift aims, see BattleView
		match e.keycode:
			KEY_1, KEY_2, KEY_3, KEY_4:
				battle.fight.weapon = BattleHud.WEAPONS[e.keycode - KEY_1]
				return
			KEY_Z, KEY_X:
				battle.powers.use(0 if e.keycode == KEY_Z else 1, self)
				return
			KEY_V:
				battle.first = not battle.first
				return
			KEY_F: return
	match e.keycode:
		KEY_E when e.pressed:
			if it == It.POCKET:
				_throw(0.45, 0.0)
			else:
				fold()
		KEY_F when e.pressed: fold()
		KEY_SPACE when e.pressed: _jump()
		KEY_ESCAPE when e.pressed: hud.menu_pressed.emit()
		KEY_Q when e.pressed and hud.at_shop: _open_shop()
		KEY_C when e.pressed: online.accept()
		KEY_T when e.pressed:
			chat.open()
			get_viewport().set_input_as_handled() # or the T lands in the box
		KEY_R when e.pressed: crossings.retry(self)
		KEY_G when e.pressed: hud.quality_pressed.emit()
		KEY_1 when e.pressed: pick("car")
		KEY_2 when e.pressed: pick("bike")
		KEY_3 when e.pressed: pick("glider")
		KEY_4 when e.pressed: pick("robot")
		KEY_5 when e.pressed: pick("bridge")


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z).normalized()


func _hand() -> Vector3:
	return pos + Basis(Vector3.UP, yaw) * Vector3(-0.35, 1.25, 0.35)


func _on_ground() -> bool:
	return pos.y <= world.map.floor_at(pos.x, pos.z, pos.y + 0.6) + 0.03


func _bump(p: Vector3, r: float) -> Vector3: # keep the runner out of walls
	for w in world.map.walls_near(p):
		if p.y > w.end.y - 0.35 or p.y + 1.7 < w.position.y:
			continue
		var near := Vector3(clampf(p.x, w.position.x, w.end.x), 0, clampf(p.z, w.position.z, w.end.z))
		var d := Vector3(p.x - near.x, 0, p.z - near.z)
		var gap := d.length()
		if gap >= r:
			continue
		if gap > 0.001:
			p += d / gap * (r - gap)
		else:
			var a := [p.x - w.position.x, w.end.x - p.x, p.z - w.position.z, w.end.z - p.z]
			match a.find(a.min()):
				0: p.x = w.position.x - r
				1: p.x = w.end.x + r
				2: p.z = w.position.z - r
				3: p.z = w.end.z + r
	return p


func _move_me(dt: float) -> void:
	var s := hud.stick
	if me == Me.FOOT:
		var push := Basis(Vector3.UP, cam_yaw) * Vector3(-s.x, 0, s.y)
		var ground := world.map.floor_at(pos.x, pos.z, pos.y + 0.6)
		var air := pos.y > ground + 0.05
		var flat := Vector3(vel.x, 0, vel.z)
		if push.length() > 0.08:
			var pace := RUN * battle.fight.boost("speed") if battle.foot else RUN
			flat = flat.lerp(push.limit_length(1.0) * pace, 1.0 - exp(-(1.8 if air else 9.0) * dt))
			if not hud.aiming and not battle.foot:
				yaw = lerp_angle(yaw, atan2(push.x, push.z), 1.0 - exp(-11.0 * dt))
		else:
			flat *= exp(-(0.5 if air else 8.0) * dt)
		vel = Vector3(flat.x, vel.y - GRAVITY * dt, flat.z)
		if it == It.AIR and kind in ["car", "bike", "glider"] and car.formed > 0.25 and pos.y - ground > 5.0:
			# high above the street the runner dives after what they threw
			var reach: Vector3 = (body.pos + body.vel * 0.12 - pos) * 3.4
			vel = vel.lerp(body.vel * 0.7 + reach.limit_length(26.0), 1.0 - exp(-4.5 * dt))
		pos += vel * dt
		pos = _bump(pos, 0.38)
		ground = world.map.floor_at(pos.x, pos.z, pos.y - minf(vel.y * dt, 0.0) + 0.6)
		if pos.y <= ground or (not air and vel.y <= 0.0 and pos.y - ground < 0.45):
			if vel.y < -5.5:
				runner.play("roll" if vel.y < -11.0 else "land")
				sounds.play("land", -8.0, 1.5)
				shake = maxf(shake, 0.12)
			pos.y = ground
			vel.y = 0.0
			flip = 0.0
		if hud.aiming and it == It.POCKET:
			yaw = lerp_angle(yaw, cam_yaw - hud.side, 1.0 - exp(-16.0 * dt))
		if flip > 0.0:
			flip = minf(1.0, flip + dt / 0.62)
		step_t += flat.length() * dt
		if step_t > 1.9 and not air:
			step_t = 0.0
			sounds.play("step", -12.0, randf_range(0.85, 1.15))
		if kind != "bridge":
			var gap := Vector2(body.pos.x - pos.x, body.pos.z - pos.z).length()
			var level := absf(body.pos.y - body.lift - pos.y)
			var done := car.formed >= 1.0 or kind != "robot"
			if (it == It.AIR and not body.tumbling and car.formed > 0.66 and level < (4.0 if kind == "glider" else 1.8) and gap < car.info.catch) \
					or (it == It.READY and done and car.formed > 0.6 and gap < car.info.near and level < 1.6):
				_get_in()
	elif me == Me.LEAP:
		var k := minf(1.0, me_t / car.info.leap)
		var e := 2.0 * k * k if k < 0.5 else 1.0 - 2.0 * (1.0 - k) * (1.0 - k)
		var base: Vector3 = body.pos - body.rot.y * body.lift
		var seat: Vector3 = base + body.rot * car.info.seat
		var over: Vector3 = base + body.rot * (car.info.over * Vector3(side, 1, 1))
		pos = leap_from.lerp(over, e).lerp(over.lerp(seat, e), e) + Vector3.UP * sin(e * PI) * 0.35
		yaw = lerp_angle(yaw, atan2(body.rot.z.x, body.rot.z.z), 1.0 - exp(-13.0 * dt))
		if k >= 1.0:
			_seated()
	elif me == Me.RIDE:
		var f: Friend = online.friends[online.ride]
		pos = f.car.transform * (Seats.SHOULDER if f.kind == "robot" else Vector3(-0.40, 0.15, -0.36))
		vel = f.vel
		yaw = atan2(f.rot.z.x, f.rot.z.z)


## Puts the body where it belongs, once the vehicle has moved this frame.
func _place_runner(dt: float) -> void:
	if battle.foot and me == Me.FOOT and it == It.POCKET: # in a fight the body faces where you look
		yaw = lerp_angle(yaw, cam_yaw, 1.0 - exp(-18.0 * dt))
	if me == Me.DRIVE:
		Seats.drive(runner, car, kind, me_t, dt)
	elif me == Me.RIDE:
		var f: Friend = online.friends[online.ride]
		Seats.ride(runner, f.car, f.kind, dt)
	else:
		runner.grip(false, dt)
		runner.visible = true
		var tilt := Basis.IDENTITY
		if flip > 0.0 and flip < 1.0:
			tilt = Basis(Vector3.RIGHT, smoothstep(0.0, 1.0, flip) * TAU)
		var b := Basis(Vector3.UP, yaw) * tilt
		runner.transform = Transform3D(b, pos + Vector3.UP * 0.95 - b * Vector3(0, 0.95, 0))
		runner.move(Vector2(vel.x, vel.z).length() if me == Me.FOOT else 0.0, me == Me.LEAP or pos.y > world.map.floor_at(pos.x, pos.z, pos.y + 0.6) + 0.35, me == Me.LEAP and me_t > 0.2 and kind != "glider", dt)


func _move_it(dt: float) -> void:
	if kind == "bridge" and it != It.WIND:
		_move_bridge(dt)
		return
	match it:
		It.WIND:
			if it_t > 0.13:
				_launch()
			return
		It.FOLD:
			_fold_up(dt)
			return
		It.POCKET:
			return
	var control := {}
	if me == Me.DRIVE:
		var ahead: float = body.vel.dot(body.rot.z)
		var s := hud.stick
		var gas := s.y
		if s.y > -0.25 and s.length() > 0.2:
			gas = maxf(0.6, s.y)
		control = {"throttle": gas if gas > 0.0 or ahead < 1.0 else 0.0, "brake": -gas if gas < -0.2 and ahead > 1.0 else 0.0, "steer": s.x,
			"stick": s.y, "way": Basis(Vector3.UP, cam_yaw) * Vector3(-s.x, 0, s.y), "jump": hop}
		hop = false
	elif it != It.AIR:
		control = {"brake": 0.35}
	var fall: float = body.vel.y
	body.step(dt, control)
	if it == It.AIR or car.formed < 1.0:
		if it_t > (0.10 if kind == "glider" else 0.24) or it != It.AIR:
			if car.formed == 0.0:
				_spark(body.pos, 1.0)
				sounds.play("burst")
				Input.vibrate_handheld(18)
				shake = 0.25
			car.formed = minf(1.0, car.formed + dt / car.info.time)
			var c := int(car.formed * 24.0)
			if c > clicks:
				clicks = c
				sounds.play("click", -7.0, 0.8 + c * 0.035)
				if c % 4 == 0:
					_spark(body.pos + body.rot * Vector3(randf_range(-1, 1), 0.2, randf_range(-2, 2)), 0.35)
				if car.formed >= 1.0:
					sounds.play("lock", -2.0)
					if kind == "car":
						body.vel.y -= 0.4
	if it == It.AIR and body.grounded >= 2:
		landed = true
		it = It.READY
		shake = 0.45
		punch = 1.0
		sounds.play("land", 0.0)
		_spark(body.pos - Vector3.UP * 0.5, 0.7)
		Input.vibrate_handheld(30)
	elif it == It.AIR and it_t > 0.9 and body.vel.length() < 2.5 and body.rot.y.y < 0.2:
		it = It.ROOF
		hud.say("Too hard, it’s on its roof", "Fold it and throw a little softer")
	elif it == It.AIR and it_t > 6.0:
		it = It.ROOF if body.rot.y.y < 0.3 else It.READY
	if it == It.DRIVE and kind == "robot":
		_stomp()
	if it == It.DRIVE and kind == "glider" and (body.crashed or not body.flying) and me_t > 0.6:
		if body.crashed:
			_crash(body.vel)
		else:
			fold()
		return
	if it == It.DRIVE and kind in ["car", "bike"] and body.hit_hard > (19.0 if kind == "car" else 16.0):
		_crash(body.vel)
		return
	if it == It.DRIVE and kind != "robot" and fall < -7.0 and body.vel.y > fall + 5.0:
		sounds.play("land", -2.0)
		shake = 0.4
		punch = 1.0
	if body.pos.y < WorldMap.SEA - 1.5: # in the sea
		_out_of_water()
	_doors(dt)
	car.pose(body.state(), dt)


func _out_of_water() -> void:
	if me != Me.FOOT:
		me = Me.FOOT
		pos = body.pos
	it = It.POCKET
	car.show_at(0.0)
	if pos.x > 610:
		pos = Breakfield.starts()[0]
		vel = Vector3.ZERO
		cam_at = pos + Vector3.UP*1.6
		return
	var home := Vector2(pos.x, pos.z).limit_length(420.0)
	pos = Vector3(home.x, world.map.floor_at(home.x, home.y, 90.0) + 0.5, home.y)
	vel = Vector3.ZERO
	hud.say("Back on dry land", "The cube came back to you")


## Each footstep of the robot is heard and felt.
func _stomp() -> void:
	var steps: float = floorf(body.walk / 3.3)
	if steps != stomp:
		stomp = steps
		sounds.play("land", -5.0, 0.72)
		shake = maxf(shake, 0.26)
	if body.landed_hard > 0.0:
		sounds.play("burst", 0.0, 0.7)
		shake = 0.6
		punch = 1.0
		_spark(body.pos + Vector3.UP * 0.3, 1.0)
		Input.vibrate_handheld(40)


func _move_bridge(dt: float) -> void:
	match it:
		It.AIR:
			bridge.show_at(minf(1.0, bridge.formed + dt / bridge.time), runner.hand())
			if bridge.formed >= 1.0:
				it = It.READY
				sounds.play("lock", -2.0)
				shake = 0.2
		It.FOLD:
			bridge.show_at(maxf(0.0, bridge.formed - dt / 0.8), runner.hand())
			if bridge.formed <= 0.0:
				_clear_bridge()
				it = It.POCKET
				sounds.play("catch", -4.0)
				_spark(runner.hand(), 0.3)
		It.READY:
			if pos.distance_to(world.map.bridge.a) > 90.0:
				fold() # left behind: it comes home
	var c := int(bridge.formed * bridge.length / 2.0)
	if c != clicks and it != It.POCKET:
		clicks = c
		sounds.play("click", -6.0, 0.7 + c * 0.05)


func _doors(dt: float) -> void:
	if kind != "car":
		return
	var gap: float = body.pos.distance_to(pos)
	var local: float = (body.rot.transposed() * (pos - body.pos)).x
	var near := -1.0 if local < -0.25 else 1.0
	for i in 2:
		var s := 1.0 if i == 0 else -1.0
		var open = (me == Me.FOOT and (it == It.READY or it == It.AIR) and not body.tumbling and car.formed > 0.8 and gap < 8.5 and near == s) or (me == Me.LEAP and side == s)
		var was := car.door[i]
		car.door[i] = lerpf(was, 1.0, 1.0 - exp(-11.0 * dt)) if open else maxf(0.0, was - dt * 4.4)
		if was > 0.0 and car.door[i] == 0.0 and me == Me.DRIVE:
			sounds.play("door", -2.0)
			shake = maxf(shake, 0.16)


## Too fast into a wall: what it was built from flies apart, and the player rolls clear.
func _crash(v: Vector3) -> void:
	var spill := parts.carried / 2
	parts.carried -= spill
	_unsaved = maxf(_unsaved, 0.01)
	var street: float = maxf(world.map.floor_at(body.pos.x, body.pos.z, body.pos.y + 0.3), WorldMap.SEA)
	car.burst(v, street)
	car.wreck_at(0.001)
	fold_from = car.transform
	fold_vel = Vector3.ZERO
	wrecked = true
	car.formed = 0.0
	it = It.FOLD
	it_t = 0.0
	me = Me.FOOT
	me_t = 0.0
	pos = body.pos + Vector3.UP * 0.5
	vel = _flat(v) * minf(Vector2(v.x, v.z).length() * 0.5, 5.0) + Vector3.UP * 6.5
	flip = 0.001
	bits.burst(body.pos, v * 0.6, 6 + mini(spill, Bits.MOST - 6), 6 + spill, {"wreck": 1})
	crash_t = 0.55
	shake = 0.9
	punch = 1.0
	_spark(body.pos, 1.0)
	_spark(body.pos + Vector3.UP * 0.6, 0.6)
	sounds.play("crash", 2.0)
	sounds.play("burst", -2.0)
	Input.vibrate_handheld(90)
	hud.say("Crash!", "%d bits spilled. Grab them!" % spill if spill > 0 else "Throw again when the cube is back", 1.8)


## Parked cars do not stop anyone who is quick enough, or big enough.
func _smash_cars(dt: float) -> void:
	if me != Me.DRIVE or it != It.DRIVE:
		return
	var big := kind == "robot"
	if body.vel.length() < (1.2 if big else 9.0):
		return
	# a little before the bumpers touch, or the wall of the parked car would stop us first
	var next: Vector3 = body.pos + body.vel * dt * 1.5 + (Vector3.UP * 0.5 if big else Vector3.DOWN * 0.3)
	var wide: float = RobotPhysics.GIRTH + 0.4 if big else 1.4 if kind == "glider" else body.reach + 0.25
	var touch: Array[Vector3] = [next]
	if body is CarPhysics:
		for b: Vector3 in body.bumpers:
			touch.append(next + body.rot * b)
	for i in world.map.parked.size():
		var t := world.map.parked[i]
		if absf(t.origin.x - next.x) > 6.0 or absf(t.origin.z - next.z) > 6.0 or world.map.smashed.has(i):
			continue
		if (t.origin - body.pos).dot(body.vel) < 0.0 and not big or not touch.any(func(p: Vector3) -> bool: return world.map.parked_boxes[i].grow(wide).has_point(p)):
			continue
		var v: Vector3 = body.vel * 0.7
		break_parked(i, v)
		bits.burst(t.origin + Vector3.UP * 0.6, v * 0.7, 12, 12, {"car": i})
		sounds.play("crash", -2.0, randf_range(0.95, 1.1))
		if not big:
			body.vel *= 0.88
		shake = maxf(shake, 0.55)
		Input.vibrate_handheld(45)


## Shows a parked car flying apart. Also called when a friend did it.
func break_parked(i: int, v: Vector3) -> void:
	var t: Transform3D = world.map.parked[i]
	world.smash(i)
	_junk.transform = t
	_junk._paint[0].albedo_color = (look.mats["car%d" % (absi(int(t.origin.x * 7.0 + t.origin.z)) % 3)] as StandardMaterial3D).albedo_color
	_junk.burst(v, t.origin.y)
	_junk_t = 0.0
	_spark(t.origin + Vector3.UP * 0.7, 0.9)


func _got_bits(worth: int) -> void:
	if parts.carried + parts.bank == 0:
		hud.say("Bits!", "Take them to Cube Works to keep them safe", 3.6)
	parts.carried += worth
	hud.bits_pop = 1.0
	_unsaved = maxf(_unsaved, 0.01)


func _bits_step(dt: float, real: float) -> void:
	hud.bits = parts.carried
	hud.bits_safe = parts.bank
	if _junk_t < Vehicle.WRECK:
		_junk_t += dt
		_junk.wreck_at(_junk_t)
	if _unsaved > 0.0: # write now and then, not for every single one
		_unsaved += real
		if _unsaved > 4.0:
			_unsaved = 0.0
			parts.save()


func _fold_up(dt: float) -> void:
	if wrecked:
		car.wreck_at(it_t)
		if it_t >= Vehicle.WRECK:
			wrecked = false
			it = It.POCKET
			car.show_at(0.0)
			sounds.play("catch", -4.0)
			_spark(runner.hand(), 0.3)
		return
	var k := minf(1.0, it_t / 1.05)
	fold_from.origin += fold_vel * dt
	fold_vel *= exp(-2.6 * dt)
	fold_from.origin.y = lerpf(fold_from.origin.y, maxf(world.map.floor_at(fold_from.origin.x, fold_from.origin.z, fold_from.origin.y + 0.6), -1.0), 1.0 - exp(-5.0 * dt))
	car.door.x = maxf(0.0, car.door.x - dt * (0.0 if k < 0.12 else 5.0))
	car.formed = clampf(1.0 - (k - 0.10) / 0.55, 0.0, 1.0)
	var c := int(car.formed * 24.0)
	if c < clicks:
		clicks = c
		sounds.play("click", -9.0, 1.4 - (24 - c) * 0.02)
	if kind == "robot": # too big to fly home whole, it sinks as it folds
		fold_from.origin.y -= dt * 0.4
	car.transform = fold_from
	car.show_at(car.formed)
	if k >= 1.0:
		it = It.POCKET
		car.show_at(0.0)
		sounds.play("catch", -4.0)
		_spark(runner.hand(), 0.3)
		Input.vibrate_handheld(14)


# ================================================================ cube, aim, sparks
func _make_cube() -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3.ONE * 0.19
	m.mesh = b
	m.material_override = look.mats["cube"]
	_cube.add_child(m)
	for a in 3:
		for s: float in [-1.0, 1.0]:
			var p := MeshInstance3D.new()
			var q := BoxMesh.new()
			q.size = Vector3.ONE * 0.13
			q.size[a] = 0.012
			p.mesh = q
			p.material_override = look.mats["glass"]
			p.position[a] = s * 0.097
			_cube.add_child(p)
	add_child(_cube)


func _draw_cube(dt: float) -> void:
	var hand := runner.hand()
	if kind == "bridge" and it != It.POCKET and it != It.WIND:
		_cube.visible = false
		return
	match it:
		It.POCKET, It.WIND:
			_cube.visible = me == Me.FOOT
			_cube.position = hand
			_cube.scale = Vector3.ONE
			_cube.rotation += Vector3(0.9, 1.3, 0.0) * dt
		It.AIR:
			_cube.visible = car.formed < 0.22
			_cube.position = (body.pos).lerp(hand, clampf(1.0 - it_t / 0.14, 0.0, 1.0))
			_cube.scale = Vector3.ONE * (1.0 if car.formed == 0.0 else 1.9 * (1.0 - car.formed / 0.22) + 0.01)
			_cube.rotation += Vector3(14, 11, 0) * dt
		It.FOLD:
			var e := clampf((it_t / 1.05 - 0.58) / 0.42, 0.0, 1.0)
			e = e * e * (3.0 - 2.0 * e)
			_cube.visible = car.formed < 0.35
			_cube.position = (fold_from.origin + Vector3.UP * 0.55).lerp(hand, e) + Vector3.UP * sin(e * PI) * 1.9
			_cube.scale = Vector3.ONE * lerpf(1.8, 1.0, e)
			_cube.rotation += Vector3(15, 12, 0) * dt
			if e > 0.55 and e < 0.62:
				runner.play("catch")
		_:
			_cube.visible = false


func _make_aim() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var b := BoxMesh.new()
	b.size = Vector3.ONE * 0.13
	mm.mesh = b
	mm.instance_count = 30
	_arc = MultiMeshInstance3D.new()
	_arc.multimesh = mm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc.material_override = m
	_arc.visible = false
	add_child(_arc)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.90
	ring.outer_radius = 1.0
	ring.rings = 4
	_mark.mesh = ring
	_mark.material_override = m
	_mark.visible = false
	add_child(_mark)


func _draw_aim() -> void:
	var on := hud.aiming and it == It.POCKET and me == Me.FOOT
	_arc.visible = on
	_mark.visible = on
	if not on:
		return
	var s := _shot(hud.power, hud.side)
	if kind == "bridge": # nothing flies: the marked edges show where it goes
		_arc.visible = false
		_mark.visible = false
		return
	var ghost := CarPhysics.new()
	ghost.setup(world.map)
	ghost.throw_from(s.from, s.yaw, s.power if kind == "bike" or kind == "car" else minf(s.power, 0.92), s.run)
	var p := ghost.pos
	var v := ghost.vel
	var n := 0
	for i in 90:
		v.y -= CarPhysics.GRAVITY * 0.022
		p += v * 0.022
		if p.y - 0.57 <= world.map.floor_at(p.x, p.z, p.y + 0.1):
			break
		if i % 3 == 2 and n < 30:
			_arc.multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * (1.1 - n * 0.018)), p))
			n += 1
	_arc.multimesh.visible_instance_count = n
	var color: Color = Color(1.0, 0.34, 0.24) if s.power > 0.93 and kind in ["car", "bike"] else hud.COLORS[kind]
	(_arc.material_override as StandardMaterial3D).albedo_color = color
	_mark.position = Vector3(p.x, world.map.floor_at(p.x, p.z, p.y + 0.1) + 0.2, p.z)
	_mark.rotation = Vector3(0, s.yaw + PI / 4.0, 0)
	_mark.scale = Vector3(2.0, 1.0, 2.0)


func _make_sparks() -> void:
	for i in 6:
		var p := CPUParticles3D.new()
		var b := BoxMesh.new()
		b.size = Vector3.ONE * 0.05
		p.mesh = b
		p.material_override = look.mats["cube"]
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = 40
		p.lifetime = 0.7
		p.spread = 180.0
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 9.0
		p.gravity = Vector3(0, -9, 0)
		p.scale_amount_min = 0.3
		add_child(p)
		_sparks.append(p)


func _spark(at: Vector3, big: float) -> void:
	var p := _sparks[_spark_i]
	_spark_i = (_spark_i + 1) % _sparks.size()
	p.position = at
	p.initial_velocity_max = 3.0 + 8.0 * big
	p.restart()
	p.emitting = true


# ================================================================ camera and places
func _camera(dt: float) -> void:
	var in_car := me != Me.FOOT
	var body: Variant = self.body
	var car := self.car
	var kind := self.kind
	if me == Me.RIDE: # watch the friend's vehicle instead
		body = online.friends[online.ride]
		car = body.car
		kind = body.kind
	var flying := it == It.AIR and kind != "bridge"
	if hud.look != Vector2.ZERO:
		cam_yaw -= hud.look.x * 0.0045
		cam_pitch = clampf(cam_pitch + hud.look.y * 0.0032, -0.12, 1.0)
		hud.look = Vector2.ZERO
		cam_idle = 0.0
	cam_idle += dt
	if in_car and cam_idle > 1.0 and (kind != "robot" or hud.stick.length() > 0.2 or me == Me.RIDE):
		var back := 0.0
		cam_yaw = lerp_angle(cam_yaw, atan2(body.rot.z.x, body.rot.z.z) + back, 1.0 - exp(-(1.1 if kind == "robot" else 4.0) * dt))
		cam_pitch = lerpf(cam_pitch, 0.20 if kind == "robot" else 0.15, 1.0 - exp(-2.0 * dt))
	elif me == Me.FOOT and not hud.aiming and cam_idle > 1.4 and hud.stick.length() > 0.2:
		cam_yaw -= hud.stick.x * 1.2 * dt
	var speed: float = body.vel.length() if me == Me.DRIVE or me == Me.RIDE else 0.0
	var aim_at: Vector3 = (body.pos + Vector3.UP * (car.info.eye - body.lift + 0.57)) if in_car else pos + Vector3.UP * 1.45
	if not in_car and kind != "bridge" and (flying or it == It.FOLD and it_t < 0.8 or it == It.READY):
		var other: Vector3 = (body.pos if it != It.FOLD else fold_from.origin) + Vector3.UP * (2.6 if kind == "robot" else 0.0)
		aim_at += (other - aim_at).limit_length(16.0) * (0.32 if flying else 0.22)
	cam_at = cam_at.lerp(aim_at, 1.0 - exp(-(16.0 if in_car else 9.0) * dt))
	if cam_at.distance_to(aim_at) > 16.0:
		cam_at = aim_at
	var far: float = car.info.cam + speed * 0.035 if in_car else 9.5 if kind == "robot" and it in [It.AIR, It.READY, It.FOLD] else 5.6 if flying or it == It.FOLD else 3.6 if hud.aiming else 4.0
	cam_far = lerpf(cam_far, far * hud.zoom, 1.0 - exp(-4.0 * dt))
	cam_side = lerpf(cam_side, 1.8 if flying else 0.0 if in_car else 0.5, 1.0 - exp(-3.4 * dt))
	cam_low = lerpf(cam_low, 0.7 if flying else 0.0, 1.0 - exp(-3.2 * dt))
	var f := Vector3(sin(cam_yaw), 0, cos(cam_yaw))
	var right := Vector3(-f.z, 0, f.x)
	var p := cam_at - f * cam_far * cos(cam_pitch) + right * cam_side
	p.y = cam_at.y + cam_far * sin(cam_pitch) - cam_low
	if battle.fight.on:
		p = battle.pull_back(cam_at, p)
		if battle.reduced():
			shake = 0.0
	else:
		p = _bump_camera(p)
	p.y = maxf(p.y, world.map.floor_at(p.x, p.z, p.y + 0.4) + 0.4)
	cam.position = p
	cam.look_at(cam_at + f * 3.0 + Vector3.UP * 0.1)
	shake = maxf(0.0, shake - dt * 1.1)
	punch = maxf(0.0, punch - dt * 3.2)
	if shake > 0.0:
		cam.rotation += Vector3(randf() - 0.5, 0, randf() - 0.5) * shake * shake * 0.2
	cam.fov = lerpf(cam.fov, 62.0 + speed * 0.42 - (6.0 if flying else 0.0) - punch * 6.0, 1.0 - exp(-6.0 * dt))


func _bump_camera(p: Vector3) -> Vector3: # pull the camera in when a wall is in the way
	var best_t := 1.0
	for w in world.map.walls_near(cam_at) + world.map.walls_near(p):
		if w.size.x < 1.0 and w.size.z < 1.0 or w.has_point(cam_at):
			continue
		var hit: Variant = w.grow(0.25).intersects_segment(cam_at, p)
		if hit != null:
			best_t = minf(best_t, cam_at.distance_to(hit) / maxf(cam_at.distance_to(p), 0.01))
	return cam_at.lerp(p, maxf(best_t, 0.12))


func _places() -> void:
	var here := world.focus
	var name_ := "Farmland"
	if absf(here.x) < WorldMap.CITY and absf(here.z) < WorldMap.CITY:
		name_ = "The Core" if maxf(absf(here.x), absf(here.z)) < 24.0 else ["Docks", "Kilns", "Spire", "Terraces"][int(here.z > 0.0) + 2 * int(here.x > 0.0)]
	elif here.x > WorldMap.CITY and absf(here.z) < 205.0:
		name_ = "Container port"
	elif here.x < -WorldMap.CITY and absf(here.z) < 155.0:
		name_ = "Suburbs"
	elif here.z < -270.0 and here.z > -440.0 and absf(here.x) < 280.0:
		name_ = "Airfield"
	elif world.map.terrain(here.x, here.z) > 9.0:
		name_ = "Forest hills"
	if Breakfield.has_point(here):
		name_ = "The Breakfield"
	elif here.x >= 390 and absf(here.z - 80) <= 12:
		name_ = "Breakfield bridge"
	hud.place = name_
	for m in world.map.landmarks:
		if not hud.found.has(m.name) and Vector2(m.pos.x - here.x, m.pos.z - here.z).length() < 14.0:
			var won := parts.find_place(m.name)
			hud.say(m.name, "Place found" if won.is_empty() else "Won: %s. Fit it at Cube Works" % ", ".join(won), 2.6 if won.is_empty() else 4.5)
			sounds.play("found", -6.0)
