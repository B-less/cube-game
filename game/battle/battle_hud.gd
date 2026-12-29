class_name BattleHud
extends Control
## Draw over Hud. Hud owns finger IDs so releasing a skill can't drop Fire.
const WHITE := Color("fff6e4")
const BLUE := Color("6ef6ff")
const GOLD := Color("ffd265")
const RED := Color("ff6049")
const GLASS := Color("0f1422df")
const LINE := Color("fff5da83")
const WEAPONS := ["snap", "scatter", "needle", "breaker"]
var view: BattleView
var choosing := false
var slot := 0
var whizz := 0.0
var streak := Vector3.ZERO
var hit_from := Vector3.ZERO
var hurt_time := 0.0
var cracked := 0.0
var confirmed := 0.0
var final_hit := false
var message := ""
var note_time := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	hide()


func cancel() -> void:
	view.trigger = false
	view.pressed = false
	view.sighted = false
	choosing = false


func reset() -> void:
	hide()
	cracked = 0
	whizz = 0
	hurt_time = 0
	confirmed = 0
	note_time = 0


func tick(dt: float) -> void:
	show()
	hurt_time = maxf(0, hurt_time - dt)
	cracked = maxf(0, cracked - dt)
	confirmed = maxf(0, confirmed - dt)
	note_time = maxf(0, note_time - dt)
	whizz = maxf(0, whizz - dt)
	queue_redraw()


func note(text: String) -> void:
	note_time = 1.4
	message = text.to_upper()


func hurt(_amount: float, origin: Vector3, broke: bool) -> void:
	hit_from = origin
	hurt_time = 1.05
	if broke: cracked = .75


func landed(_p: Vector3, _amt: float, last: bool) -> void:
	confirmed = .22
	final_hit = last


func point(job: String) -> Vector2:
	match job:
		"move": return Vector2(150, size.y - 205)
		"fire": return size - Vector2(121, 206)
		"scope": return size - Vector2(264, 211)
		"jump": return size - Vector2(85, 350)
		"one": return size - Vector2(374, 81)
		"two": return size - Vector2(249, 81)
		"swap": return size - Vector2(109, 68)
		"cube": return Vector2(84, 280)
		"gear": return Vector2(size.x - 339, 47)
		"camera": return Vector2(size.x - 204, 47)
		"menu": return Vector2(size.x - 74, 47)
		"calm": return size * .5 + Vector2(-140, 177)
		"done": return size * .5 + Vector2(176, 177)
	return Vector2.ZERO


func _choice(i: int) -> Vector2:
	return size * .5 + Vector2(-155 + 310 * (i % 2), -33 + 83 * floori(i / 2.0))


func _kit(p: Vector2) -> void:
	var g := view.g
	if _rect(point("done"), 220, 61).has_point(p):
		choosing = false
	elif _rect(point("calm"), 310, 61).has_point(p):
		g.parts.settings.calm = 0.0 if view.reduced() else 1.0
		g.parts.save()
	for i in 2:
		if _rect(size * .5 + Vector2(-100 + i * 200, -113), 185, 51).has_point(p): slot = i
	for i in 4:
		if not _rect(_choice(i), 296, 73).has_point(p): continue
		var id: String = Powers.KIT.keys()[i]
		var other := 1 - slot
		if view.powers.chosen[other] == id:
			view.powers.chosen[other] = view.powers.chosen[slot]
		view.powers.chosen[slot] = id
		slot = other
	for i in 5:
		if _rect(size * .5 + Vector2(-244 + i * 122, 117), 116, 44).has_point(p):
			g.pick(Hud.COLORS.keys()[i])


