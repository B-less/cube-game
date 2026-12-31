class_name Shop
extends Control
## Inside Cube Works: pick a slot, pick a part, and see it on the car at once.
## Most parts are won in the city. Some cost bits, which crashes leave in the street.

signal closed
signal bought

const HINTS := {"runner": "Who you play as. Friends see it too", "paint": "Paints everything you throw", "wheels": "For the car", "wing": "For the car",
	"glow": "Light under the car", "engine": "The turbo speeds up faster",
	"jets": "For the car", "lights": "For the car", "robot": "For the giant robot", "glider": "For the glider"}

var parts: Parts
var slot := "paint"
var _tabs := {}
var _list := VBoxContainer.new()
var _hint: Label
var _count: Label
var _sure := "" # tapped once: the next tap buys it


func setup(p_parts: Parts) -> void:
	parts = p_parts
	theme = GameSkin.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	panel.offset_left = 24
	panel.offset_top = 24
	panel.offset_bottom = -24
	panel.offset_right = 24 + 500
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := GameSkin.label("CUBE WORKS", 44)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title)
	_count = GameSkin.label("", 22, GameSkin.LIME)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_count)
	var row := GridContainer.new()
	row.columns = 5
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	box.add_child(row)
	for id: String in Parts.SLOTS:
		var b := GameSkin.button(Parts.SLOTS[id], 54)
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(_open_slot.bind(id))
		row.add_child(b)
		_tabs[id] = b
	_hint = GameSkin.label("", 21, Color(GameSkin.INK, 0.7))
	box.add_child(_hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)
	var done := GameSkin.button("Done", 72)
	done.pressed.connect(close)
	box.add_child(done)


func open() -> void:
	visible = true
	for id: String in parts.fresh: # start where something new is waiting
		slot = Parts.CATALOG[id].slot
	_open_slot(slot)


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func _open_slot(id: String) -> void:
	slot = id
	_sure = ""
	for t: String in _tabs:
		(_tabs[t] as Button).set_pressed_no_signal(t == id)
		var new := parts.fresh.keys().any(func(p: String) -> bool: return Parts.CATALOG[p].slot == t and t != id)
		(_tabs[t] as Button).text = Parts.SLOTS[t] + (" •" if new else "")
	_hint.text = HINTS[id]
	_fill()
	for p: String in parts.fresh.keys(): # the player has now seen these
		if Parts.CATALOG[p].slot == id:
			parts.fresh.erase(p)
	parts.save()


func _fill() -> void:
	_count.text = "%d bits\n%d of %d won" % [parts.bank, parts.score().x, parts.score().y]
	for old in _list.get_children():
		_list.remove_child(old)
		old.queue_free()
	for id: String in Parts.CATALOG:
		var part: Dictionary = Parts.CATALOG[id]
		if part.slot != slot:
			continue
		var on := parts.fitted(slot) == id
		var b := GameSkin.button("", 74)
		b.name = id
		b.toggle_mode = true
		b.set_pressed_no_signal(on)
		b.disabled = not parts.has(id) and not part.has("price")
		b.pressed.connect(_choose.bind(id))
		_list.add_child(b)
		var row := HBoxContainer.new()
		row.mouse_filter = MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		row.offset_left = 16
		row.offset_right = -16
		row.add_theme_constant_override("separation", 14)
		b.add_child(row)
		var tint: Color = part.get("color", part.get("light", Color(0, 0, 0, 0)))
		if tint.a > 0.0:
			var chip := ColorRect.new()
			chip.color = tint.linear_to_srgb() if part.has("color") else tint
			chip.custom_minimum_size = Vector2(38, 38)
			chip.size_flags_vertical = SIZE_SHRINK_CENTER
			chip.mouse_filter = MOUSE_FILTER_IGNORE
			chip.modulate.a = 1.0 if parts.has(id) else 0.45
			row.add_child(chip)
		var name_ := GameSkin.label(part.name, 27, GameSkin.INK if parts.has(id) else Color(GameSkin.INK, 0.55))
		name_.size_flags_horizontal = SIZE_EXPAND_FILL
		name_.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(name_)
		var state := ("Playing" if slot == "runner" else "Fitted") if on else "New" if parts.fresh.has(id) else "" if parts.has(id) else parts.how(id)
		var ask: bool = part.has("price") and not parts.has(id)
		if ask and _sure == id:
			state = "Tap again to buy" if parts.bank >= part.price else "%d more bits" % (part.price - parts.bank)
		var note := GameSkin.label(state, 21, GameSkin.LIME if on or parts.fresh.has(id) or (ask and parts.bank >= part.price) else Color(GameSkin.INK, 0.65))
		note.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(note)


func _choose(id: String) -> void:
	if parts.has(id):
		_sure = ""
		parts.fit(id)
	elif _sure == id and parts.buy(id):
		_sure = ""
		bought.emit()
	else:
		_sure = id
	_fill()
