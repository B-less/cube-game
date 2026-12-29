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
var cover: Array[AABB] = []
var batches := {}
var meshes := {}
var smoke: MultiMeshInstance3D
var sky := Sky.new()
var city_sky: Sky
var city_fog: Color
var city_density := 0.0
var burning := false
var look: Look
var full_cost := 0
var triangles := 0
var calls := 0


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
	if not batches.has(key): batches[key] = []
	batches[key].append(Transform3D(Basis(Vector3.UP, angle).scaled_local(size), p))


func _block(map: WorldMap, p: Vector3, s: Vector3) -> void:
	var box := AABB(p - Vector3(s.x * .5, 2, s.z * .5), s + Vector3.UP * 2)
	map._solid(box)
	cover.append(box)


func setup(map: WorldMap, lighting: Look) -> void:
	look = lighting
	_bake()
	city_sky = look.env.sky
	city_fog = look.env.fog_light_color
	var burn := ShaderMaterial.new()
	burn.shader = preload("sunset.gdshader")
	sky.sky_material = burn
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var source: Node = load("res://assets/battle/ruins.glb").instantiate()
	for m: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		meshes[m.name] = m.mesh
	source.free()
	for i in 24:
		var x := 456.5 + 13 * i
		var p := Vector3(x, ground(x, 80), 80)
		_put("Span", p)
		batches.Span.back().basis.x.y = 1.7 / 312.0
		for s in [-1, 1]:
			map._solid(AABB(p + Vector3(-6.5, -1, 6.8 * s - .21), Vector3(13, 2, .42)))
	for j in range(-18, 21, 6):
		_put("Chevron", at(PAD + Vector2(0, j)), PI / 2, Vector3(1, 1, 1.7))
	for j in 5:
		_put("Chevron", Vector3(395 + j * 11, .065, 80))
	_sign("THE BREAKFIELD    >>>", Vector3(445, 4, 72), -PI / 2)
	_sign("CITY    >>>", Vector3(752, 5, 89), PI / 2)
	_sign("GLIDER    /    01", at(PAD + Vector2(0, -24)) + Vector3.UP * 2, 0)
	var reserved := starts() + shard_spots()
	for point: Vector2 in STORES: reserved.append(at(point))
	for i in STACKS.size():
		var p := at(STACKS[i])
		var h := .73 + .15 * (i % 4)
		_put("Spire", p, PI / 2 * i, Vector3(1, h, 1))
		_block(map, p, Vector3(10.8, 30 * h, 10.8))
	for i in TITANS.size():
		var p := at(TITANS[i])
		var turn := -PI / 2 if i != 2 else PI / 2
		_put("Titan", p, turn)
		_block(map, p + Vector3(signf(turn), 0, 0), Vector3(15.7, 13.6, 16.8))
		for s in [-1, 1]:
			_block(map, p + Vector3(1, 0, s * 9.7), Vector3(10, 7, 3.8))
		var fist := at(TITANS[i] + Vector2(-16, 15))
		_put("Fist", fist, -PI / 2)
		_block(map, fist + Vector3.LEFT, Vector3(12, 5.5, 8))
	_rows(map, reserved)
	# Flank the bridge mouth and leave a full 20 m clear down the landing pad.
	for spot: Vector2 in [Vector2(-150, 88), Vector2(-129, 17), Vector2(-107, 36),
			Vector2(-100, -141), Vector2(-37, 168), Vector2(44, 167), Vector2(80, 152), Vector2(149, 86), Vector2(160, 65)]:
		var flank := at(spot)
		_put("Rubble", flank)
		_block(map, flank, Vector3(5, 1.72, 2.3))
	_land()
	var paint := ShaderMaterial.new()
	paint.shader = preload("paint.gdshader")
	for key: String in batches:
		var mesh: Mesh = meshes[key]
		var mi := _batch(mesh, batches[key], paint)
		mi.name = key
		mi.visibility_range_end = 440 if key != "Span" else 530
		if key == "Baffle" or key == "Rubble" or key == "Chevron": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cloud := QuadMesh.new()
	cloud.size = Vector2(29, 53)
	var sm := ShaderMaterial.new()
	sm.shader = preload("smoke.gdshader")
	var plumes := []
	for p: Vector2 in STACKS + PITS:
		plumes.append(Transform3D(Basis.IDENTITY, at(p + Vector2(-6, 0)) + Vector3.UP * 25))
	smoke = _batch(cloud, plumes, sm)
	smoke.visibility_range_end = 440
	smoke.custom_aabb = AABB(Vector3(700, -8, -200), Vector3(410, 95, 410))
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	full_cost = triangles
	look.quality_changed.connect(_quality)
	_quality(look.quality)
	visible = false


func _quality(level: int) -> void:
	city_density = look.env.fog_density
	if burning: look.env.fog_density = minf(city_density, .0023)
	var b: MultiMesh = get_node("Baffle").multimesh
	b.mesh = meshes.Lite if level == 0 else meshes.Baffle
	triangles = full_cost - (meshes.Baffle.get_faces().size() - b.mesh.get_faces().size()) / 3 * b.instance_count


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
			_put("Rubble" if rubble else "Baffle", p, PI / 2 if side else 0.0, Vector3(w, h, 1))
			_block(map, p, Vector3(2.3 if side else 5 * w, 1.74 * h, 5 * w if side else 2.3))


func _land() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in N + 1:
		for i in N + 1:
			var k := j * (N + 1) + i
			var p := Vector3(714 + i * STEP, heights[k], j * STEP - 186)
			var c := Color("796050").lerp(Color("34303a"), .48 + .28 * sin(p.x * .16) * sin(p.z * .24))
			if p.y > 4: c = c.lerp(Color("af7453"), .32)
			if p.y < 1: c = c.darkened(.32)
			if absf(p.x - 900 - PAD.x) < 12 and absf(p.z - PAD.y) < 24: c = Color("31404a")
			st.set_color(c)
			st.add_vertex(p)
			if i < N and j < N and p.distance_squared_to(CENTER) < 190 * 190:
				for n: int in [k, k + 1, k + N + 1, k + 1, k + N + 2, k + N + 1]: st.add_index(n)
	st.generate_normals()
	var land := MeshInstance3D.new()
	land.mesh = st.commit()
	land.visibility_range_end = 505
	land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var grit := ShaderMaterial.new()
	grit.shader = preload("paint.gdshader")
	grit.set_shader_parameter("ground", true)
	land.material_override = grit
	add_child(land)
	triangles += land.mesh.surface_get_array_index_len(0) / 3
	calls += 1


func _batch(mesh: Mesh, spots: Array, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size(): mm.set_instance_transform(i, spots[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	add_child(node)
	triangles += mesh.get_faces().size() / 3 * spots.size()
	calls += mesh.get_surface_count()
	return node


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
	burning = on
	look.env.fog_density = minf(city_density, .0023) if on else city_density
	look.env.sky = sky if on else city_sky
	look.env.fog_light_color = Color("a45741") if on else city_fog
