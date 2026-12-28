class_name World
extends Node3D
## Shows the part of the open world around the player. Chunk meshes are worked out
## on background threads and added one per frame, so driving never stops to load.

const CHUNK := WorldMap.CHUNK

var map := WorldMap.new()
var look: Look
var focus := Vector3.ZERO

var _live := {} # Vector2i -> Node3D
var _busy := {} # Vector2i -> true
var _done: Array = []
var _lock := Mutex.new()
var _plants := {}
var _parked: Mesh
var _sea: MeshInstance3D
var _sun_dir := Vector3.DOWN


func setup(p_look: Look, seed_value: int) -> void:
	look = p_look
	map.build(seed_value)
	_sun_dir = -look.sun.global_basis.z
	_make_plants()
	var car: Node = load("res://assets/car/parked.glb").instantiate()
	_parked = (car.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	car.free()
	_far_view()
	look.quality_changed.connect(func(_q: int) -> void: refresh())


## Forget every chunk and load again (after a change of graphics level).
func refresh() -> void:
	for key: Vector2i in _live:
		_live[key].queue_free()
	_live.clear()


func loading() -> bool:
	return _live.size() < 9 or not _busy.is_empty()


func _process(_dt: float) -> void:
	if look == null:
		return
	_sea.position = Vector3(snappedf(focus.x, 32.0), WorldMap.SEA, snappedf(focus.z, 32.0))
	var here := map.chunk_at(focus.x, focus.z)
	var reach := ceili(look.view_distance / CHUNK)
	var want: Array[Vector2i] = []
	for x in range(-reach, reach + 1):
		for z in range(-reach, reach + 1):
			var key := here + Vector2i(x, z)
			if absi(key.x) <= 10 and absi(key.y) <= 10 and Vector2(x, z).length() <= reach + 0.3 and not _live.has(key) and not _busy.has(key):
				want.append(key)
	want.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - here).length_squared() < (b - here).length_squared())
	for key in want:
		if _busy.size() >= 3:
			break
		_busy[key] = true
		WorkerThreadPool.add_task(_prepare.bind(key, look.quality))
	_lock.lock()
	var ready: Array = [] if _done.is_empty() else [_done.pop_front()]
	_lock.unlock()
	for item: Array in ready:
		_busy.erase(item[0])
		if item[1] == look.quality and not _live.has(item[0]):
			_live[item[0]] = _show(item[0], item[2], item[3])
	for key: Vector2i in _live.keys():
		if (key - here).length() > reach + 1.6:
			_live[key].queue_free()
			_live.erase(key)


# ================================================================ on background threads
func _prepare(key: Vector2i, quality: int) -> void:
	var c: Dictionary = map.chunks.get(key, {"boxes": {}, "flats": {}, "plants": {}, "foot": []})
	var surfaces := {}
	for mat: String in c.boxes:
		surfaces[mat] = _boxes(c.boxes[mat])
	for mat: String in c.flats:
		_flats(surfaces, mat, c.flats[mat])
	surfaces["grass"] = _terrain(key, 4.0 if quality > 0 else 8.0, 0.0)
	var shade: Image = null
	if not c.foot.is_empty():
		shade = _shade(key, c.foot, quality == 0)
	_lock.lock()
	_done.append([key, quality, surfaces, shade])
	_lock.unlock()


const FACES := [
	[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
	[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)], [Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)],
	[Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)], [Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)]]


