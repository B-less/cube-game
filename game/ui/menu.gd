class_name Menu
extends Control
## The start screen, the pause screen and the settings.

signal play_pressed # from the start screen
signal resumed
signal restart_pressed
signal title_pressed
signal quality_picked(level: int)

var parts: Parts
var on_title := false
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
	var b := GameSkin.button(text, 76)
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
	_add("Settings", settings)
	_box.add_child(GameSkin.label("%d places found    %d of %d parts" % [parts.found.size(), parts.owned.size(), Parts.CATALOG.size()], 23, Color(GameSkin.INK, 0.75)))


func pause(quality: int) -> void:
	_quality = quality
	on_title = false
	visible = true
	get_tree().paused = true
	_shade.color.a = 0.62
	_clear()
	_box.add_child(GameSkin.label("Paused", 72))
	_add("Resume", resume).name = "Resume"
	_add("Settings", settings)
	_add("Back to the start", func() -> void:
		resume()
		restart_pressed.emit())
	_add("Title screen", func() -> void:
		resume()
		title_pressed.emit())


func resume() -> void:
	visible = false
	get_tree().paused = false
	resumed.emit()


func settings() -> void:
	_clear()
	_box.add_child(GameSkin.label("Settings", 72))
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
	if on_title:
		title()
	elif get_tree().paused:
		pause(_quality)