func job(p: Vector2) -> String:
	var g := view.g
	if choosing:
		_kit(p)
		return "button"
	if _rect(point("menu"), 116, 58).has_point(p):
		g.hud.menu_pressed.emit()
		return "button"
	if not view.fight.standing(): return "button"
	for id in ["fire", "scope", "jump", "one", "two", "swap", "camera", "gear", "cube"]:
		var pad := _rect(point(id), 118, 64)
		if id in ["fire", "scope", "jump"]:
			if p.distance_to(point(id)) > (78 if id == "fire" else 58): continue
		elif not pad.has_point(p): continue
		match id:
			"fire":
				view.pressed = true
				return id
			"scope": return id
			"camera": view.first = not view.first
			"jump": g._jump()
			"one", "two": view.powers.use(0 if id == "one" else 1, g)
			"swap": view.fight.weapon = WEAPONS[(WEAPONS.find(view.fight.weapon) + 1) % 4]
			"gear":
				g.hud.clear_input()
				choosing = true
			"cube":
				if g.it == g.It.POCKET: g._throw(.45, 0)
				else: g.fold()
		return "button"
	if g.hud.offer != "" and _rect(Vector2(size.x * .5, size.y - 146), 300, 58).has_point(p):
		g.hud.offer_pressed.emit()
		return "button"
	if g.hud.chat_ready and _rect(Vector2(84, 354), 118, 54).has_point(p):
		g.hud.chat_pressed.emit()
		return "button"
	if p.x < size.x * .4 and not g.hud._has("stick"):
		g.hud.stick = Vector2.ZERO
		return "stick"
	return "look"


func _rect(p: Vector2, w: float, h: float) -> Rect2:
	return Rect2(p - Vector2(w, h) * .5, Vector2(w, h))


func _txt(p: Vector2, s: String, n: int, c := WHITE, stroke := 0) -> void:
	var offset := Vector2(-Hud.FONT.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x * .5, n * .33)
	if stroke > 0: draw_string_outline(Hud.FONT, (p + offset).round(), s, HORIZONTAL_ALIGNMENT_LEFT, -1, n, stroke, GLASS)
	draw_string(Hud.FONT, (p + offset).round(), s, HORIZONTAL_ALIGNMENT_LEFT, -1, n, c)


func _card(p: Vector2, w: float, h: float, c := GLASS) -> void:
	var x := w * .5
	var y := h * .5
	var k := minf(10, y)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-x, -y + k), p + Vector2(-x + k, -y), p + Vector2(x, -y),
		p + Vector2(x, y - k), p + Vector2(x - k, y), p + Vector2(-x, y)]), c)


func _ring(p: Vector2, r: float, c: Color, width := 2.0, f := 1.0) -> void:
	if f > 0: draw_arc(p, r, -PI / 2, TAU * f - PI / 2, 48, c, width, true)


func _bar(p: Vector2, w: float, h: float, f: float, c: Color) -> void:
	draw_rect(Rect2(p, Vector2(w, h)), Color("465066"))
	draw_rect(Rect2(p, Vector2(w * clampf(f, 0, 1), h)), c)


func _vitals() -> void:
	var f := view.fight
	var p := Vector2(31, size.y - 93)
	if not view.foot: p = Vector2(size.x * .5 - 166, 22)
	_card(p + Vector2(163, 34), 326, 70)
	var c := WHITE if f.health > 28 else RED
	draw_rect(_rect(p + Vector2(30, 36), 23, 7), c)
	draw_rect(_rect(p + Vector2(30, 36), 7, 23), c)
	_txt(p + Vector2(79, 36), str(ceili(f.health)), 36, c)
	_txt(p + Vector2(287, 19), str(ceili(f.shield)), 20, BLUE)
	_bar(p + Vector2(120, 14), 141, 10, f.shield / Fight.SHIELD, BLUE)
	_bar(p + Vector2(120, 34), 183, 18, f.health / Fight.HEALTH, c)
	for i in range(1, 5):
		draw_rect(Rect2(p + Vector2(120 + i * 36.6, 34), Vector2(2, 18)), GLASS)
	if not view.foot and view.g.me == view.g.Me.DRIVE:
		var full: float = Combat.HULL.get(view.g.kind, 100.0)
		_card(p + Vector2(163, 88), 326, 32)
		_txt(p + Vector2(62, 88), view.g.kind.to_upper(), 19, GOLD)
		_bar(p + Vector2(120, 82), 183, 12, view.g.combat.hull / full, GOLD)
	var k := 0
	for id: String in f.active:
		_txt(p + Vector2(141, -19 - k * 23), "%s    %.1f" % [id.to_upper(), f.active[id]], 19, GOLD, 4)
		k += 1


