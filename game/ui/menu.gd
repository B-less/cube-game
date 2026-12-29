class_name Menu
extends Control
## The start screen, the pause screen and the settings.

signal play_pressed # from the start screen
signal field_pressed
signal resumed
signal restart_pressed
signal title_pressed
signal visit_pressed(id: int)
signal character_pressed
signal quality_picked(level: int)

var parts: Parts
var online: Online
var on_title := false
var _typed := ""
var _note := ""
var _busy := false
var _box := VBoxContainer.new()
var _shade := ColorRect.new()
var _quality := 1


func setup(p_parts: Parts) -> void:
	parts = p_parts
	process_mode = PROCESS_MODE_ALWAYS # works while the game stands still
	theme = GameSkin.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	visible = false
	_shade.color = Color(0.02, 0.02, 0.06, 0.55)
	_shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_shade)
	_box.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	_box.offset_left = 84
	_box.offset_right = 84 + 440
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_theme_constant_override("separation", 14)
	add_child(_box)


func _clear() -> void:
	for old in _box.get_children():
		_box.remove_child(old)
		old.queue_free()


func _add(text: String, done: Callable) -> Button:
	var b := GameSkin.button(text, 64)
	b.add_theme_font_size_override("font_size", 32)
	b.pressed.connect(done)
	_box.add_child(b)
	return b


func title() -> void:
	on_title = true
	visible = true
	_shade.color.a = 0.25
	_clear()
	_box.add_child(GameSkin.label("CUBE GAME", 104))
	_box.add_child(GameSkin.label("Throw it. Watch it build. Jump in.", 30, GameSkin.LIME))
	var gap := Control.new()
	gap.custom_minimum_size.y = 26
	_box.add_child(gap)
	_add("Play" if parts.found.is_empty() else "Continue", func() -> void:
		visible = false
		on_title = false
		play_pressed.emit()).name = "Play"
	_add("Play with friends", friends)
	_add("Character", func() -> void: character_pressed.emit()).name = "Character"
	_add("Settings", settings)
	_box.add_child(GameSkin.label("%d places found    %d of %d parts won" % [parts.found.size(), parts.score().x, parts.score().y], 23, Color(GameSkin.INK, 0.75)))


func pause(quality: int) -> void:
	_quality = quality
	on_title = false
	visible = true
	get_tree().paused = true
	_shade.color.a = 0.62
	_clear()
	_box.add_child(GameSkin.label("Paused", 72))
	_add("Resume", resume).name = "Resume"
	if online.net.state == Net.State.OFF:
		_add("Play with friends", friends)
	else:
		_box.add_child(GameSkin.label("Room %s%s" % [online.net.code, "   %s, open" % Friend.TEAMS[online.net.id / Net.SEATS] if online.net.open and online.net.is_in() else ""], 40, GameSkin.LIME))
		if not online.friends.is_empty():
			var row := HBoxContainer.new()
			row.name = "Friends"
			row.add_theme_constant_override("separation", 8)
			row.add_child(GameSkin.label("Go to", 24, Color(GameSkin.INK, 0.75)))
			_box.add_child(row)
			for id in online.names():
				var b := GameSkin.button(online.name_of(id), 60)
				b.clip_text = true
				b.add_theme_font_size_override("font_size", 21)
				b.add_theme_color_override("font_color", Friend.COLORS[id % Net.SEATS])
				b.pressed.connect(func() -> void:
					resume()
					visit_pressed.emit(id))
				row.add_child(b)
		_add("Leave the room", func() -> void:
			online.leave()
			pause(_quality))
	if online.net.state == Net.State.OFF:
		_add("The Breakfield", func() -> void:
			resume()
			field_pressed.emit()).name = "Breakfield"
	if online.net.is_in():
		var duel: Duel = online.g.combat.duel
		_add("Friends can hurt each other: " + ("yes" if duel.on else "no"), func() -> void:
			duel.set_rule(not duel.on)
			pause(_quality)).name = "Duel"
	_add("Settings", settings)
	_add("Back to the start", func() -> void:
		resume()
		restart_pressed.emit())
	_add("Title screen", func() -> void:
		resume()
		title_pressed.emit())


