class_name Breakfield
extends Node3D
## A separate island in world coordinates. The repeated Blender pieces each
## cost a single geometry submission, including every bay of the causeway.
const CENTER := Vector3(900, 0, 0)
const EXIT := Vector3(754, 1.8, 80)
const PAD := Vector2(-118, 34)
const PITS := [Vector2(-90, 70), Vector2(-45, -35), Vector2(52, 40), Vector2(110, -30), Vector2(-10, 110)]
const STACKS := [Vector2(-53, 48), Vector2(27, -43), Vector2(-62, -92), Vector2(90, 82), Vector2(115, -45), Vector2(-14, 119)]
const TITANS := [Vector2(-76, 10), Vector2(29, 67), Vector2(17, -106)]
const STORES := [Vector2(-128, 80), Vector2(-110, 57), Vector2(-92, 32), Vector2(-65, 78), Vector2(-45, 15),
	Vector2(28, -20), Vector2(81, 2), Vector2(34, 105), Vector2(-90, -55), Vector2(-2, -65)]
const STEP := 3.0
const N := 124
static var heights := PackedFloat32Array()
const CELL := 62.0 # metres: everything small in one square is one mesh
const SEEN := [0.0, 82.0, 112.0] # how far the detailed pieces reach, for Low, Medium and High
const SEEN_BIG := [46.0, 130.0, 180.0] # the same for halls, towers and containers
var cover: Array[AABB] = []
var sky := Sky.new()
var city_sky: Sky
var city_fog: Color
var city := {} # the light of the city, to give back
var burning := false
var look: Look
var _source := {} # name -> Mesh, from tools/make_breakfield.py
var _pieces := {} # square -> [[name, place], ...]
var _near: Array[GeometryInstance3D] = []
var _far: Array[GeometryInstance3D] = []
var _solid: Array[GeometryInstance3D] = [] # wears the ruin's material
var _ground: MeshInstance3D
var _hearths: Array[Vector3] = [] # where fires burn
var _ruin: Array[ShaderMaterial] = [] # Low, and the rest
var _land_look: Array[ShaderMaterial] = []


static func has_point(p: Vector3) -> bool:
	return p.is_finite() and Vector2(p.x - 900, p.z).length_squared() <= 178 * 178


static func at(p: Vector2) -> Vector3:
	return Vector3(900 + p.x, ground(900 + p.x, p.y), p.y)


static func starts() -> Array[Vector3]:
	return [at(Vector2(-140, 78)), at(Vector2(-120, -37)), at(Vector2(-80, -99)), at(Vector2(4, -140)),
		at(Vector2(133, -50)), at(Vector2(141, 24)), at(Vector2(65, 126)), at(Vector2(-62, 127))]


static func shard_spots() -> Array[Vector3]:
	return [at(Vector2(-114, 82)), at(Vector2(-125, 59)), at(Vector2(-99, 70)), at(Vector2(-78, -50)),
		at(Vector2(0, 40)), at(Vector2(45, -66)), at(Vector2(66, -91)), at(Vector2(-3, -99)),
		at(Vector2(-15, 88)), at(Vector2(95, 28)), at(Vector2(62, 87)), at(Vector2(-36, -88))]


