extends RefCounted
## Room-only controls, directions and Nia's Core event. Use wall time so aiming
## in slow motion on one phone cannot stretch a window on another phone.

const Pair := preload("res://game/crossings/pair.gd")
const Downtown := preload("res://game/world/downtown.gd")
const WINDOW := 12000
const SIGN_MS := 3500
const Markers := preload("res://game/crossings/markers.gd")
const AIM := Vector3(0, Downtown.DECK, 0)
const LIFT := Vector3(Downtown.LIFT.x, 0, Downtown.LIFT.y)

var g: Node
var pairs: Array[Pair] = []
var pin := -1
var _label: Label3D
var _target: MeshInstance3D
var _signs := {}
var _waiting := {}
var throws := {} # room seat -> local time of the verified throw
var _active := false


func setup(game: Node) -> void:
	g = game
	g.hud.sign_pressed.connect(sign_at)


func playing() -> bool:
	return g.online.net.is_in() and not g.online.friends.is_empty()


func room_changed() -> void:
	pin = -1
	_active = playing()
	_signs.clear()
	_waiting.clear()
	throws.clear()
	g.hud.signs_visible = _active
	if _active and pairs.is_empty():
		pairs = [Pair.new(g, true), Pair.new(g, false)]
		_target = Markers.new().signal_cube()
		_target.position = AIM + Vector3.UP * 2.1
		_target.visibility_range_end = 75
		g.add_child(_target)
		_label = Label3D.new()
		_label.font = Hud.FONT
		_label.font_size = 40
		_label.outline_size = 10
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.fixed_size = true
		_label.no_depth_test = true
		_label.pixel_size = 0.0011
		_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM # long lines grow upwards
		g.add_child(_label)
	if _label != null:
		_label.hide()
		_target.visible = _active
	for f: Friend in g.online.friends.values():
		f.sign = ""
	for pair in pairs:
		pair.clear()
		pair.marker.visible = _active
	g.world.core.calm = 0.0


func next_pin() -> bool:
	if not playing():
		return false
	pin = pin + 1 if pin < pairs.size() else -1
	return pin >= 0


func sign_at(i: int) -> void:
	if _active and playing() and i >= 0 and i < Hud.SIGNS.size():
		_show(g.online.net.id, Hud.SIGNS[i])
		g.online.net.tell({"t": "sign", "i": i})


## A typed line, in the same bubble as the signs.
func speak(id: int, text: String) -> void:
	if not _active:
		return
	var rows := [""]
	for word in text.split(" "):
		while word.length() > 30: # one very long word
			rows.append(word.left(30))
			word = word.substr(30)
		if rows.back() != "" and rows.back().length() + word.length() > 29:
			rows.append(word)
		else:
			rows[-1] = (rows.back() + " " + word).strip_edges()
	_show(id, "\n".join(rows).strip_edges(), SIGN_MS + text.length() * 45)


func hush(id: int) -> void:
	if _signs.has(id):
		_signs[id] = 0


func _show(id: int, text: String, ms := SIGN_MS) -> void:
	_signs[id] = Time.get_ticks_msec() + ms
	if id == g.online.net.id:
		_label.text = text
		_label.modulate = Friend.COLORS[id % Net.SEATS]
		_label.show()
	else:
		g.online.friends[id].sign = text


func receive(id: int, m: Dictionary) -> void:
	# The server supplies 'from'. JSON numbers on the wire are floats.
	if not _active or not playing() or id == g.online.net.id or not g.online.friends.has(id):
		return
	if not m.get("from") is float or m.from != id:
		return
	var now := Time.get_ticks_msec()
	match m.get("t"):
		"sign":
			var i: Variant = m.get("i")
			if m.size() == 3 and i is float and i >= 0 and i < Hud.SIGNS.size() and floorf(i) == i:
				_show(id, Hud.SIGNS[int(i)])
		"link", "sky":
			if m.size() == 3 and m.get("to") is float and m.to == g.online.net.id:
				pairs[0 if m.t == "link" else 1].receipt(id, now)
		"chorus":
			if m.size() == 2 and not throws.has(id) and not _waiting.has(id) and g.world.core.calm <= 0:
				_waiting[id] = now + 2000 # the matching position may still be in transit


func _on_deck(p: Vector3) -> bool:
	var edge := maxf(absf(p.x), absf(p.z))
	return absf(p.y - Downtown.DECK) < 0.7 and edge >= 7.8 and edge < 18.3


func _inward(p: Vector3, yaw: float) -> bool:
	return _on_deck(p) and Vector3(sin(yaw), 0, cos(yaw)).dot((AIM - p).normalized()) > 0.78


## An inward throw goes to Nia and comes back. Outward throws still launch a vehicle.
func throw_at_core(yaw: float) -> bool:
	if not playing() or g.world.core.calm > 0 or not _inward(g.pos, yaw):
		return false
	var id: int = g.online.net.id
	if not throws.has(id):
		throws[id] = Time.get_ticks_msec()
		g.online.net.tell({"t": "chorus"})
		g.world.core.burst()
	return true


