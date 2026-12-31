class_name Hud
extends Control
## Touch controls and read-outs. Left half: move or steer. Cube pad: hold, pull up
## to set the power, pull sideways to aim, let go to throw. One tap folds the car.
## Every finger is followed on its own, as many as the screen can feel. A free
## finger turns the camera, also one that started on a button, and two free
## fingers pinch to move the camera closer or further away.

signal thrown(power: float, side: float)
signal tapped
signal jumped
signal quality_pressed
signal menu_pressed
signal shop_pressed
signal map_tapped
signal offer_pressed
signal sign_pressed(index: int)
signal chat_pressed

const SIGNS := ["Throw it!", "Catch!", "Follow me", "Nice!"]
var signs_visible := false
var chat_ready := false
signal reset_pressed
signal picked(kind: String)

const FONT := preload("res://assets/fonts/Rajdhani-Bold.ttf")
const INK := Color(0.95, 0.96, 0.92)
const LIME := Color(0.80, 1.0, 0.28)
const COLORS := {"car": Color(0.80, 1.0, 0.28), "bike": Color(1.0, 0.50, 0.34), "glider": Color(0.40, 0.92, 1.0), "robot": Color(1.0, 0.80, 0.25), "bridge": Color(0.92, 0.94, 0.98)}
const RED := Color(1.0, 0.38, 0.28)

var battle: BattleHud
var stick := Vector2.ZERO
var look := Vector2.ZERO # camera drag since last read
var aiming := false
var power := 0.0
var side := 0.0
var driving := false
var can_throw := true
var kind := "car"
var pilot := "" # what the player is riding now
var speed := 0.0
var place := ""
var quality := "Medium"
var clock := ""
var map: WorldMap
var at := Vector3.ZERO
var yaw := 0.0
var found := {}
var at_shop := false
var offer := "" # what the button in the middle does with a friend
var friends: Array[Dictionary] = [] # at, color
var room := ""
var new_parts := 0
var turn_speed := 1.0 # how fast a finger turns the camera
var route_colour := Color("45f9e3")
var dock_retry := false
var dock_won := false
var dock_title := ""
var dock_hint := ""
var dock_target := Vector3.ZERO

var zoom := 1.0
var bits := 0
var bits_safe := 0
var bits_pop := 0.0 # jumps to 1 when some are picked up

var _fingers := {} # touch index: {job, from, at}. Jobs: stick, pad, look, button
var _said := ""
var _more := ""
var _say_t := 0.0
var _unit := 1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func clear_input() -> void:
	_fingers.clear()
	stick = Vector2.ZERO
	look = Vector2.ZERO
	aiming = false
	_say_t = 0.0


func say(text: String, more := "", seconds := 2.6) -> void:
	_said = text
	_more = more
	_say_t = seconds


func _process(dt: float) -> void:
	size = get_viewport_rect().size
	_unit = clampf(size.y / 720.0, 0.6, 1.6)
	_say_t = maxf(0.0, _say_t - dt)
	bits_pop = maxf(0.0, bits_pop - dt * 4.0)
	queue_redraw()


func _map_rect() -> Rect2:
	return Rect2(Vector2(18, 18) * _unit, Vector2(176, 176) * _unit)


func _pad() -> Rect2:
	var s := 150.0 * _unit
	return Rect2(size - Vector2(s + 34 * _unit, s + 30 * _unit), Vector2(s, s))


func _jump() -> Rect2:
	var s := 96.0 * _unit
	return Rect2(_pad().position - Vector2(s + 24 * _unit, -54 * _unit), Vector2(s, s))


## The five cubes, in a column along the right edge above the pad.
func _slot(i: int) -> Rect2:
	var s := Vector2(112, 50) * _unit
	return Rect2(Vector2(size.x - s.x - 34 * _unit, _pad().position.y - (5 - i) * (s.y + 8 * _unit) - 10 * _unit), s)