## Many boxes become one mesh. Each corner also carries the size of its box and where
## it sits inside it, which is how the surface shader fits windows and worn edges.
static func _boxes(list: Array) -> Dictionary:
	var n := list.size() * 24
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var ix := PackedInt32Array()
	v.resize(n)
	nn.resize(n)
	c0.resize(n * 3)
	c1.resize(n * 3)
	ix.resize(list.size() * 36)
	var i := 0
	var k := 0
	for item: Array in list:
		var t: Transform3D = item[0]
		var s: Vector3 = item[1]
		for f: Array in FACES:
			var normal: Vector3 = t.basis * f[0]
			var a: Vector3 = f[0] * 0.5
			var u: Vector3 = f[1] * 0.5
			var w: Vector3 = f[2] * 0.5
			for corner: Vector3 in [a - u - w, a + u - w, a + u + w, a - u + w]:
				var p := corner * s
				v[i] = t * p
				nn[i] = normal
				c0[i * 3] = s.x
				c0[i * 3 + 1] = s.y
				c0[i * 3 + 2] = s.z
				c1[i * 3] = p.x
				c1[i * 3 + 1] = p.y
				c1[i * 3 + 2] = p.z
				i += 1
			for o: int in [-4, -2, -3, -4, -1, -2]:
				ix[k] = i + o
				k += 1
	return {"v": v, "n": nn, "c0": c0, "c1": c1, "i": ix}


static func _flats(surfaces: Dictionary, mat: String, points: PackedVector3Array) -> void:
	if not surfaces.has(mat):
		surfaces[mat] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c0": PackedFloat32Array(), "c1": PackedFloat32Array(), "i": PackedInt32Array()}
	var s: Dictionary = surfaces[mat]
	var base: int = s.v.size()
	var n := points.size()
	var normals := PackedVector3Array()
	normals.resize(n)
	var ix := PackedInt32Array()
	ix.resize(n)
	for i in range(0, n, 3):
		var up := (points[i + 2] - points[i]).cross(points[i + 1] - points[i])
		var flip := up.y < -0.001
		up = up.normalized() * (-1.0 if flip else 1.0)
		for k in 3:
			normals[i + k] = up
			ix[i + k] = base + i + ([0, 2, 1][k] if flip else k)
	var zero := PackedFloat32Array()
	zero.resize(n * 3)
	s.v.append_array(points)
	s.n.append_array(normals)
	s.i.append_array(ix)
	s.c0.append_array(zero)
	s.c1.append_array(zero)


func _terrain(key: Vector2i, step: float, drop: float) -> Dictionary:
	var n := int(CHUNK / step)
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var ix := PackedInt32Array()
	for z in n + 1:
		for x in n + 1:
			var px := key.x * CHUNK + x * step
			var pz := key.y * CHUNK + z * step
			var y := map.terrain(px, pz)
			v.append(Vector3(px, y - drop, pz))
			nn.append(Vector3(y - map.terrain(px + 1.0, pz), 1.0, y - map.terrain(px, pz + 1.0)).normalized())
			if x < n and z < n:
				var i := z * (n + 1) + x
				ix.append_array(PackedInt32Array([i, i + 1, i + n + 2, i, i + n + 2, i + n + 1]))
	return {"v": v, "n": nn, "i": ix}


## Soft darkness on the ground: next to walls always, and full sun shadows on Low,
## where the real-time ones are switched off.
func _shade(key: Vector2i, foot: Array, sun: bool) -> Image:
	const N := 64
	var img := Image.create(N, N, false, Image.FORMAT_LA8)
	img.fill(Color(0, 0, 0, 0))
	var data := PackedByteArray()
	data.resize(N * N)
	var origin := Vector2(key.x, key.y) * CHUNK
	var slide := Vector2(_sun_dir.x, _sun_dir.z) / maxf(-_sun_dir.y, 0.1)
	for b: AABB in foot:
		var r := Rect2(b.position.x, b.position.z, b.size.x, b.size.z)
		var far := slide * minf(b.end.y, 22.0) if sun else Vector2.ZERO
		var area := r.merge(Rect2(r.position + far, r.size)).grow(2.5).intersection(Rect2(origin, Vector2(CHUNK, CHUNK)))
		if not area.has_area():
			continue
		for z in range(int(area.position.y - origin.y), mini(N, ceili(area.end.y - origin.y))):
			for x in range(int(area.position.x - origin.x), mini(N, ceili(area.end.x - origin.x))):
				var p := origin + Vector2(x + 0.5, z + 0.5)
				var dark := 0.0
				var dx := maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0)
				var dz := maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)
				dark = 0.75 * clampf(1.0 - sqrt(dx * dx + dz * dz) / 2.4, 0.0, 1.0)
				if sun and dark < 0.9:
					# is there a point of the footprint that slides over p?
					var lo := 0.0
					var hi := 1.0
					for axis in 2:
						var d := far[axis]
						var a := p[axis] - r.end[axis]
						var e := p[axis] - r.position[axis]
						if absf(d) < 0.01:
							if a > 0.0 or e < 0.0:
								hi = -1.0
						else:
							lo = maxf(lo, minf(a / d, e / d))
							hi = minf(hi, maxf(a / d, e / d))
					if lo <= hi:
						dark = 1.0
				var i := z * N + x
				data[i] = maxi(data[i], int(dark * 255.0))
	var out := PackedByteArray()
	out.resize(N * N * 2)
	for i in N * N:
		out[i * 2] = 255
		out[i * 2 + 1] = data[i]
	return Image.create_from_data(N, N, false, Image.FORMAT_LA8, out)