func _chorus(now: int) -> void:
	for id: int in _waiting.keys():
		var f: Friend = g.online.friends[id]
		if now > _waiting[id]:
			_waiting.erase(id)
		elif f.visible and f.me == g.Me.FOOT and f.heard < 1.5 and now - f.wind_at < 2000 and _inward(f.feet, f.yaw):
			throws[id] = now
			_waiting.erase(id)
			g.world.core.burst()
	# Once everyone threw in time, allow the animation to finish even
	# if the first player's twelve seconds run out during its return.
	var full: bool = throws.size() == g.online.friends.size() + 1
	var latest := int(throws.values().max()) if full else now
	for id: int in throws.keys():
		var age: int = now - throws[id]
		if latest - throws[id] > WINDOW:
			throws.erase(id)
			continue
		if age < 1600:
			var cube: Node3D = g._cube if id == g.online.net.id else g.online.friends[id]._cube
			var state: int = g.it if id == g.online.net.id else g.online.friends[id].it
			if state != g.It.POCKET:
				continue # the player already launched a vehicle
			var t := sin(PI * age / 1600.0)
			var target := _target.position.lerp(Vector3(0, TheCore.HIGH - 7, 0), smoothstep(0.65, 1.0, t))
			cube.position = cube.position.lerp(target, minf(1, t / 0.65))
			cube.scale = Vector3.ONE * (1.0 + t * 3.0)
	if full and throws.size() == g.online.friends.size() + 1:
		if now - latest < 1600:
			return # let the last cube return
		g.world.core.calm = 18.0
		g.sounds.play("lock")
		g.hud.say("Nia  /  The Core is quiet", "My cube heard yours. I can see a way out!", 6.0)
		throws.clear()


func update() -> void:
	if playing() != _active:
		room_changed()
	if not _active:
		return
	var now := Time.get_ticks_msec()
	for id: int in _signs.keys():
		if now >= _signs[id]:
			_signs.erase(id)
			if id == g.online.net.id:
				_label.hide()
			else:
				g.online.friends[id].sign = ""
	if _label.visible:
		_label.position = g.runner.position + Vector3.UP * 2.25
		if g.me == g.Me.DRIVE:
			_label.position = g.body.pos + Vector3.UP * (8.6 if g.kind == "robot" else 2.0)
	for pair in pairs:
		pair.update(g, now)
	_chorus(now)
	if g.world.focus.distance_squared_to(AIM) < 75 * 75:
		var scale := 0.45 if g.world.core.calm > 0 else 1.0 + 0.14 * throws.size()
		_target.scale = Vector3.ONE * scale
		_target.rotation = Vector3(0.4, now * 0.0012, 0.35)
	_guide()


func _guide() -> void:
	var p: Vector3 = g.world.focus
	var hud: Hud = g.hud
	var goal := pin
	if goal < 0:
		if _on_deck(p) and (_inward(p, g.cam_yaw) or not throws.is_empty() or g.world.core.calm > 0):
			goal = pairs.size()
		elif g.crossings.active == null and g.crossings._pin < 0:
			for i in pairs.size():
				var r := pairs[i].route
				var delta := p - r.start
				if absf(delta.dot(r.way.cross(Vector3.UP))) < 7 and delta.dot(r.way) > -10 and delta.dot(r.way) < 66:
					goal = i
	if goal < 0:
		return
	hud.dock_won = false
	if goal == pairs.size():
		hud.route_colour = Hud.LIME
		hud.dock_target = AIM if _on_deck(p) else LIFT
		hud.dock_title = "NIA  /  CORE   %d of %d" % [throws.size(), g.online.friends.size() + 1]
		hud.dock_hint = "Ride a lift to my trapped cube" if not _on_deck(p) else "All throw at the green cube in 12s"
		if not throws.is_empty():
			var left := ceili((WINDOW - Time.get_ticks_msec() + int(throws.values().min())) / 1000.0)
			if throws.size() == g.online.friends.size() + 1:
				hud.dock_hint = "I hear all of you!"
			elif throws.has(g.online.net.id):
				hud.dock_hint = "Signal your friends  ·  %ds" % maxi(0, left)
			elif _on_deck(p):
				hud.dock_hint = "Throw at the green cube  ·  %ds" % maxi(0, left)
		if g.world.core.calm > 0:
			hud.dock_hint = "Your cubes stopped the split!"
			hud.dock_title = "NIA  /  CORE CALM"
		return
	var pair := pairs[goal]
	var route := pair.route
	var to_gate := route.start - p
	var near := to_gate.length() < 15 or (to_gate.dot(route.way) < 0 and absf(to_gate.dot(route.way.cross(Vector3.UP))) < 7 and to_gate.length() < 70)
	hud.route_colour = route.colour
	hud.dock_target = route.legs[0].b if near else route.start
	hud.dock_title = "%s  /  DUO" % route.title.to_upper()
	hud.dock_hint = pair.hint(g, p) if near else "Meet at the gate  ·  %d m" % to_gate.length()