func _small(i: int) -> Rect2:
	return Rect2(Vector2(size.x - (128 * (i + 1) + 14) * _unit, 14 * _unit), Vector2(118, 46) * _unit)


func _sign(i: int) -> Rect2:
	return Rect2(Vector2(18 + 121 * (i % 2), 316 + 58 * floori(i / 2.0)) * _unit, Vector2(114, 51) * _unit)


func _chat() -> Rect2: # under the signs
	return Rect2(Vector2(18, 432) * _unit, Vector2(235, 51) * _unit)


func _shop() -> Rect2:
	var s := Vector2(330, 74) * _unit
	return Rect2(Vector2((size.x - s.x) / 2.0, size.y - s.y - 34 * _unit), s)


func _notification(what: int) -> void:
	# A call or the home button can swallow the moment the fingers lift.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		clear_input()


func _input(e: InputEvent) -> void:
	if not visible: # a menu is open
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_press(e.index, e.position)
		else:
			_release(e.index, e.canceled)
	elif e is InputEventScreenDrag and _fingers.has(e.index):
		_drag(_fingers[e.index], e.position)


func _has(job: String) -> bool:
	return _fingers.values().any(func(f: Dictionary) -> bool: return f.job == job)


func _press(id: int, p: Vector2) -> void:
	if _fingers.has(id):
		_release(id, true)
	_fingers[id] = {"job": _job(p), "from": p, "at": p}


## Decides what a new finger is for, and does what its button says.
func _job(p: Vector2) -> String:
	if battle and battle.view.foot:
		return battle.job(p)
	if signs_visible:
		for i in SIGNS.size():
			if _sign(i).has_point(p):
				sign_pressed.emit(i)
				return "button"
	if chat_ready and _chat().has_point(p):
		chat_pressed.emit()
		return "button"
	for i in 5:
		if not driving and _slot(i).grow(3).has_point(p):
			picked.emit(COLORS.keys()[i])
			return "button"
	if offer != "" and _shop().grow(10).has_point(p):
		offer_pressed.emit()
		return "button"
	if at_shop and _shop().has_point(p):
		shop_pressed.emit()
		return "button"
	if _small(0).has_point(p):
		menu_pressed.emit()
		return "button"
	if _small(1).has_point(p):
		reset_pressed.emit()
		return "button"
	if _pad().grow(12).has_point(p):
		if _has("pad"):
			return "look" # someone is already aiming
		if driving or not can_throw:
			tapped.emit()
			return "button"
		aiming = true
		power = 0.12
		side = 0.0
		return "pad"
	if (not driving or pilot == "robot") and _jump().grow(8).has_point(p):
		jumped.emit()
		return "button"
	if _map_rect().has_point(p):
		return "map"
	if p.x < size.x * 0.45 and not _has("stick"):
		stick = Vector2.ZERO
		return "stick"
	return "look"


func _drag(f: Dictionary, p: Vector2) -> void:
	var moved: Vector2 = p - f.at
	if battle and battle.view.foot:
		if battle.choosing or not battle.view.fight.standing():
			return
		if f.job in ["fire", "scope", "look"]:
			look += moved / _unit * turn_speed
			f.at = p
			return
	if f.job == "map": # keep the left side usable as a stick
		if p.distance_to(f.from) < 8 * _unit:
			return
		f.job = "look" if _has("stick") else "stick"
	if f.job == "button": # a thumb resting on a button may start to look around
		if p.distance_to(f.from) < 14.0 * _unit:
			return
		f.job = "look"
		f.at = p
		return
	var from: Vector2 = f.from
	match f.job:
		"stick":
			stick = ((p - from) / (78.0 * _unit)).limit_length(1.0) * Vector2(1, -1)
		"pad":
			if aiming:
				var d := (p - from) / _unit
				power = clampf(0.12 + maxf(0.0, -d.y) / 230.0, 0.0, 1.0)
				side = clampf(d.x / 190.0, -0.8, 0.8)
		"look":
			var free := _fingers.values().filter(func(o: Dictionary) -> bool: return o.job == "look")
			look += moved / _unit / free.size() * turn_speed
			if free.size() == 2:
				var other: Dictionary = free[0] if is_same(free[1], f) else free[1]
				var before: float = (f.at as Vector2).distance_to(other.at)
				var now := p.distance_to(other.at)
				if before > 40.0 * _unit and now > 40.0 * _unit:
					zoom = clampf(zoom * before / now, 0.65, 1.7)
	f.at = p


