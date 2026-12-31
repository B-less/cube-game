extends Node3D
## Play and compare the entries. Mix them freely: Claude's physics on GPT's map, and so on.
## Drag on the left to drive, tap Throw. On a keyboard: W A S D, Space throws, R resets.

const Parts := preload("res://trials/shared/car_parts.gd")
const PARTS := ["physics", "map", "forming"]
const FORM_TIME := 1.25
const INK := Color("0d2a30")

var pick := {"physics": "claude", "map": "claude", "forming": "claude"}
var car: RefCounted
var form: RefCounted
var city: Dictionary
var walls: Array[AABB] = []
var cells := {}
var parts: Array[Dictionary]
var meshes: Array[MeshInstance3D] = []
var form_t := 1.0
var stick := Vector2.ZERO
var stick_id := -1
var stick_from := Vector2.ZERO
var body := Node3D.new()
var town := Node3D.new()
var cam := Camera3D.new()
var info := Label.new()
var buttons := {}


func _ready() -> void:
	add_child(body)
	add_child(town)
	add_child(cam)
	cam.far = 700.0
	cam.fov = 65.0
	_light()
	_make_car()
	_ui()
	for part in PARTS:
		_choose(part, "claude")
	_reset()


# ---- the world that physics entries ask about
func height(x: float, z: float) -> float:
	for r: Dictionary in city.ramps:
		var run: Vector3 = (r.b - r.a).slide(Vector3.UP)
		var from := Vector3(x, 0, z) - Vector3(r.a.x, 0, r.a.z)
		var along := from.dot(run) / run.length_squared()
		if along >= 0.0 and along <= 1.0 and (from - run * along).length() <= r.width / 2.0:
			return lerpf(r.a.y, r.b.y, along)
	return 0.0


func normal(x: float, z: float) -> Vector3:
	var dx := height(x + 0.05, z) - height(x - 0.05, z)
	var dz := height(x, z + 0.05) - height(x, z - 0.05)
	if absf(dx) > 0.5 or absf(dz) > 0.5:
		return Vector3.UP
	return Vector3(-dx, 0.1, -dz).normalized()


func walls_near(pos: Vector3) -> Array[AABB]:
	var out: Array[AABB] = []
	for i: int in cells.get(Vector2i(int(floor(pos.x / 20)), int(floor(pos.z / 20))), []):
		out.append(walls[i])
	return out


# ---- choosing entries
func _choose(part: String, who: String) -> void:
	var path := "res://trials/%s/%s.gd" % [who, part]
	if not ResourceLoader.exists(path):
		info.text = "No %s entry from %s yet" % [part, who]
		return
	pick[part] = who
	var made: RefCounted = load(path).new()
	match part:
		"map":
			city = made.build(1)
			_draw_city()
		"forming":
			form = made
			form.setup(parts)
		"physics":
			car = made
	for b: Array in buttons.keys():
		buttons[b].button_pressed = pick[b[0]] == b[1]
	if car and city:
		_reset()


func _reset() -> void:
	car.setup(self)
	car.place(city.spawn, city.spawn_yaw)
	form_t = 1.0


func _throw() -> void:
	var s: Dictionary = car.state()
	var yaw := atan2(s.basis.z.x, s.basis.z.z)
	car.throw_from(s.pos + Vector3.UP * 1.6, yaw, 0.6, s.velocity.slide(Vector3.UP).limit_length(12.0))
	form_t = 0.0