## Make a room, or type the four letters of a friend's room.
func friends(note := "") -> void:
	_note = note
	_busy = false
	if not online.net.refused.is_connected(_refused):
		online.net.refused.connect(_refused)
	_clear()
	_box.add_child(GameSkin.label("Play with friends", 48))
	_name_row()
	var row := HBoxContainer.new()
	row.name = "Kinds"
	row.add_theme_constant_override("separation", 10)
	for kind: Array in [["Make", "Private room", false], ["Open", "Open room", true]]:
		var b := GameSkin.button(kind[1], 64)
		b.name = kind[0]
		b.pressed.connect(func() -> void:
			if not _busy:
				_wait_for("Making a room...")
				online.net.make(kind[2]))
		row.add_child(b)
	_box.add_child(row)
	_box.add_child(GameSkin.label("Open: other rooms share your map. They cannot chat with you.", 19, Color(GameSkin.INK, 0.75)))
	_box.add_child(GameSkin.label("or type a friend's code", 26, Color(GameSkin.INK, 0.75)))
	var shown := GameSkin.label(_spaced(), 52, GameSkin.LIME)
	shown.name = "Code"
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(shown)
	var keys := GridContainer.new()
	keys.name = "Keys"
	keys.columns = 7
	keys.add_theme_constant_override("h_separation", 6)
	keys.add_theme_constant_override("v_separation", 6)
	_box.add_child(keys)
	for letter in Net.LETTERS:
		var b := GameSkin.button(letter, 56)
		b.name = letter
		b.pressed.connect(_type.bind(letter))
		keys.add_child(b)
	var back_key := GameSkin.button("<", 56)
	back_key.pressed.connect(func() -> void:
		if not _busy:
			_typed = _typed.left(-1) if _typed != "" else ""
			shown.text = _spaced())
	keys.add_child(back_key)
	var line := GameSkin.label(note, 24, Color(1.0, 0.62, 0.45))
	line.name = "Note"
	_box.add_child(line)
	_add("Back", back).name = "Back"


## Near the top of the page, where a phone's keyboard does not cover it.
func _name_row() -> void:
	var row := HBoxContainer.new()
	row.name = "NameRow"
	row.add_theme_constant_override("separation", 10)
	row.add_child(GameSkin.label("Your name", 26, Color(GameSkin.INK, 0.75)))
	var box := LineEdit.new()
	box.name = "Name"
	box.text = parts.player
	box.max_length = Friend.LONGEST
	box.placeholder_text = "Type a nickname"
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.custom_minimum_size.y = 54
	box.add_theme_stylebox_override("normal", GameSkin.flat(Color(0.02, 0.03, 0.06, 0.95), Color(GameSkin.LIME, 0.7)))
	box.text_changed.connect(func(text: String) -> void: parts.player = Friend.clean_name(text))
	var done := func() -> void: # friends in the room see it at once
		parts.save()
		parts.changed.emit()
	box.focus_exited.connect(done)
	box.text_submitted.connect(func(_text: String) -> void: box.release_focus())
	row.add_child(box)
	_box.add_child(row)


func _spaced() -> String:
	return " ".join((_typed + "____").left(4).split(""))


func _type(letter: String) -> void:
	if _busy or _typed.length() >= 4:
		return
	_typed += letter
	(_box.get_node("Code") as Label).text = _spaced()
	if _typed.length() == 4:
		_wait_for("Joining...")
		online.net.join(_typed)


func _wait_for(text: String) -> void:
	_busy = true
	(_box.get_node("Note") as Label).text = text


func _refused(why: String) -> void:
	_typed = ""
	if visible:
		friends({"room": "There is no room with that code", "full": "That room is full", "old": "You need the same version of the game"}.get(why, "Could not connect. Check your internet"))


## We are in a room: get out of the way.
func close_for_play() -> void:
	_typed = ""
	_busy = false
	on_title = false
	if get_tree().paused:
		resume()
	visible = false


func resume() -> void:
	visible = false
	get_tree().paused = false
	resumed.emit()


func settings() -> void:
	_clear()
	_box.add_child(GameSkin.label("Settings", 60))
	_name_row()
	_box.add_child(GameSkin.label("Graphics", 26, Color(GameSkin.INK, 0.75)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_box.add_child(row)
	var group := ButtonGroup.new()
	for i in 3:
		var b := GameSkin.button(Look.NAMES[i], 68)
		b.toggle_mode = true
		b.button_group = group
		b.set_pressed_no_signal(i == _quality)
		b.pressed.connect(func() -> void:
			_quality = i
			quality_picked.emit(i))
		row.add_child(b)
	_slider("Sound", "volume", 0.0, 1.0)
	_slider("Camera speed", "look", 0.4, 2.0)
	_add("Room chat: " + ("on" if parts.settings.chat > 0.5 else "off"), func() -> void:
		parts.settings.chat = 0.0 if parts.settings.chat > 0.5 else 1.0
		parts.changed.emit()
		settings()).name = "Chat"
	_add("Back", back).name = "Back"


func set_quality(level: int) -> void:
	_quality = level


func _slider(text: String, key: String, low: float, high: float) -> void:
	_box.add_child(GameSkin.label(text, 26, Color(GameSkin.INK, 0.75)))
	var s := HSlider.new()
	s.name = key
	s.min_value = low
	s.max_value = high
	s.step = 0.05
	s.value = parts.settings[key]
	s.custom_minimum_size.y = 44
	s.value_changed.connect(func(v: float) -> void:
		parts.settings[key] = v
		parts.changed.emit())
	s.drag_ended.connect(func(_moved: bool) -> void: parts.save())
	_box.add_child(s)


## One step back, also for the phone's own back button.
func back() -> void:
	parts.save()
	if online.net.state == Net.State.CALLING:
		online.net.leave()
	if on_title:
		title()
	elif get_tree().paused:
		pause(_quality)