func _release(id: int, canceled := false) -> void:
	if not _fingers.has(id):
		return
	var job: String = _fingers[id].job
	_fingers.erase(id)
	if job == "map" and not canceled:
		map_tapped.emit()
	if job == "stick":
		stick = Vector2.ZERO
	elif job == "pad" and aiming:
		aiming = false
		if not canceled: # the phone took the touch away: keep the cube
			thrown.emit(0.45 if power < 0.16 else power, side)


func _text(p: Vector2, s: String, px: float, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var n := int(px * _unit)
	draw_string_outline(FONT, p, s, align, width, n, int(5 * _unit), Color(0.02, 0.05, 0.06, 0.55 * c.a))
	draw_string(FONT, p, s, align, width, n, c)


func _button(r: Rect2, s: String, on := false, px := 21.0) -> void:
	draw_rect(r, Color(0.03, 0.07, 0.08, 0.55))
	draw_rect(r, LIME if on else Color(INK, 0.35), false, 2.0)
	_text(r.position + Vector2(0, r.size.y * (0.66 if px < 24.0 else 0.62)), s, px, INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func _draw() -> void:
	if battle and battle.view.foot:
		return
	var u := _unit
	_button(_small(0), "Menu")
	if offer != "":
		_button(_shop(), offer, true, 34.0)
	elif at_shop:
		_button(_shop(), "Open Cube Works" + ("  (%d new)" % new_parts if new_parts > 0 else ""), true, 27.0)
	_button(_small(1), "Retry" if dock_retry else "Restart")
	_map(_map_rect())
	_text(Vector2(18, 220) * u, place, 22, INK)
	_text(Vector2(18, 244) * u, "%d of %d places found" % [found.size(), map.landmarks.size() if map else 0], 18, Color(INK, 0.8))
	_text(Vector2(18, 267) * u, "Tap map for crossings", 17, INK)
	if room != "":
		_text(Vector2(18, 294) * u, room, 19, LIME)
	if signs_visible:
		for i in SIGNS.size():
			_button(_sign(i), SIGNS[i], false, 22)
	if chat_ready:
		_button(_chat(), "Chat", false, 22)
	if bits > 0 or bits_safe > 0:
		var px := 34.0 + 10.0 * bits_pop
		var wide := FONT.get_string_size(str(bits), HORIZONTAL_ALIGNMENT_LEFT, -1, int(px * u)).x
		var at_ := Vector2(size.x - 34 * u - wide, 104 * u)
		_text(at_, str(bits), px, LIME)
		var s := (15.0 + 5.0 * bits_pop) * u
		draw_rect(Rect2(at_ + Vector2(-s - 10 * u, -s * 0.5 - 12 * u), Vector2(s, s)), LIME)
		_text(Vector2(size.x - 234 * u, 128 * u), "%d safe" % bits_safe, 18, Color(INK, 0.7), HORIZONTAL_ALIGNMENT_RIGHT, 200 * u)
	# joystick
	var home := Vector2(150 * u, size.y - 130 * u)
	for f: Dictionary in _fingers.values():
		if f.job == "stick":
			home = f.from
	draw_circle(home, 78 * u, Color(0.03, 0.07, 0.08, 0.35))
	draw_arc(home, 78 * u, 0, TAU, 40, Color(INK, 0.4), 2.0, true)
	draw_circle(home + stick * Vector2(1, -1) * 56 * u, 32 * u, Color(INK, 0.75))
	# cube pad
	var pad := _pad()
	var hot := aiming and power > 0.93 and kind in ["car", "bike"]
	var c: Color = RED if hot else COLORS[kind]
	draw_rect(pad, Color(0.03, 0.07, 0.08, 0.6))
	draw_rect(pad, c, false, 3.0)
	var m := pad.get_center() - Vector2(0, 14 * u)
	var k := 30.0 * u
	var top := m + Vector2(0, -k)
	var l := m + Vector2(-k * 0.87, -k * 0.5)
	var r := m + Vector2(k * 0.87, -k * 0.5)
	var low := Vector2(0, k)
	draw_colored_polygon([top, r, m, l], c.lightened(0.5))
	draw_colored_polygon([l, m, m + low, l + low], c)
	draw_colored_polygon([m, r, r + low, m + low], c.darkened(0.35))
	_text(pad.position + Vector2(0, pad.size.y - 14 * u), "Too hard" if hot else "Get out" if pilot == "ride" else "Fold" if driving or not can_throw else "Throw", 25, INK, HORIZONTAL_ALIGNMENT_CENTER, pad.size.x)
	if aiming:
		var bar := Rect2(pad.position + Vector2(-16 * u, pad.size.y * (1.0 - power)), Vector2(8 * u, pad.size.y * power))
		draw_rect(bar, c)
	if not driving:
		for i in 5:
			var id: String = COLORS.keys()[i]
			var q := _slot(i)
			var on := id == kind
			draw_rect(q, Color(0.03, 0.07, 0.08, 0.72 if on else 0.42))
			draw_rect(q, Color(COLORS[id], 1.0 if on else 0.35), false, 2.5 if on else 1.5)
			draw_rect(Rect2(q.position + Vector2(10, 17) * u, Vector2(16, 16) * u), Color(COLORS[id], 1.0 if can_throw or on else 0.4))
			_text(q.position + Vector2(34, 33) * u, id.capitalize(), 21, Color(INK, 1.0 if on else 0.75))
	if not driving or pilot == "robot":
		var j := _jump()
		draw_circle(j.get_center(), j.size.x / 2.0, Color(0.03, 0.07, 0.08, 0.5))
		draw_arc(j.get_center(), j.size.x / 2.0, 0, TAU, 40, Color(INK, 0.5), 2.0, true)
		_text(j.position + Vector2(0, j.size.y * 0.58), "Jump", 23, INK, HORIZONTAL_ALIGNMENT_CENTER, j.size.x)
	if driving:
		var back := 130.0 * u if pilot == "robot" else 0.0
		_text(Vector2(size.x - 420 * u - back, size.y - 60 * u), str(roundi(speed * 3.6)), 74, INK, HORIZONTAL_ALIGNMENT_RIGHT, 150 * u)
		_text(Vector2(size.x - 262 * u - back, size.y - 60 * u), "km/h", 22, INK)
	if dock_hint != "":
		_dock_label()
	elif clock != "":
		_text(Vector2(0, 46 * u), clock, 28, LIME, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if _say_t > 0.0:
		var a := minf(1.0, _say_t * 3.0)
		_text(Vector2(0, size.y * 0.26), _said, 46, Color(INK, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)
		_text(Vector2(0, size.y * 0.26 + 34 * u), _more, 25, Color(INK, a), HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _dock_label() -> void:
	var u := _unit
	var right := _small(1).position.x - 10 * u
	var width := minf(418.0 * u, right - 206 * u)
	if width < 200 * u:
		return
	var x := minf((size.x - width) * 0.5, right - width)
	var bar := Rect2(x, 14 * u, width, 71 * u)
	var accent := Color("ffb43c") if dock_won else route_colour
	draw_rect(bar, Color(0.025, 0.07, 0.1, 0.87))
	draw_rect(Rect2(bar.position, Vector2(4 * u, bar.size.y)), accent)
	_text(bar.position + Vector2(0, 26 * u), dock_title, 20, accent, HORIZONTAL_ALIGNMENT_CENTER, width)
	var px := minf(25.0, (width / u - 16.0) * 25 / FONT.get_string_size(dock_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x)
	_text(bar.position + Vector2(0, 55 * u), dock_hint, px, INK, HORIZONTAL_ALIGNMENT_CENTER, width)


## Small map: streets around the player, jump ramps in yellow, places as cubes.
func _map(r: Rect2) -> void:
	draw_rect(r, Color(0.06, 0.12, 0.12, 0.72))
	if map == null:
		return
	var zoom := r.size.x / (420.0 if driving else 260.0)
	var mid := r.get_center()
	var turn := yaw + PI
	var spot := func(p: Vector2) -> Vector2:
		var d := (p - Vector2(at.x, at.z)).rotated(turn) * zoom
		return mid + d
	var inner := r.grow(-3)
	for line in map.roads:
		for i in line.size() - 1:
			var cut := _clip(inner, spot.call(line[i]), spot.call(line[i + 1]))
			if cut.size() == 2:
				draw_line(cut[0], cut[1], Color(0.70, 0.74, 0.72, 0.8), 3.0 * _unit)
	for q in map.ramps:
		var cut := _clip(inner, spot.call(Vector2(q.a.x, q.a.z)), spot.call(Vector2(q.b.x, q.b.z)))
		if cut.size() == 2:
			draw_line(cut[0], cut[1], Color(1.0, 0.76, 0.2), 5.0 * _unit)
	for m in map.landmarks:
		var p: Vector2 = spot.call(Vector2(m.pos.x, m.pos.z))
		var edge := p.clamp(inner.position, inner.end)
		draw_rect(Rect2(edge - Vector2(4, 4) * _unit, Vector2(8, 8) * _unit), Color(LIME, 0.35) if found.has(m.name) else LIME)
	var gate: Vector2 = spot.call(Vector2(Portal.CITY.x, Portal.CITY.z)).clamp(inner.position, inner.end)
	draw_arc(gate, 6.5 * _unit, 0, TAU, 20, Color(1.0, 0.55, 0.2), 3.0 * _unit)
	for friend in friends:
		var p: Vector2 = spot.call(Vector2(friend.at.x, friend.at.z))
		draw_circle(p.clamp(inner.position, inner.end), 6.5 * _unit, Color(0, 0, 0, 0.6))
		draw_circle(p.clamp(inner.position, inner.end), 5.0 * _unit, friend.color)
	if dock_hint != "" and not dock_won:
		var target: Vector2 = spot.call(Vector2(dock_target.x, dock_target.z))
		var offset := target - mid
		target = mid + offset / maxf(1, maxf(absf(offset.x), absf(offset.y)) / (inner.size.x * 0.5))
		draw_line(mid, target, route_colour, 2.0 * _unit)
		draw_circle(target, 5.0 * _unit, route_colour)
	draw_colored_polygon([mid + Vector2(0, -9) * _unit, mid + Vector2(6, 7) * _unit, mid + Vector2(-6, 7) * _unit], INK)
	draw_rect(r, Color(INK, 0.4), false, 2.0)


func _clip(r: Rect2, a: Vector2, b: Vector2) -> PackedVector2Array:
	var lo := 0.0
	var hi := 1.0
	var d := b - a
	for axis in 2:
		if absf(d[axis]) < 0.001:
			if a[axis] < r.position[axis] or a[axis] > r.end[axis]:
				return PackedVector2Array()
			continue
		var p := (r.position[axis] - a[axis]) / d[axis]
		var q := (r.end[axis] - a[axis]) / d[axis]
		lo = maxf(lo, minf(p, q))
		hi = minf(hi, maxf(p, q))
	return PackedVector2Array([a + d * lo, a + d * hi]) if lo < hi else PackedVector2Array()