func _physics_process(dt: float) -> void:
	var move := stick
	move.x += Input.get_axis("ui_left", "ui_right") + float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
	move.y += Input.get_axis("ui_down", "ui_up") + float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
	var s: Dictionary = car.state()
	var ahead: float = s.velocity.dot(s.basis.z)
	var stopping := move.y < -0.2 and ahead > 1.0
	car.step(dt, {"throttle": 0.0 if stopping else clampf(move.y, -1, 1), "brake": float(stopping), "steer": clampf(move.x, -1, 1)})
	s = car.state()
	form_t = minf(1.0, form_t + dt / FORM_TIME)
	body.transform = Transform3D(s.basis, s.pos)
	for i in parts.size():
		meshes[i].transform = form.pose(i, form_t).scaled_local(parts[i].size)
	var flat: Vector3 = s.basis.z.slide(Vector3.UP).normalized() if absf(s.basis.z.y) < 0.95 else Vector3.BACK
	var want: Vector3 = s.pos - flat * 7.5 + Vector3.UP * 3.0
	cam.position = want if cam.position.distance_to(want) > 30.0 else cam.position.lerp(want, 1.0 - exp(-7.0 * dt))
	cam.look_at(s.pos + flat * 4.0 + Vector3.UP * 1.0)
	info.text = "%d km/h   physics %s, map %s, forming %s" % [roundi(s.velocity.length() * 3.6), pick.physics, pick.map, pick.forming]


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_SPACE:
			_throw()
		elif e.keycode == KEY_R:
			_reset()
	elif e is InputEventScreenTouch:
		if e.pressed and stick_id < 0 and e.position.x < get_viewport().get_visible_rect().size.x * 0.6:
			stick_id = e.index
			stick_from = e.position
		elif not e.pressed and e.index == stick_id:
			stick_id = -1
			stick = Vector2.ZERO
	elif e is InputEventScreenDrag and e.index == stick_id:
		stick = ((e.position - stick_from) / 90.0).limit_length(1.0) * Vector2(1, -1)


# ---- drawing
func _paint(color: Color, glow := 0.0, rough := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m


func _light() -> void:
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("0d3a42")
	sky.sky_horizon_color = Color("d0705c")
	sky.ground_horizon_color = Color("d0705c")
	sky.ground_bottom_color = INK
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("7fa3ab")
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color("a8685e")
	env.fog_density = 0.0028
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, -150, 0)
	sun.light_color = Color("ffe2cc")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)


func _make_car() -> void:
	parts = Parts.make()
	var look := {
		"frame": _paint(Color("1a2629")), "wheel": _paint(Color("101416")), "body": _paint(Color("eef4ea"), 0.0, 0.3),
		"glass": _paint(Color("0b2d36"), 0.0, 0.1), "light": _paint(Color("d2ff3c"), 2.5)}
	var box := BoxMesh.new()
	var wheel := CylinderMesh.new()
	wheel.top_radius = 0.5
	wheel.bottom_radius = 0.5
	wheel.height = 1.0
	wheel.radial_segments = 20
	for p in parts:
		var holder := MeshInstance3D.new()
		if p.group == "wheel":
			var w := MeshInstance3D.new()
			w.mesh = wheel
			w.rotation.z = PI / 2
			w.material_override = look.wheel
			holder.add_child(w)
		else:
			holder.mesh = box
			holder.material_override = look[p.group]
		body.add_child(holder)
		meshes.append(holder)


func _boxes(list: Array, mat: Material, tint := false) -> void:
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = tint
	mm.mesh = BoxMesh.new()
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i][0])
		if tint:
			mm.set_instance_color(i, list[i][1])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	town.add_child(node)


func _slab(a: Vector3, size: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(size), a + size / 2.0)