func _local(p: Vector3) -> Vector2:
	var d := p - view.eye
	return Vector2(-d.x, -d.z).rotated(view.g.cam_yaw)


func _diamond(p: Vector2, r: float, c: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2.UP * r, p + Vector2.RIGHT * r, p + Vector2.DOWN * r, p + Vector2.LEFT * r]), c)


func _pin(p: Vector3, kind: String, c: Color, word := "", hp := -1.0) -> void:
	var d := _local(p)
	var center := Vector2(119, 112)
	if d.length() > 74 and kind == "drop": return
	if d.length() > 110 and kind in ["enemy", "hidden"]: return
	var dot := center + (d * 1.06).limit_length(76)
	if kind in ["enemy", "hidden"]:
		_diamond(dot, 5, RED)
		if kind == "hidden": return
	elif kind == "exit":
		_txt(dot, "X", 19, GOLD, 3)
	else: draw_circle(dot, 4, c)
	var cam: Camera3D = view.g.cam
	if cam.is_position_behind(p) or (d.length() > 67 and kind not in ["exit", "friend"]): return
	var at := cam.unproject_position(p)
	if at.y < 84 or at.y > size.y - 108 or at.x < 54 or at.x > size.x - 54: return
	if kind == "enemy":
		_card(at, 65, 12)
		_bar(at - Vector2(28, 2.5), 56, 5, hp, c)
		_diamond(at + Vector2.UP * 15, 6, c)
		if word != "": _txt(at + Vector2.UP * 34, word, 17, c, 4)
	elif kind != "drop" or d.length() < 34:
		_diamond(at, 9, GLASS)
		_diamond(at, 6, c)
		_txt(at + Vector2.UP * 20, word + "  %dm"%roundi(d.length()), 17, c, 4)


func _radar() -> void:
	var p := Vector2(119, 112)
	draw_circle(p, 90, GLASS)
	_ring(p, 88, LINE)
	_ring(p, 44, Color("7684948f"), 1)
	for j in 4:
		var unit := Vector2.UP.rotated(view.g.cam_yaw + PI * .5 * j)
		draw_line(p + unit * 75, p + unit * 88, LINE, 2)
		if j == 2: _txt(p + unit * 93, "N", 14, WHITE, 3)
	var rivals := []
	for c in view.contacts:
		rivals.append(c.get("id", -1))
		_pin(c.at + Vector3.UP * 2.4, "enemy" if c.get("seen", true) else "hidden", RED, c.get("name", ""), c.health / maxf(.01, c.max))
	for friend: Dictionary in view.g.hud.friends:
		if not friend.get("mate", true) or friend.get("id", -2) in rivals: continue # already shown in red
		_pin(friend.at + Vector3.UP * 2.2, "friend", BLUE, friend.get("name", "ALLY"))
	for drop in view.powers.drops:
		if drop.wait <= 0: _pin(drop.p + Vector3.UP * 2.05, "drop", drop.color, drop.id.to_upper())
	_pin(Breakfield.EXIT + Vector3.UP * 3, "exit", GOLD, "EXIT")
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -12), p + Vector2(9, 10), p + Vector2(0, 6), p + Vector2(-9, 10)]), WHITE)
	_card(Vector2(119, 212), 190, 31)
	_txt(Vector2(119, 212), "THE BREAKFIELD", 20)
	var top := Vector2(size.x * .5, 40)
	var d := _local(Breakfield.EXIT)
	_card(top, 266, 39)
	_txt(top + Vector2(18, 0), "CITY BRIDGE     %d m"%d.length(), 20, GOLD)
	draw_set_transform(top - Vector2(102, 0), Vector2.UP.angle_to(d))
	draw_colored_polygon(PackedVector2Array([Vector2(0, -12), Vector2(10, 9), Vector2(0, 5), Vector2(-10, 9)]), GOLD)
	draw_set_transform(Vector2.ZERO)
	var under := "DEMO" if view.preview else "%d BROKEN" % view.fight.broken if view.fight.broken > 0 else ""
	_txt(top + Vector2(0, 36), under, 17, WHITE, 4)


