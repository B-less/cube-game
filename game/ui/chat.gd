class_name Chat
extends Control
## Typed messages between the players of one room. The newest lines stand beside the
## map and in a bubble over the sender's head. Nothing is stored: leaving the room,
## or closing the game, forgets every word.
## The writing box sits at the top because a phone's keyboard covers the lower half.

signal opened
signal closed

const LONGEST := 80
const SHOW := 9.0 # seconds a line stays beside the map
const KEEP := 30
const BURST := 5 # a friend may send this many at once, then one a second

var online: Online
var parts: Parts
var lines: Array[Dictionary] = [] # id, text, at
var muted := {} # id -> true, until they leave the room
var is_open := false
var _t := 0.0
var _sent_at := -10.0
var _room_left := {} # id -> how many messages they may still send now
var _panel := PanelContainer.new()
var _past := VBoxContainer.new()
var _mutes := HBoxContainer.new()
var _box := LineEdit.new()


func setup(p_online: Online, p_parts: Parts) -> void:
	online = p_online
	parts = p_parts
	process_mode = PROCESS_MODE_ALWAYS
	theme = GameSkin.theme()
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_panel.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	_panel.offset_left = 150
	_panel.offset_right = -150
	_panel.offset_top = 10
	_panel.visible = false
	add_child(_panel)
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 8)
	_panel.add_child(all)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	all.add_child(row)
	_box.max_length = LONGEST
	_box.placeholder_text = "Write to your friends"
	_box.custom_minimum_size.y = 64
	_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_box.add_theme_font_size_override("font_size", 30)
	_box.add_theme_stylebox_override("normal", GameSkin.flat(Color(0.02, 0.03, 0.06, 0.95), GameSkin.LIME))
	_box.add_theme_stylebox_override("focus", GameSkin.flat(Color(0, 0, 0, 0), GameSkin.LIME))
	_box.text_submitted.connect(func(_all: String) -> void: _send_box())
	row.add_child(_box)
	for b: Array in [["Send", _send_box], ["Close", close]]:
		var button := GameSkin.button(b[0], 64)
		button.name = b[0]
		button.custom_minimum_size.x = 120
		button.size_flags_horizontal = SIZE_SHRINK_END
		button.focus_mode = FOCUS_NONE # keeps the keyboard up until the press is done
		button.pressed.connect(b[1])
		row.add_child(button)
	_past.add_theme_constant_override("separation", 0)
	all.add_child(_past)
	_mutes.add_theme_constant_override("separation", 8)
	all.add_child(_mutes)
	online.net.left.connect(_forget)
	online.net.joined.connect(clear)
	online.net.ended.connect(clear)


func allowed() -> bool:
	return parts.settings.chat > 0.5


## Chat needs a room with somebody in it.
func ready_to_use() -> bool:
	return allowed() and online.net.is_in() and not online.friends.is_empty()


func open() -> void:
	if is_open or not ready_to_use():
		return
	is_open = true
	_box.clear()
	_panel.visible = true
	_fill()
	opened.emit()
	_box.grab_focus()


func close() -> void:
	if not is_open:
		return
	is_open = false
	_box.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()
	_panel.visible = false
	closed.emit()


func clear() -> void:
	close()
	lines.clear()
	muted.clear()
	_room_left.clear()


func _forget(id: int) -> void: # the next player with this colour is somebody else
	muted.erase(id)
	_room_left.erase(id)
	lines = lines.filter(func(l: Dictionary) -> bool: return l.id != id)
	if is_open:
		if ready_to_use():
			_fill()
		else:
			close()


func _send_box() -> void:
	if not send(_box.text) and clean(_box.text) != "" and ready_to_use():
		_box.grab_focus.call_deferred() # too quick after the last one: keep the words
		return
	close()


func send(text: String) -> bool:
	text = clean(text)
	if text == "" or not ready_to_use() or _t - _sent_at < 0.8:
		return false
	_sent_at = _t
	online.net.tell_team({"t": "say", "x": text})
	_add(online.net.id, text)
	return true


