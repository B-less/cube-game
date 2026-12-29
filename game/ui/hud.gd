class_name Hud
extends Control
## Touch controls and read-outs. Left half: move or steer. Cube pad: hold, pull up
## to set the power, pull sideways to aim, let go to throw. One tap folds the car.

signal thrown(power: float, side: float)
signal tapped
signal jumped
signal quality_pressed
signal reset_pressed
signal picked(kind: String)

const FONT := preload("res://assets/fonts/Rajdhani-Bold.ttf")
const INK := Color(0.95, 0.96, 0.92)
const LIME := Color(0.80, 1.0, 0.28)
const COLORS := {"car": Color(0.80, 1.0, 0.28), "bike": Color(1.0, 0.50, 0.34), "glider": Color(0.40, 0.92, 1.0), "robot": Color(1.0, 0.80, 0.25), "bridge": Color(0.92, 0.94, 0.98)}
const RED := Color(1.0, 0.38, 0.28)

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
var dock_retry := false
var dock_won := false
var dock_title := ""
var dock_hint := ""
var dock_target := Vector3.ZERO

var _stick_id := -1
var _stick_from := Vector2.ZERO
var _look_id := -1
var _pad_id := -1
var _pad_from := Vector2.ZERO
var _said := ""
var _more := ""
var _say_t := 0.0
var _unit := 1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func clear_input() -> void:
	_stick_id = -1
	_pad_id = -1
	_look_id = -1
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
	queue_redraw()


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


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_press(e.index, e.position)
		else:
			_release(e.index)
	elif e is InputEventScreenDrag:
		if e.index == _stick_id:
			stick = ((e.position - _stick_from) / (78.0 * _unit)).limit_length(1.0) * Vector2(1, -1)
		elif e.index == _look_id:
			look += e.relative / _unit
		elif e.index == _pad_id and aiming:
			var d: Vector2 = (e.position - _pad_from) / _unit
			power = clampf(0.12 + maxf(0.0, -d.y) / 230.0, 0.0, 1.0)
			side = clampf(d.x / 190.0, -0.8, 0.8)


func _press(id: int, p: Vector2) -> void:
	for i in 5:
		if not driving and _slot(i).grow(3).has_point(p):
			picked.emit(COLORS.keys()[i])
			return
	if _small(0).has_point(p):
		quality_pressed.emit()
	elif _small(1).has_point(p):
		reset_pressed.emit()
	elif _pad().grow(12).has_point(p):
		if driving or not can_throw:
			tapped.emit()
		else:
			_pad_id = id
			_pad_from = p
			aiming = true
			power = 0.12
			side = 0.0
	elif (not driving or pilot == "robot") and _jump().grow(8).has_point(p):
		jumped.emit()
	elif p.x < size.x * 0.45 and _stick_id < 0:
		_stick_id = id
		_stick_from = p
		stick = Vector2.ZERO
	elif _look_id < 0:
		_look_id = id


func _release(id: int) -> void:
	if id == _stick_id:
		_stick_id = -1
		stick = Vector2.ZERO
	elif id == _look_id:
		_look_id = -1
	elif id == _pad_id:
		_pad_id = -1
		if aiming:
			aiming = false
			thrown.emit(0.45 if power < 0.16 else power, side)


func _text(p: Vector2, s: String, px: float, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var n := int(px * _unit)
	draw_string_outline(FONT, p, s, align, width, n, int(5 * _unit), Color(0.02, 0.05, 0.06, 0.55 * c.a))
	draw_string(FONT, p, s, align, width, n, c)


func _button(r: Rect2, s: String, on := false) -> void:
	draw_rect(r, Color(0.03, 0.07, 0.08, 0.55))
	draw_rect(r, LIME if on else Color(INK, 0.35), false, 2.0)
	_text(r.position + Vector2(0, r.size.y * 0.66), s, 21, INK, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func _draw() -> void:
	var u := _unit
	_button(_small(0), quality)
	_button(_small(1), "Retry" if dock_retry else "Restart")
	_map(Rect2(Vector2(18, 18) * u, Vector2(176, 176) * u))
	_text(Vector2(18, 220) * u, place, 22, INK)
	_text(Vector2(18, 244) * u, "%d of %d places found" % [found.size(), map.landmarks.size() if map else 0], 18, Color(INK, 0.8))
	# joystick
	var home := _stick_from if _stick_id >= 0 else Vector2(150 * u, size.y - 130 * u)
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
	_text(pad.position + Vector2(0, pad.size.y - 14 * u), "Too hard" if hot else "Fold" if driving or not can_throw else "Throw", 25, INK, HORIZONTAL_ALIGNMENT_CENTER, pad.size.x)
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
	var accent := Color("ffb43c") if dock_won else Color("45f9e3")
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
	if dock_hint != "" and not dock_won:
		var target: Vector2 = spot.call(Vector2(dock_target.x, dock_target.z))
		target = target.clamp(inner.position, inner.end)
		draw_line(mid, target, Color("45f9e3"), 2.0 * _unit)
		draw_circle(target, 5.0 * _unit, Color("45f9e3"))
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