func _draw_city() -> void:
	for c in town.get_children():
		c.queue_free()
	walls.clear()
	cells.clear()
	var colors := [Color("2f5560"), Color("7a4b50"), Color("c07a52"), Color("4d6a58"), Color("8a6a8c"), Color("46607c")]
	var names: Array = []
	var towers := []
	for b: Dictionary in city.buildings:
		if not names.has(b.district):
			names.append(b.district)
		var box: AABB = b.aabb
		var c: Color = colors[names.find(b.district) % colors.size()]
		towers.append([_slab(box.position, box.size), c.lightened(fposmod(box.position.x * 0.37 + box.position.z * 0.11, 0.14))])
		walls.append(box)
		var near := box.grow(8.0)
		for x in range(int(floor(near.position.x / 20)), int(floor(near.end.x / 20)) + 1):
			for z in range(int(floor(near.position.z / 20)), int(floor(near.end.z / 20)) + 1):
				var key := Vector2i(x, z)
				if not cells.has(key):
					cells[key] = []
				cells[key].append(walls.size() - 1)
	var shader := Shader.new()
	shader.code = """shader_type spatial;
varying vec3 w; varying vec3 n;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; n = NORMAL; }
float h(vec2 p) { return fract(sin(dot(p, vec2(12.99, 78.23))) * 43758.5); }
void fragment() {
	ALBEDO = COLOR.rgb; ROUGHNESS = 0.8;
	if (abs(n.y) < 0.5) {
		vec2 g = vec2((abs(n.x) > 0.5 ? w.z : w.x) / 2.2, w.y / 3.0); vec2 f = fract(g); vec2 i = floor(g);
		float far = clamp(fwidth(g.x) * 1.5, 0.0, 1.0);
		float win = step(0.2, f.x) * step(f.x, 0.8) * step(0.28, f.y) * step(f.y, 0.78) * (1.0 - far);
		float on = step(0.7, h(i + floor(n.xz * 17.0 + 0.5)));
		ALBEDO = mix(ALBEDO, vec3(0.03, 0.10, 0.12), win); EMISSION = vec3(1.0, 0.72, 0.42) * win * on * 0.9;
	}
}"""
	var glass := ShaderMaterial.new()
	glass.shader = shader
	_boxes(towers, glass, true)
	var size: float = city.half * 2.0 + 60.0
	_boxes([[_slab(Vector3(-size / 2, -0.5, -size / 2), Vector3(size, 0.44, size))]], _paint(Color("46575a")))
	var roads := []
	var lines := []
	for r: Rect2 in city.roads:
		roads.append([_slab(Vector3(r.position.x, -0.2, r.position.y), Vector3(r.size.x, 0.2, r.size.y))])
		var tall := r.size.y > r.size.x
		var k := 4.0
		while k < maxf(r.size.x, r.size.y):
			var mid := r.get_center()
			lines.append([_slab(Vector3(mid.x - 0.1, 0.0, r.position.y + k) if tall else Vector3(r.position.x + k, 0.0, mid.y - 0.1), Vector3(0.2, 0.012, 3) if tall else Vector3(3, 0.012, 0.2))])
			k += 8.0
	_boxes(roads, _paint(Color("20292c")))
	_boxes(lines, _paint(Color("dfe6d8")))
	var ramps := []
	for r: Dictionary in city.ramps:
		var way: Vector3 = r.b - r.a
		var turn := Basis.looking_at(way.normalized())
		ramps.append([Transform3D(turn.scaled_local(Vector3(r.width, 0.2, way.length())), (r.a + r.b) / 2.0 - turn.y * 0.1)])
	_boxes(ramps, _paint(Color("d2ff3c"), 0.25))
	var marks := []
	for g: Dictionary in city.gaps:
		for p: Vector3 in [g.a, g.b]:
			marks.append([Transform3D(Basis.from_scale(Vector3(1.6, 0.12, 1.6)), p + Vector3.UP * 0.07)])
	_boxes(marks, _paint(Color("5ff2ea"), 1.2))
	var lamps := []
	var crates := []
	for p: Dictionary in city.props:
		if p.kind == "lamp":
			lamps.append([_slab(p.pos - Vector3(0.08, 0, 0.08), Vector3(0.16, 6, 0.16))])
		else:
			crates.append([_slab(p.pos - Vector3(0.7, 0, 0.7), Vector3(1.4, 1.4, 1.4))])
	_boxes(lamps, _paint(INK))
	_boxes(crates, _paint(Color("c9743f")))
	var signs := []
	for l: Dictionary in city.landmarks:
		signs.append([Transform3D(Basis(Vector3(1, 0, 1).normalized(), 0.8).scaled_local(Vector3.ONE * 5.0), l.pos + Vector3.UP * 9.0)])
	_boxes(signs, _paint(Color("d2ff3c"), 0.8))


func _ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var box := VBoxContainer.new()
	box.position = Vector2(16, 12)
	layer.add_child(box)
	info.add_theme_font_size_override("font_size", 20)
	box.add_child(info)
	for part: String in PARTS:
		var row := HBoxContainer.new()
		box.add_child(row)
		for who: String in ["claude", "gpt"]:
			var b := Button.new()
			b.toggle_mode = true
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(150, 44)
			b.text = "%s: %s" % [part.capitalize(), "Claude" if who == "claude" else "GPT"]
			b.pressed.connect(func() -> void:
				_choose(part, who)
				for k: Array in buttons.keys():
					buttons[k].button_pressed = pick[k[0]] == k[1])
			row.add_child(b)
			buttons[[part, who]] = b
	var go := Button.new()
	go.text = "Throw"
	go.focus_mode = Control.FOCUS_NONE
	go.add_theme_font_size_override("font_size", 28)
	go.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	go.offset_left = -190.0
	go.offset_top = -150.0
	go.offset_right = -30.0
	go.offset_bottom = -30.0
	go.pressed.connect(_throw)
	layer.add_child(go)