## From another phone, so nothing in it can be trusted.
func hear(id: int, m: Dictionary) -> void:
	var text: Variant = m.get("x")
	if not allowed() or muted.has(id) or not text is String or text.length() > LONGEST * 4:
		return
	var left: float = _room_left.get(id, BURST)
	if left < 1.0:
		return
	text = clean(text)
	if text == "":
		return
	_room_left[id] = left - 1.0
	_add(id, text)


func _add(id: int, text: String) -> void:
	lines.append({"id": id, "text": text, "at": _t})
	if lines.size() > KEEP:
		lines.pop_front()
	online.together.speak(id, text)
	if id != online.net.id:
		online.g.sounds.play("click", -4.0, 1.5)
	if is_open:
		_fill()


## One plain line: no line breaks, no hidden characters, no towers of accents.
static func clean(text: String) -> String:
	var out := ""
	var accents := 0
	for i in text.length():
		var c := text.unicode_at(i)
		if c < 32 or c in [0x2028, 0x2029]:
			out += " "
			continue
		if (c >= 127 and c < 160) or c in [0x200B, 0x200E, 0x200F, 0x2060, 0xFEFF, 0xFFFD] or (c >= 0x202A and c <= 0x202E) or (c >= 0x2066 and c <= 0x2069):
			continue
		accents = accents + 1 if c >= 0x300 and c < 0x370 else 0
		if accents < 3:
			out += String.chr(c)
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges().left(LONGEST).strip_edges()


func _who(id: int) -> String:
	return "You" if id == online.net.id else online.name_of(id)


func _fill() -> void:
	for box: Node in [_past, _mutes]:
		for old in box.get_children():
			box.remove_child(old)
			old.queue_free()
	for l: Dictionary in lines.slice(-5):
		var line := GameSkin.label("%s:  %s" % [_who(l.id), l.text], 24, Friend.COLORS[l.id % Net.SEATS].lightened(0.25))
		line.clip_text = true
		_past.add_child(line)
	if lines.is_empty():
		_past.add_child(GameSkin.label("Only this room can read it, and nothing is saved. Never share a password or phone number.", 21, Color(GameSkin.INK, 0.7)))
	for id in online.names():
		var b := GameSkin.button(("Unmute " if muted.has(id) else "Mute ") + online.name_of(id), 50)
		b.name = "Mute%d" % id
		b.focus_mode = FOCUS_NONE
		b.add_theme_font_size_override("font_size", 22)
		b.add_theme_color_override("font_color", Friend.COLORS[id % Net.SEATS])
		b.pressed.connect(mute.bind(id, not muted.has(id)))
		_mutes.add_child(b)


func mute(id: int, on: bool) -> void:
	if online.friends.has(id):
		(online.friends[id] as Friend).quiet = on
	if on:
		muted[id] = true
		lines = lines.filter(func(l: Dictionary) -> bool: return l.id != id)
		online.together.hush(id)
	else:
		muted.erase(id)
	if is_open:
		_fill()


func _process(dt: float) -> void:
	_t += dt
	for id: int in _room_left:
		_room_left[id] = minf(BURST, _room_left[id] + dt)
	if is_open and not ready_to_use():
		close()
	queue_redraw()


func _draw() -> void:
	if is_open or not online.g.hud.visible:
		return
	var u := clampf(size.y / 720.0, 0.6, 1.6)
	var recent := lines.filter(func(l: Dictionary) -> bool: return _t - l.at < SHOW).slice(-4)
	var y := 112.0 * u
	for l: Dictionary in recent:
		var a := minf(1.0, (SHOW - (_t - l.at)) * 1.5)
		var who := _who(l.id) + ":  "
		var px := int(22 * u)
		var wide := Hud.FONT.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var room := size.x * 0.56 - wide
		var text: String = l.text
		var full := minf(room, Hud.FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
		draw_rect(Rect2(206 * u, y - 21 * u, wide + full + 16 * u, 28 * u), Color(0.02, 0.05, 0.07, 0.6 * a))
		draw_string(Hud.FONT, Vector2(213 * u, y), who, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(Friend.COLORS[l.id % Net.SEATS].lightened(0.2), a))
		draw_string(Hud.FONT, Vector2(213 * u + wide, y), text, HORIZONTAL_ALIGNMENT_LEFT, room, px, Color(Hud.INK, a))
		y += 30.0 * u