static func _shape(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var r := p.length()
	var h := 1.8 + 0.45 * sin(x * .11) * sin(z * .14)
	# Two exposed ridgelines, three switchback trenches with walkable banks.
	for peak: Vector2 in [Vector2(-15, -3), Vector2(70, -64), Vector2(-37, 98)]:
		h += 12.0 * (1.0 - smoothstep(6, 42, p.distance_to(peak)))
	var trench := absf(absf(x + 6.0 * sin(z * .085)) - 48.0)
	trench = minf(trench, absf(z + 60 - 5 * sin(x * .09)))
	h -= 2.35 * (1.0 - smoothstep(2, 6.5, trench)) * (1.0 - smoothstep(125, 150, r))
	for pit: Vector2 in PITS:
		var d := p.distance_to(pit)
		if d < 16:
			h = lerpf(h, -.62, 1.0 - smoothstep(3, 11, d)) + 1.65 * (1.0 - smoothstep(0, 4, absf(d - 11)))
	if x < -95:
		var off := maxf(absf(x - PAD.x) - 14, absf(z - PAD.y) - 24)
		h = lerpf(1.8, h, smoothstep(0, 9, off))
		if x < -110:
			h = lerpf(1.8, h, smoothstep(10, 18, absf(z - 80)))
	var coast := 178.0 + 3.0 * sin(x * .15 + z * .18) + 2 * cos(x * .24 - z * .14)
	if x < -110 and absf(z - 80) < 13: coast = 178
	return lerpf(h, -7.0, smoothstep(coast, coast + 7, r))


static func _bake() -> void:
	if not heights.is_empty(): return
	for j in N + 1:
		for i in N + 1:
			heights.append(_shape(i * STEP - 186, j * STEP - 186))

# Interpolate on the actual triangles, including the trench lips.
static func ground(x: float, z: float) -> float:
	if x >= 450 and x <= 762 and absf(z - 80) <= 7:
		return lerpf(.1, 1.8, (x - 450) / 312)
	if absf(x - 900) >= 186 or absf(z) >= 186: return -8
	_bake()
	var a := (x - 714) / STEP
	var b := (z + 186) / STEP
	var k := floori(b) * (N + 1) + floori(a)
	a -= floorf(a)
	b -= floorf(b)
	if a + b <= 1:
		return heights[k] * (1 - a - b) + heights[k + 1] * a + heights[k + N + 1] * b
	return heights[k + N + 2] * (a + b - 1) + heights[k + 1] * (1 - b) + heights[k + N + 1] * (1 - a)


func _put(key: String, p: Vector3, angle := 0.0, size := Vector3.ONE) -> void:
	var square := Vector2i(floori((p.x - 714) / CELL), floori((p.z + 186) / CELL))
	if not _pieces.has(square): _pieces[square] = []
	_pieces[square].append([key, Transform3D(Basis(Vector3.UP, angle).scaled_local(size), p)])


func _block(map: WorldMap, p: Vector3, s: Vector3) -> void:
	var box := AABB(p - Vector3(s.x * .5, 2, s.z * .5), s + Vector3.UP * 2)
	map._solid(box)
	cover.append(box)


func setup(map: WorldMap, lighting: Look) -> void:
	look = lighting
	_bake()
	city_sky = look.env.sky
	city_fog = look.env.fog_light_color
	var scene: Node = (load("res://assets/battle/ruins.glb") as PackedScene).instantiate()
	for m: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		_source[String(m.name)] = m.mesh
	scene.free()
	_materials()
	var spans: Array[Transform3D] = []
	for i in 24:
		var x := 456.5 + 13 * i
		var p := Vector3(x, ground(x, 80), 80)
		var place := Transform3D(Basis.IDENTITY, p)
		place.basis.x.y = 1.7 / 312.0
		spans.append(place)
		for s in [-1, 1]:
			map._solid(AABB(p + Vector3(-6.5, -1, 6.8 * s - .21), Vector3(13, 2, .42)))
	_many("Span", spans, 530.0)
	var arrows: Array[Transform3D] = []
	for j in range(-18, 21, 6):
		arrows.append(Transform3D(Basis(Vector3.UP, PI / 2).scaled_local(Vector3(1, 1, 1.7)), at(PAD + Vector2(0, j))))
	for j in 5:
		arrows.append(Transform3D(Basis.IDENTITY, Vector3(395 + j * 11, .065, 80)))
	_many("Chevron", arrows, 440.0)
	_sign("THE BREAKFIELD    >>>", Vector3(445, 4, 72), -PI / 2)
	_sign("CITY    >>>", Vector3(752, 5, 89), PI / 2)
	_sign("GLIDER    /    01", at(PAD + Vector2(0, -24)) + Vector3.UP * 2, 0)
	var reserved := starts() + shard_spots()
	for point: Vector2 in STORES: reserved.append(at(point))
	for i in STACKS.size():
		var p := at(STACKS[i])
		var h := .73 + .15 * (i % 4)
		_big("Tower", Transform3D(Basis(Vector3.UP, PI / 2 * i).scaled_local(Vector3(1, h, 1)), p))
		_block(map, p, Vector3(10.8, 30 * h, 10.8))
	for i in TITANS.size():
		var p := at(TITANS[i])
		var turn := -PI / 2 if i != 2 else PI / 2
		_big("Hall", Transform3D(Basis(Vector3.UP, 0.0 if turn > 0 else PI), p + Vector3(signf(turn), 0, 0)))
		_block(map, p + Vector3(signf(turn), 0, 0), Vector3(15.7, 13.6, 16.8))
		for s in [-1, 1]:
			_block(map, p + Vector3(1, 0, s * 9.7), Vector3(10, 7, 3.8))
		var stack := at(TITANS[i] + Vector2(-16, 15))
		_big("Boxes", Transform3D(Basis(Vector3.UP, PI / 2), stack + Vector3.LEFT))
		_block(map, stack + Vector3.LEFT, Vector3(12, 5.5, 8))
	_rows(map, reserved)
	# Flank the bridge mouth and leave a full 20 m clear down the landing pad.
	for spot: Vector2 in [Vector2(-150, 88), Vector2(-129, 17), Vector2(-107, 36),
			Vector2(-100, -141), Vector2(-37, 168), Vector2(44, 167), Vector2(80, 152), Vector2(149, 86), Vector2(160, 65)]:
		var flank := at(spot)
		_put("RubbleA", flank)
		_block(map, flank, Vector3(5, 1.72, 2.3))
	_dress(map, reserved)
	_land()
	_squares(true)
	_burn()
	look.quality_changed.connect(_quality) # game.gd sets the level right after this
	visible = false


func _materials() -> void:
	var photos: TextureLayered = load("res://assets/real/surfaces.webp")
	var relief: TextureLayered = load("res://assets/real/relief.webp")
	for shader: Shader in [preload("ruin_lite.gdshader"), preload("ruin.gdshader"), preload("land_lite.gdshader"), preload("land.gdshader")]:
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("surfaces", photos)
		m.set_shader_parameter("relief", relief)
		m.set_shader_parameter("noise", look._fine)
		(_ruin if _ruin.size() < 2 else _land_look).append(m)
	var air := ShaderMaterial.new()
	air.shader = preload("sunset.gdshader")
	air.set_shader_parameter("picture", load("res://assets/real/sky.webp"))
	var to_sun := look.sun.basis.z
	air.set_shader_parameter("turn", atan2(to_sun.x, to_sun.z))
	sky.sky_material = air
	sky.radiance_size = Sky.RADIANCE_SIZE_64


func _quality(level: int) -> void:
	if level > 0 and not _pieces.is_empty():
		_squares(false)
		_pieces.clear()
	for node in _near:
		var reach: float = (SEEN_BIG if node.has_meta("big") else SEEN)[level]
		node.visible = reach > 0.0
		node.visibility_range_end = reach
	for node in _far:
		node.visibility_range_begin = (SEEN_BIG if node.has_meta("big") else SEEN)[level]
	for node in _solid:
		node.material_override = _ruin[mini(level, 1)]
	_ground.material_override = _land_look[mini(level, 1)]
	city = {}
	if burning: _shine()


## Rows of cover. The boxes that stop players and shots are what matters here; what fills them is chosen by size.
func _rows(map: WorldMap, reserved: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 483
	for i in range(-13, 14):
		for j in range(-13, 14):
			var v := Vector2(i * 13 + 6 * (j&1), j * 13) + Vector2(rng.randf_range(-2.8, 2.8), rng.randf_range(-2.8, 2.8))
			if v.length() > 173 or (absf(v.x - PAD.x) < 10 and absf(v.y - PAD.y) < 25): continue
			if v.x< -100 and absf(v.y - 80) < 6: v.y = 72 if v.y < 80 else 88
			var p := at(v)
			var skip := false
			for slot: Vector3 in reserved:
				if slot.distance_to(p) < 4.5: skip = true
			for box in map.walls_near(p):
				if box.grow(3.1).has_point(p): skip = true
			if skip: continue
			var side := rng.randi() % 2 == 0
			var h := rng.randf_range(.74, 1.68)
			var w := rng.randf_range(.66, 1.4)
			var rubble := rng.randf() < .56 and v.x> -105
			var pick := absi(i * 7 + j * 13) % 10
			var kind := "RubbleA" if pick < 5 else "RubbleB"
			var tall := h
			if not rubble:
				if h > 1.18:
					kind = "House"
					tall = h * 1.74 / 2.5
				elif h < 1.0 and w > .82 and pick < 5: kind = "Car"
				else: kind = "Bags" if pick % 2 == 0 else "Blocks"
			var flip := PI if pick % 3 == 0 else 0.0
			_put(kind, p, (PI / 2 if side else 0.0) + flip, Vector3(w, tall, 1))
			_block(map, p, Vector3(2.3 if side else 5 * w, 1.74 * h, 5 * w if side else 2.3))


## Stones, burnt trees and power poles.
func _dress(map: WorldMap, reserved: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var thin := 0
	while thin < 34:
		var v := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 168
		var p := at(v)
		var free := p.y > .9 and not (v.x < -98 and absf(v.y - 80) < 13) and (absf(v.x - PAD.x) > 17 or absf(v.y - PAD.y) > 30)
		for slot: Vector3 in reserved:
			if slot.distance_to(p) < 5.0: free = false
		for box in map.walls_near(p):
			if box.grow(1.6).has_point(p): free = false
		thin += 1
		if not free: continue
		var size := rng.randf_range(.75, 1.25)
		_put("Pole" if thin % 3 == 0 else "Tree", p, rng.randf() * TAU, Vector3.ONE * size)
		map._solid(AABB(p - Vector3(.22, 1, .22), Vector3(.44, 6, .44)))
	for i in 1500:
		var v := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 176
		if absf(v.x - PAD.x) < 12 and absf(v.y - PAD.y) < 24: continue
		var p := at(v)
		var size := .09 + .42 * pow(rng.randf(), 4.0)
		var name_: String = ["StoneA", "StoneB", "StoneC"][rng.randi() % 3]
		_put(name_, p + Vector3.UP * size * .12, rng.randf() * TAU, Vector3(size, size * rng.randf_range(.7, 1.2), size))


func _land() -> void:
	var feet: Array[Rect2] = []
	for box in cover:
		if box.size.x > 5 and box.size.z > 5:
			feet.append(Rect2(box.position.x - 900, box.position.z, box.size.x, box.size.z))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in N + 1:
		for i in N + 1:
			var k := j * (N + 1) + i
			var p := Vector3(714 + i * STEP, heights[k], j * STEP - 186)
			# lower than what is around it: less sky, darker
			var around := 0.0
			for o: Vector2i in [Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(0, -3), Vector2i(2, 2), Vector2i(-2, 2), Vector2i(2, -2), Vector2i(-2, -2)]:
				around += heights[clampi(j + o.y, 0, N) * (N + 1) + clampi(i + o.x, 0, N)] / 8.0
			var open := clampf(1.0 - maxf(around - p.y, 0.0) * .34, .45, 1.0)
			var burnt := 0.0
			var here := Vector2(p.x - 900, p.z)
			for pit: Vector2 in PITS: burnt = maxf(burnt, 1.0 - smoothstep(3, 13, here.distance_to(pit)))
			for foot in feet: # and dust and shade at the foot of the big ruins
				if foot.grow(6).has_point(here):
					var gap := ((here - foot.get_center()).abs() - foot.size * .5).max(Vector2.ZERO).length()
					open = minf(open, lerpf(.55, 1.0, smoothstep(0, 6, gap)))
			st.set_color(Color(open, burnt, 0))
			st.add_vertex(p)
			if i < N and j < N and p.distance_squared_to(CENTER) < 190 * 190:
				for n: int in [k, k + 1, k + N + 1, k + 1, k + N + 2, k + N + 1]: st.add_index(n)
	st.generate_normals()
	_ground = MeshInstance3D.new()
	_ground.mesh = st.commit()
	_ground.visibility_range_end = 505
	_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ground)


## One mesh for each square: a cheap one for far away and Low, and a detailed one that is
## only made once somebody chooses Medium or High.
func _squares(far: bool) -> void:
	for square: Vector2i in _pieces:
		var tool := SurfaceTool.new()
		var used := false
		for piece: Array in _pieces[square]:
			var mesh: Mesh = _source.get(piece[0] + "_far") if far else _source[piece[0]]
			if mesh == null: # stones are not worth it, and a pole is thin already
				if piece[0] != "Pole": continue
				mesh = _source[piece[0]]
			tool.append_from(mesh, 0, piece[1])
			used = true
		if used: _show_mesh(tool.commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES), far)


func _show_mesh(mesh: Mesh, far: bool, place := Transform3D.IDENTITY, big := false) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = place
	if big: node.set_meta("big", true)
	if far:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 470
	(_far if far else _near).append(node)
	_solid.append(node)
	add_child(node)


func _big(key: String, place: Transform3D) -> void:
	_show_mesh(_source[key], false, place, true)
	_show_mesh(_source[key + "_far"], true, place, true)


func _many(key: String, places: Array[Transform3D], reach: float) -> void:
	var node := _batch(_source[key], places)
	node.visibility_range_end = reach
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_solid.append(node)


func _batch(mesh: Mesh, spots: Array, mat: Material = null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size(): mm.set_instance_transform(i, spots[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	add_child(node)
	return node


## Smoke over the craters and the towers, and flames at the foot of it.
func _burn() -> void:
	var cloud := QuadMesh.new()
	cloud.size = Vector2(38, 62)
	var flame := QuadMesh.new()
	flame.size = Vector2(1, 1.25)
	flame.center_offset = Vector3(0, .5, 0)
	var plumes := []
	var fires := []
	for p: Vector2 in PITS + STACKS:
		var pit := p in PITS
		if not pit and STACKS.find(p) % 2 == 1: continue
		var foot := at(p) + (Vector3.ZERO if pit else Vector3(4.5, 0, 6.2))
		_hearths.append(foot)
		plumes.append(Transform3D(Basis.IDENTITY, foot + Vector3(7.4, 29.5, 0)))
		for k in 4:
			var o := Vector2.from_angle(k * 1.9 + p.x) * (1.7 if pit else .9)
			var size := 2.6 - k * .45
			fires.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), Vector3(foot.x + o.x, ground(foot.x + o.x, foot.z + o.y) - .1, foot.z + o.y)))
	for set_: Array in [[cloud, plumes, preload("smoke.gdshader"), 95.0], [flame, fires, preload("fire.gdshader"), 10.0]]:
		var m := ShaderMaterial.new()
		m.shader = set_[2]
		m.set_shader_parameter("noise", look._fine)
		var node := _batch(set_[0], set_[1], m)
		node.visibility_range_end = 440
		node.custom_aabb = AABB(Vector3(700, -8, -200), Vector3(410, set_[3], 410))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _sign(words: String, p: Vector3, angle: float) -> void:
	var l := Label3D.new()
	l.text = words
	l.font = Hud.FONT
	l.font_size = 64
	l.pixel_size = .031
	l.modulate = Color("ffe686")
	l.outline_size = 12
	l.position = p
	l.rotation.y = angle
	l.visibility_range_end = 115
	add_child(l)


func light(on: bool) -> void:
	if on == burning: return
	burning = on
	if on:
		_shine()
		return
	look.env.sky = city_sky
	look.env.fog_density = city.fog
	look.env.fog_light_color = city_fog
	look.env.fog_aerial_perspective = city.aerial
	look.env.ambient_light_color = city.ambient
	look.env.adjustment_saturation = city.saturation
	look.sun.light_color = city.sun
	look.sun.light_energy = city.energy
	_tell_lite()
	city = {}


## A low sun through smoke: warm light, cool shade, brown haze.
func _shine() -> void:
	var e := look.env
	if city.is_empty():
		city = {"fog": e.fog_density, "aerial": e.fog_aerial_perspective,
			"ambient": Color(0.46, 0.45, 0.64), "saturation": 1.06, "sun": Color(1.0, 0.70, 0.56), "energy": 1.35}
	e.sky = sky
	e.fog_density = .0046
	e.fog_light_color = Color(.50, .405, .33)
	e.fog_aerial_perspective = 0.0
	e.ambient_light_color = Color(.58, .60, .65)
	e.adjustment_saturation = .94
	look.sun.light_color = Color(1.0, .82, .64)
	look.sun.light_energy = 1.95
	_tell_lite()


func _tell_lite() -> void:
	RenderingServer.global_shader_parameter_set("rl_lite_sun_col", look.sun.light_color * look.sun.light_energy)
	RenderingServer.global_shader_parameter_set("rl_lite_amb", look.env.ambient_light_color * look.env.ambient_light_energy)


## Metres to the nearest fire.
func fire_near(p: Vector3) -> float:
	var best := 999.0
	for at_ in _hearths: best = minf(best, at_.distance_to(p))
	return best