# ================================================================ on the main thread
static func _surface(mesh: ArrayMesh, s: Dictionary) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = s.v
	a[Mesh.ARRAY_NORMAL] = s.n
	a[Mesh.ARRAY_INDEX] = s.i
	var flags := 0
	if s.has("c0"):
		a[Mesh.ARRAY_CUSTOM0] = s.c0
		a[Mesh.ARRAY_CUSTOM1] = s.c1
		flags = (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, flags)


func _show(key: Vector2i, surfaces: Dictionary, shade: Image) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var solid := ArrayMesh.new()
	var ground := ArrayMesh.new()
	for mat: String in surfaces:
		if surfaces[mat].v.is_empty():
			continue
		var low: bool = mat in ["grass", "road", "asphalt", "pavement", "paint", "dirt"]
		var mesh := ground if low else solid
		_surface(mesh, surfaces[mat])
		mesh.surface_set_material(mesh.get_surface_count() - 1, look.mats[mat])
	for m: ArrayMesh in [solid, ground]:
		if m.get_surface_count() > 0:
			var mi := MeshInstance3D.new()
			mi.mesh = m
			if m == ground:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
	if shade != null:
		var plane := PlaneMesh.new()
		plane.size = Vector2(CHUNK, CHUNK)
		var mat: StandardMaterial3D = look.mats["shade"].duplicate()
		mat.albedo_texture = ImageTexture.create_from_image(shade)
		mat.albedo_color.a = 0.58 if look.quality == 0 else 0.42
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.material_override = mat
		mi.position = Vector3((key.x + 0.5) * CHUNK, 0.15, (key.y + 0.5) * CHUNK)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var c: Dictionary = map.chunks.get(key, {})
	for kind: String in c.get("plants", {}):
		if look.quality == 0 and kind == "tuft":
			continue
		for part: Array in _plants[kind]:
			root.add_child(_many(part[0], c.plants[kind], look.mats[part[1]], kind != "tuft"))
	var cars := map.parked.filter(func(t: Transform3D) -> bool: return map.chunk_at(t.origin.x, t.origin.z) == key)
	for t: Transform3D in cars:
		var mi := MeshInstance3D.new()
		mi.mesh = _parked
		mi.transform = t
		for i in _parked.get_surface_count():
			if _parked.surface_get_material(i).resource_name == "paint":
				mi.set_surface_override_material(i, look.mats["car%d" % (absi(int(t.origin.x * 7.0 + t.origin.z)) % 3)])
		root.add_child(mi)
	return root