func _pads() -> void:
	var g := view.g
	var f := view.fight
	var home := point("move")
	for finger: Dictionary in g.hud._fingers.values():
		if finger.job == "stick": home = finger.from
	draw_circle(home, 79, Color("0d132548"))
	_ring(home, 78, LINE)
	draw_circle(home + g.hud.stick * Vector2(1, -1) * 55, 32, Color("fff5dba9"))
	for id in ["fire", "scope", "jump"]:
		var p := point(id)
		var r := 68 if id == "fire" else 49
		var c := GOLD if id == "fire" else WHITE
		draw_circle(p, r, Color("a24925cc") if g.hud._has(id) else Color("121726b8"))
		_ring(p, r, c, 3)
		if id == "fire":
			_ring(p, 57, GOLD, 4, f.charge)
			_txt(p, "FIRE", 31)
		else: _txt(p, "AIM" if id == "scope" else "JUMP", 22)
	for i in 2:
		var id: String = view.powers.chosen[i]
		var cd: float = f.waiting.get(id, 0)
		var p := point("one" if i == 0 else "two")
		_card(p, 116, 64)
		_txt(p - Vector2(0, 11), "%.1f s"%cd if cd > 0 else "0%d"%(i + 1), 16, BLUE)
		_txt(p + Vector2(0, 9), id.to_upper(), 22)
		_bar(p + Vector2(-49, 25), 98, 4, 1 - cd / f.skills[id].wait, BLUE)
	for id in ["swap", "camera", "menu", "gear", "cube"]:
		var p := point(id)
		_card(p, 117, 56)
		var word: String = {"swap": "SWAP", "menu": "MENU", "camera": "3RD VIEW" if view.first else "1ST VIEW",
			"gear": "KIT", "cube": "THROW" if g.it == g.It.POCKET else "FOLD"}[id]
		_txt(p, word, 21)
	if g.hud.chat_ready:
		_card(Vector2(84, 354), 118, 54)
		_txt(Vector2(84, 354), "CHAT", 20)
	if g.hud.offer != "":
		var p := Vector2(size.x * .5, size.y - 146)
		_card(p, 300, 58)
		_txt(p, g.hud.offer, 21, BLUE)
	var mid := Vector2(size.x * .5, size.y - 48)
	_card(mid, 213, 58)
	_txt(mid + Vector2(0, -8), "%s      %d%%"%[f.weapon.to_upper(), roundi(f.charge * 100)], 22)
	_bar(mid + Vector2(-88, 11), 176, 7, f.charge, GOLD)


func _effects() -> void:
	var f := view.fight
	var mid := size * .5
	var calm := view.reduced()
	if cracked > 0 or f.health <= 28:
		var c := BLUE if cracked > 0 else RED
		for i in (2 if calm else 6):
			draw_rect(Rect2(Vector2.ZERO, size).grow(-i * 5), Color(c, (.4 if calm else .72) / (1 + i)), false, 5)
		_txt(mid + Vector2(0, 104), "SHIELD DOWN" if cracked > 0 else "LOW HEALTH", 23, c, 4)
	if hurt_time > 0:
		var v := _local(hit_from).normalized()
		if v.is_zero_approx(): v = Vector2.UP
		var edge := minf((mid.x - 40) / maxf(.001, absf(v.x)), (mid.y - 44) / maxf(.001, absf(v.y)))
		draw_set_transform(mid + v * edge, Vector2.UP.angle_to(v))
		draw_colored_polygon(PackedVector2Array([Vector2(-34, 13), Vector2(0, -12), Vector2(34, 13), Vector2(0, 3)]), RED)
		draw_set_transform(Vector2.ZERO)
	if whizz > 0:
		var cam: Camera3D = view.g.cam
		var normal := Vector2(streak.dot(cam.basis.x), -streak.dot(cam.basis.y)).normalized()
		if normal.is_zero_approx(): normal = Vector2.RIGHT
		var a := mid + normal * 98
		var b := mid + normal * mid.length()
		draw_line(a, b, Color(GOLD, .24 if calm else .55), 3 if calm else 8, true)
		draw_line(a, b, Color(WHITE, .45 if calm else .95), 2, true)


func _scope(mid: Vector2) -> void:
	var r := size.y * .43
	draw_arc(mid, r + size.x, 0, TAU, 96, Color("05060d"), size.x * 2.0)
	_ring(mid, r, Color("2b3244"), 9)
	_ring(mid, r - 7, Color(BLUE, .55), 2)
	for i in 4:
		var a := Vector2.UP.rotated(i * PI * .5)
		draw_line(mid + a * 26, mid + a * (r - 8), Color(BLUE, .4), 2)
		for j in range(1, 5): draw_line(mid + a * j * 58 + a.orthogonal() * 7, mid + a * j * 58 - a.orthogonal() * 7, Color(BLUE, .4), 2)


func _loadout() -> void:
	var mid := size * .5
	draw_rect(Rect2(Vector2.ZERO, size), Color("070b15a2"))
	_card(mid, 682, 467, Color("101723f9"))
	_txt(mid + Vector2.UP * 185, "CUBE SKILLS", 39)
	for i in 2:
		var p := mid + Vector2(-100 + i * 200, -113)
		_card(p, 185, 49, BLUE if i == slot else Color("27374b"))
		_txt(p, "%d    %s"%[i + 1, view.powers.chosen[i].to_upper()], 22, GLASS if i == slot else WHITE)
	for i in 4:
		var id: String = Powers.KIT.keys()[i]
		var p := _choice(i)
		_card(p, 294, 72, Color("24364a"))
		_txt(p + Vector2.UP * 14, id.to_upper(), 23, GOLD if id in view.powers.chosen else WHITE)
		_txt(p + Vector2.DOWN * 13, Powers.KIT[id].tip, 18)
	for i in 5:
		var id: String = Hud.COLORS.keys()[i]
		var p := mid + Vector2(-244 + i * 122, 117)
		_card(p, 116, 42, Color("27374b"))
		_txt(p, id.to_upper(), 19, BLUE if id == view.g.kind else WHITE)
	_card(point("calm"), 310, 56, Color("30415a"))
	_txt(point("calm"), "FX   /   "+("REDUCED" if view.reduced() else "FULL"), 22)
	_card(point("done"), 220, 56, GOLD)
	_txt(point("done"), "DONE", 24, GLASS)


func _draw() -> void:
	if not view or not view.fight.on: return
	var f := view.fight
	var mid := size * .5
	if f.out > 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color("0b1021b6"))
		_ring(mid, 118, LINE, 3)
		_ring(mid, 118, BLUE, 7, f.out / Fight.AWAY)
		_txt(mid - Vector2(0, 43), "BACK IN", 29)
		_txt(mid + Vector2(0, 23), str(ceili(f.out)), 92, GOLD)
		_txt(mid + Vector2.DOWN * 163, "THE BREAKFIELD", 24)
		return
	if view.foot and view.scoped(): _scope(mid)
	_vitals()
	if view.foot:
		_radar()
		_pads()
		draw_circle(mid, 2.5, WHITE)
		for i in 4:
			var a := Vector2.UP.rotated(i * PI * .5)
			draw_line(mid + a * 7, mid + a * 20, GLASS, 5, true)
			draw_line(mid + a * 7, mid + a * 20, WHITE, 2, true)
			if confirmed > 0:
				a = a.rotated(.7854)
				draw_line(mid + a * 11, mid + a * 26, GOLD if final_hit else BLUE, 4, true)
		if note_time > 0 or f.safe > 0:
			_txt(mid - Vector2(0, 99), message if note_time > 0 else "PROTECTED", 24, BLUE, 4)
	_effects()
	if choosing: _loadout()