func _many(mesh: Mesh, spots: Array, mat: Material, shadow: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Low, inset copies of the land and the tall buildings, so the horizon is never empty.
func _far_view() -> void:
	var mesh := ArrayMesh.new()
	var boxes := []
	for b in map.big:
		var s := b.size - Vector3(1.2, 0.8, 1.2)
		boxes.append([Transform3D(Basis.IDENTITY, b.get_center() - Vector3.UP * 0.4), s])
	_surface(mesh, _boxes(boxes))
	mesh.surface_set_material(0, look.mats["tower_w"])
	var land := {"v": PackedVector3Array(), "n": PackedVector3Array(), "i": PackedInt32Array()}
	for x in range(-10, 10):
		for z in range(-10, 10):
			var t := _terrain(Vector2i(x, z), 32.0, 2.2)
			var base: int = land.v.size()
			land.v.append_array(t.v)
			land.n.append_array(t.n)
			for i: int in t.i:
				land.i.append(base + i)
	_surface(mesh, land)
	mesh.surface_set_material(1, look.mats["grass"])
	var far := MeshInstance3D.new()
	far.mesh = mesh
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far)
	_sea = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2400, 2400)
	plane.subdivide_width = 60
	plane.subdivide_depth = 60
	_sea.mesh = plane
	_sea.material_override = look.mats["sea"]
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sea)


# ================================================================ plants
func _make_plants() -> void:
	var trunk := _tube(0.20, 0.12, 4.2)
	_plants["leaf"] = [[trunk, "bark"], [_blobs([[Vector3(0, 5.0, 0), 1.9], [Vector3(1.1, 4.5, 0.5), 1.4], [Vector3(-0.9, 4.4, 0.7), 1.45], [Vector3(-0.2, 4.3, -1.1), 1.4], [Vector3(0.2, 6.2, 0.1), 1.35]]), "leaf"]]
	_plants["pine"] = [[_tube(0.20, 0.06, 6.4), "bark"], [_cones(), "pine"]]
	_plants["bush"] = [[_blobs([[Vector3(0, 0.45, 0), 0.75], [Vector3(0.55, 0.35, 0.2), 0.55], [Vector3(-0.45, 0.35, -0.25), 0.6]]), "leaf"]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 7:
		var a := k * TAU / 7.0
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * 0.045
		st.set_normal(Vector3.UP)
		st.add_vertex(out * 0.05 - side)
		st.set_normal(Vector3.UP)
		st.add_vertex(out * 0.05 + side)
		st.set_normal(Vector3.UP)
		st.add_vertex(out * 0.24 + Vector3.UP * (0.34 + 0.14 * (k % 3)))
	_plants["tuft"] = [[st.commit(), "tuft"]]


func _tube(low: float, high: float, tall: float) -> Mesh:
	var m := CylinderMesh.new()
	m.bottom_radius = low
	m.top_radius = high
	m.height = tall
	m.radial_segments = 6
	m.rings = 1
	var st := SurfaceTool.new()
	st.append_from(m, 0, Transform3D(Basis.IDENTITY, Vector3(0, tall / 2.0, 0)))
	return st.commit()


func _blobs(list: Array) -> Mesh:
	var bump := FastNoiseLite.new()
	bump.frequency = 0.55
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b: Array in list:
		var ball := SphereMesh.new()
		ball.radius = b[1]
		ball.height = b[1] * 1.7
		ball.radial_segments = 9
		ball.rings = 5
		var a := ball.get_mesh_arrays()
		for i: int in a[Mesh.ARRAY_INDEX]:
			var n: Vector3 = a[Mesh.ARRAY_NORMAL][i]
			var p: Vector3 = a[Mesh.ARRAY_VERTEX][i] + b[0]
			st.set_normal(n)
			st.add_vertex(p + n * bump.get_noise_3dv(p * 3.0) * b[1] * 0.55)
	return st.commit()


func _cones() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier in 5:
		var y := 1.4 + tier * 1.05
		var r := 1.75 - tier * 0.32
		var tip := Vector3(0, y + 1.75, 0)
		for k in 9:
			var a := (k + tier * 0.4) * TAU / 9.0
			var b := (k + 1 + tier * 0.4) * TAU / 9.0
			var pa := Vector3(cos(a) * r, y - (0.28 if k % 2 == 0 else 0.0), sin(a) * r)
			var pb := Vector3(cos(b) * r, y - (0.0 if k % 2 == 0 else 0.28), sin(b) * r)
			for p: Vector3 in [tip, pb, pa]:
				st.set_normal(Vector3(p.x, 0.9, p.z).normalized() if p != tip else Vector3.UP)
				st.add_vertex(p)
	return st.commit()
