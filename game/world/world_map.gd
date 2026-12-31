class_name WorldMap
extends RefCounted
## Decides where everything in the open world stands. No nodes are made here:
## each 64 m chunk is a list of boxes, flat pieces and plants that world.gd
## turns into meshes when the player comes near.
##
## The centre is GPT's city. Around it: a container port in the east, suburbs in
## the west, an airfield in the south, and farmland and forest hills in the north,
## joined by one loop road. Everything is an island, so the edge is the sea.

const RUN_UP := 26.0 # metres kept free of lamps and trees before every ramp
const Downtown := preload("res://game/world/downtown.gd")
const CityCore := preload("res://game/world/city_core.gd")
const CHUNK := 64.0
const CELL := 16.0
const HALF := 640.0
const CITY := 212.0
const SEA := -1.4
const FLAT: Array[Rect2] = [ # places levelled for streets and yards
	Rect2(-232, -232, 464, 464), Rect2(200, -200, 260, 400),
	Rect2(-446, -150, 260, 300), Rect2(-270, -432, 540, 150)]

var chunks := {} # Vector2i -> {boxes, flats, plants, foot}
var ramps: Array[Dictionary] = []
var gaps: Array[Dictionary] = []
var roads: Array[PackedVector2Array] = [] # centre lines, for the small map
var road_rects: Array[Rect2] = []
var landmarks: Array[Dictionary] = []
var big: Array[AABB] = [] # seen from far away
var parked: Array[Transform3D] = []
var parked_boxes: Array[AABB] = [] # the same cars, as walls
var smashed := {} # number of a parked car -> seconds since it was smashed
var signs := {} # Vector2i -> lettering in that chunk
var props := {} # Vector2i -> {"model|neon": transforms}, from assets/city/city_kit.glb
var crowns := {} # material -> bands of light on tall roofs, seen from far away
var lifts: Array[Dictionary] = [] # the moving floors of the Core
var friend_bridges: Array[Dictionary] = [] # the same for players online
var crossing_edges := {} # named spans for the optional crossings
var docks: Dictionary # start, ramp, crest, lip, land and end of the first crossing
var spawn := Vector3.ZERO
var bridge := {} # the one the player has laid: a, b, width, run, length2
var spawn_yaw := 0.0

var _solids := {}
var _ramp_cells := {}
var _hills := FastNoiseLite.new()
var _woods := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _deco := RandomNumberGenerator.new() # signs and clutter, so they never move a building


func build(seed_value: int) -> void:
	_rng.seed = seed_value
	_deco.seed = seed_value + 9
	_hills.seed = seed_value
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.frequency = 0.0042
	_hills.fractal_octaves = 2
	_woods.seed = seed_value + 5
	_woods.frequency = 0.011
	_city(CityCore.new().build(seed_value))
	_outer_roads()
	_port()
	_suburbs()
	_airfield()
	_country()
	_forest()


# ================================================================ the ground
func terrain(x: float, z: float) -> float:
	if x >= 714:
		return Breakfield.ground(x,z)
	var off := INF
	for r in FLAT:
		var dx := maxf(maxf(r.position.x - x, x - r.end.x), 0.0)
		var dz := maxf(maxf(r.position.y - z, z - r.end.y), 0.0)
		off = minf(off, sqrt(dx * dx + dz * dz))
	var h := 0.0
	if off > 4.0:
		h = smoothstep(4.0, 120.0, off) * maxf(1.0, 15.0 + 19.0 * _hills.get_noise_2d(x, z))
	# quay wall at the port, beaches everywhere else
	var beach := lerpf(5.0, 60.0, smoothstep(196.0, 262.0, absf(z)))
	var land := minf(minf((604.0 - absf(z)) / 60.0, (604.0 + x) / 60.0), (456.0 - x) / beach)
	if land < 1.0:
		h = lerpf(-8.0, h, smoothstep(0.0, 1.0, clampf(land, 0.0, 1.0)))
	return h


func height(x: float, z: float) -> float:
	if x >= 450 and x <= 762 and absf(z-80) <= 7:
		return Breakfield.ground(x,z)
	for r: Dictionary in _ramp_cells.get(_cell(x, z), []):
		var from := Vector2(x - r.a.x, z - r.a.z)
		var along: float = from.dot(r.run) / r.length2
		if along >= 0.0 and along <= 1.0 and (from - r.run * along).length() <= r.width / 2.0:
			return lerpf(r.a.y, r.b.y, along)
	return terrain(x, z)


func normal(x: float, z: float) -> Vector3:
	var dx := height(x + 0.2, z) - height(x - 0.2, z)
	var dz := height(x, z + 0.2) - height(x, z - 0.2)
	if absf(dx) > 0.6 or absf(dz) > 0.6: # the side of a ramp is a wall, not a slope
		return Vector3.UP
	return Vector3(-dx, 0.4, -dz).normalized()


func walls_near(pos: Vector3) -> Array[AABB]:
	var none: Array[AABB] = []
	return _solids.get(_cell(pos.x, pos.z), none)


## The highest thing to stand on that is not above `limit`: ground, ramp or roof.
func floor_at(x: float, z: float, limit: float) -> float:
	var y := height(x, z)
	if y > limit: # beside or under a ramp
		y = terrain(x, z)
	for b: AABB in _solids.get(_cell(x, z), []):
		if b.end.y > y and b.end.y <= limit and x >= b.position.x and x <= b.end.x and z >= b.position.z and z <= b.end.z:
			y = b.end.y
	if absf(x) < 24.0 and absf(z) < 24.0:
		for l in lifts:
			if l.y > y and l.y <= limit and absf(x - l.at.x) < 2.0 and absf(z - l.at.z) < 2.0:
				y = l.y
	if not bridge.is_empty():
		var top := bridge_top(x, z)
		if top > y and top <= limit:
			y = top
	for b in friend_bridges:
		var top := _deck_top(b, x, z)
		if top > y and top <= limit:
			y = top
	return y


## Height of the bridge at this spot, or far below everything when it is not there.
func bridge_top(x: float, z: float) -> float:
	return -INF if bridge.is_empty() else _deck_top(bridge, x, z)


func _deck_top(b: Dictionary, x: float, z: float) -> float:
	var from := Vector2(x - b.a.x, z - b.a.z)
	var along: float = from.dot(b.run) / b.length2
	if along < 0.0 or along > 1.0 or (from - b.run * along).length() > b.width / 2.0:
		return -INF
	return lerpf(b.a.y, b.b.y, along)


func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


func _over_cells(area: Rect2, edge: float, table: Dictionary, item: Variant, typed := false) -> void:
	for cx in range(floori((area.position.x - edge) / CELL), floori((area.end.x + edge) / CELL) + 1):
		for cz in range(floori((area.position.y - edge) / CELL), floori((area.end.y + edge) / CELL) + 1):
			var key := Vector2i(cx, cz)
			if not table.has(key):
				if typed:
					var list: Array[AABB] = []
					table[key] = list
				else:
					table[key] = []
			table[key].append(item)


# ================================================================ putting things down
func chunk_at(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CHUNK), floori(z / CHUNK))


func _chunk(x: float, z: float) -> Dictionary:
	var key := chunk_at(x, z)
	if not chunks.has(key):
		chunks[key] = {"boxes": {}, "flats": {}, "plants": {}, "foot": []}
	return chunks[key]


func _solid(b: AABB) -> void:
	_over_cells(Rect2(b.position.x, b.position.z, b.size.x, b.size.z), 7.0, _solids, b, true)


## Take a parked car out of the street, or put it back.
func smash(i: int, gone := true) -> void:
	if gone == smashed.has(i):
		return
	if gone:
		smashed[i] = 0.0
		for key: Vector2i in _solids:
			(_solids[key] as Array).erase(parked_boxes[i])
	else:
		smashed.erase(i)
		_solid(parked_boxes[i])


## A box standing on `base` (its lowest point), turned by `turn`.
func _box(mat: String, base: Vector3, size: Vector3, turn := Basis.IDENTITY, solid := false) -> void:
	var c := _chunk(base.x, base.z)
	if not c.boxes.has(mat):
		c.boxes[mat] = []
	c.boxes[mat].append([Transform3D(turn, base + Vector3.UP * size.y / 2.0), size])
	if solid:
		var half := (turn.x.abs() * size.x + turn.y.abs() * size.y + turn.z.abs() * size.z) / 2.0
		_solid(AABB(base + Vector3.UP * size.y / 2.0 - half, half * 2.0))


## A flat four-sided piece, corners in order, seen from above.
func _quad(mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var mid := (a + c) / 2.0
	var ch := _chunk(mid.x, mid.z)
	if not ch.flats.has(mat):
		ch.flats[mat] = PackedVector3Array()
	ch.flats[mat].append_array(PackedVector3Array([a, b, c, a, c, d]))


## A rectangle on level ground, cut along chunk edges.
func _floor(mat: String, r: Rect2, y: float) -> void:
	for cx in range(floori(r.position.x / CHUNK), ceili(r.end.x / CHUNK)):
		for cz in range(floori(r.position.y / CHUNK), ceili(r.end.y / CHUNK)):
			var p := r.intersection(Rect2(cx * CHUNK, cz * CHUNK, CHUNK, CHUNK))
			if p.has_area():
				_quad(mat, Vector3(p.position.x, y, p.position.y), Vector3(p.end.x, y, p.position.y), Vector3(p.end.x, y, p.end.y), Vector3(p.position.x, y, p.end.y))


func _plant(kind: String, x: float, z: float, size: float, solid := true) -> void:
	var y := terrain(x, z)
	var c := _chunk(x, z)
	if not c.plants.has(kind):
		c.plants[kind] = []
	c.plants[kind].append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * size), Vector3(x, y - 0.05, z)))
	if solid:
		_solid(AABB(Vector3(x - 0.3, y, z - 0.3), Vector3(0.6, 5.0 * size, 0.6)))


func _ramp(a: Vector3, b: Vector3, width: float) -> void:
	var run := Vector2(b.x - a.x, b.z - a.z)
	var r := {"a": a, "b": b, "width": width, "run": run, "length2": run.length_squared()}
	ramps.append(r)
	_over_cells(Rect2(Vector2(a.x, a.z), Vector2.ZERO).expand(Vector2(b.x, b.z)), width / 2.0, _ramp_cells, r)
	var way := b - a
	var turn := Basis.looking_at(-way.normalized())
	var mid := (a + b) / 2.0
	_box("deck", mid - turn.y * 0.3 - Vector3.UP * 0.15, Vector3(width, 0.3, way.length()), turn)
	for s: float in [-1.0, 1.0]:
		_box("hazard", mid + turn.x * s * (width / 2.0 - 0.2) - Vector3.UP * 0.1, Vector3(0.4, 0.2, way.length()), turn)
	var n := maxi(2, int(run.length() / 6.0))
	for i in range(1, n + 1):
		var p := a.lerp(b, (i - 0.15) / n)
		if p.y - a.y > 0.9:
			for s: float in [-0.42, 0.42]:
				var at := p + turn.x * width * s
				_box("steel_dark", Vector3(at.x, a.y, at.z), Vector3(0.25, p.y - a.y - 0.3, 0.25))


# ================================================================ roads
func _road(points: PackedVector2Array, width: float, line := true) -> void:
	roads.append(points)
	var path := PackedVector2Array()
	for i in points.size() - 1:
		var n := maxi(1, ceili(points[i].distance_to(points[i + 1]) / 5.0))
		for k in n:
			path.append(points[i].lerp(points[i + 1], float(k) / n))
	path.append(points[points.size() - 1])
	var side := PackedVector2Array()
	for i in path.size():
		var way := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		side.append(Vector2(-way.y, way.x))
	var at := func(i: int, off: float, lift: float) -> Vector3:
		var p := path[i] + side[i] * off
		return Vector3(p.x, terrain(p.x, p.y) + lift, p.y)
	var w := width / 2.0
	for i in path.size() - 1:
		for s: Array in [["dirt", -w - 1.4, w + 1.4, 0.05], ["road", -w, w, 0.10]]:
			_quad(s[0], at.call(i, s[1], s[3]), at.call(i, s[2], s[3]), at.call(i + 1, s[2], s[3]), at.call(i + 1, s[1], s[3]))
		if line and i % 2 == 0:
			_quad("paint", at.call(i, -0.08, 0.14), at.call(i, 0.08, 0.14), at.call(i + 1, 0.08, 0.14), at.call(i + 1, -0.08, 0.14))
		for e: float in [-1.0, 1.0]:
			var x := e * (w - 0.35)
			_quad("paint", at.call(i, x - 0.07, 0.14), at.call(i, x + 0.07, 0.14), at.call(i + 1, x + 0.07, 0.14), at.call(i + 1, x - 0.07, 0.14))
		if i % 9 == 4 and line:
			var p: Vector3 = at.call(i, w + 0.9, 0.0)
			_box("white", p, Vector3(0.12, 0.9, 0.12))


func _arc(center: Vector2, radius: float, from: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 13:
		var a := from + i / 12.0 * PI / 2.0
		out.append(center + Vector2(cos(a), sin(a)) * radius)
	return out


func _outer_roads() -> void:
	var loop := PackedVector2Array()
	loop.append_array(_arc(Vector2(240, 390), 90, 0.0))
	loop.append_array(_arc(Vector2(-400, 390), 90, PI / 2.0))
	loop.append_array(_arc(Vector2(-400, -400), 90, PI))
	loop.append_array(_arc(Vector2(240, -400), 90, PI * 1.5))
	loop.append(loop[0])
	_road(loop, 10.0)
	_road(PackedVector2Array([Vector2(0, 207), Vector2(0, 480)]), 9.0)
	_road(PackedVector2Array([Vector2(-207, 0), Vector2(-490, 0)]), 9.0)
	_road(PackedVector2Array([Vector2(207, 0), Vector2(330, 0)]), 10.0)
	_road(PackedVector2Array([Vector2(207, 100), Vector2(330, 100)]), 8.0)
	_road(PackedVector2Array([Vector2(-100, -207), Vector2(-100, -300)]), 9.0)
	# a winding road through the forest hills
	var bends := PackedVector2Array()
	for i in 49:
		var t := i / 48.0
		bends.append(Vector2(lerpf(-490, 0, t), 300.0 + sin(t * TAU * 1.5) * 62.0 * sin(t * PI)))
	_road(bends, 7.0)


# ================================================================ the city
func _city(m: Dictionary) -> void:
	spawn = m.spawn
	docks = m.docks
	crossing_edges = m.crossing_edges
	spawn_yaw = m.spawn_yaw
	for r: Dictionary in m.ramps:
		_ramp(r.a, r.b, r.width)
	for g: Dictionary in m.gaps:
		gaps.append(g)
	_floor("pavement", Rect2(-CITY, -CITY, CITY * 2, CITY * 2), 0.03)
	for r: Rect2 in m.roads:
		var road := r.intersection(Rect2(-CITY, -CITY, CITY * 2, CITY * 2))
		road_rects.append(road)
		_floor("road", road, 0.07)
		var tall := road.size.y > road.size.x
		var c := road.get_center()
		roads.append(PackedVector2Array([Vector2(c.x, road.position.y), Vector2(c.x, road.end.y)] if tall else [Vector2(road.position.x, c.y), Vector2(road.end.x, c.y)]))
		var long := maxf(road.size.x, road.size.y)
		var start := road.position.y if tall else road.position.x
		var k := 3.0
		while k < long - 3.0:
			var s := start + k
			var near := absf(fposmod(s + 50.0, 100.0) - 50.0) # distance to the next crossing
			if near > 13.0 or long < 300.0:
				_floor("paint", Rect2(c.x - 0.08, s, 0.16, 2.6) if tall else Rect2(s, c.y - 0.08, 2.6, 0.16), 0.11)
			elif near > 9.0 and near < 12.5:
				for q in 8: # zebra crossing
					var o := -6.6 + q * 1.8
					_floor("paint", Rect2(c.x + o, s, 0.8, 2.6) if tall else Rect2(s, c.y + o, 2.6, 0.8), 0.11)
			k += 6.0
	for b: Dictionary in m.buildings:
		var box: AABB = b.aabb
		if _is_deck(box, m.gaps):
			_deck(box)
		else:
			_street_block(box, b.district)
	for p: Dictionary in m.props:
		if p.kind == "lamp":
			_lamp(p.pos, 0.0)
		else:
			_box("wood", p.pos, Vector3(1.4, 1.4, 1.4), Basis(Vector3.UP, 0.3), true)
	for l: Dictionary in m.landmarks:
		landmarks.append(l)
	Downtown.new().build(self, _rng.seed)
	# lamps, trees and parked cars along the big streets
	for line in range(-200, 201, 100):
		for s in range(-188, 189, 24):
			var near := absf(fposmod(s + 50.0, 100.0) - 50.0)
			if near < 14.0:
				continue
			for side: float in [-1.0, 1.0]:
				for flip in 2:
					var p := Vector2(line + side * 9.2, s) if flip == 0 else Vector2(s, line + side * 9.2)
					if not _free(p, 0.8):
						continue
					if (s / 24) % 2 == 0:
						_lamp(Vector3(p.x, 0, p.y), (0.0 if side < 0.0 else PI) if flip == 0 else (-PI / 2.0 if side < 0.0 else PI / 2.0))
					elif _rng.randf() < 0.75:
						_plant("leaf", p.x, p.y, _rng.randf_range(0.8, 1.05))
						_box("steel_dark", Vector3(p.x, 0.0, p.y), Vector3(1.5, 0.1, 1.5))
					if _rng.randf() < 0.30:
						var q := Vector2(line + side * 6.6, s + 9) if flip == 0 else Vector2(s + 9, line + side * 6.6)
						_park(q, 0.0 if flip == 0 else PI / 2.0)


func _is_deck(box: AABB, list: Array) -> bool:
	for g: Dictionary in list:
		for p: Vector3 in [g.a, g.b]:
			if absf(p.y - box.end.y) < 0.05 and box.grow(0.2).has_point(p):
				return true
	return false


func _free(p: Vector2, room: float) -> bool:
	for r in road_rects:
		if r.grow(-0.3).has_point(p):
			return false
	for r in ramps:
		var foot := Vector2(r.a.x, r.a.z)
		var a: Vector2 = foot - (r.run as Vector2).normalized() * RUN_UP
		if Rect2(a, Vector2.ZERO).expand(foot + r.run).grow(r.width / 2.0 + 1.0).has_point(p):
			return false
	for b: AABB in _solids.get(_cell(p.x, p.y), []):
		if Rect2(b.position.x, b.position.z, b.size.x, b.size.z).grow(room).has_point(p):
			return false
	return true


## A low building whose roof is part of a jump route: nothing on top, bright edges.
func _deck(b: AABB) -> void:
	var c := Vector3(b.get_center().x, 0, b.get_center().z)
	_box("brown_w", c, Vector3(b.size.x, b.size.y - 0.5, b.size.z))
	_box("deck", c + Vector3.UP * (b.size.y - 0.5), Vector3(b.size.x + 0.3, 0.5, b.size.z + 0.3))
	for s: float in [-1.0, 1.0]:
		_box("hazard", c + Vector3(s * (b.size.x / 2.0 - 0.2), b.size.y, 0), Vector3(0.5, 0.03, b.size.z))
		_box("hazard", c + Vector3(0, b.size.y, s * (b.size.z / 2.0 - 0.2)), Vector3(b.size.x - 1.0, 0.03, 0.5))
	_solid(b)
	_foot(b)


func _foot(b: AABB) -> void:
	# remembered by every chunk the shadow can reach
	for cx in range(floori((b.position.x - 50) / CHUNK), floori((b.end.x + 50) / CHUNK) + 1):
		for cz in range(floori((b.position.z - 50) / CHUNK), floori((b.end.z + 50) / CHUNK) + 1):
			_chunk((cx + 0.5) * CHUNK, (cz + 0.5) * CHUNK).foot.append(b)


## Cut one long lot into separate houses, so a street reads as many buildings.
func _street_block(b: AABB, district: String) -> void:
	var along_x := b.size.x > b.size.z
	var long := maxf(b.size.x, b.size.z)
	var n := maxi(1, roundi(long / _rng.randf_range(15.0, 21.0)))
	for i in n:
		var piece := b
		if along_x:
			piece.size.x = long / n
			piece.position.x += i * long / n
		else:
			piece.size.z = long / n
			piece.position.z += i * long / n
		piece.size.y = maxf(6.4, b.size.y * (_rng.randf_range(0.72, 1.0) if n > 1 else 1.0))
		_building(piece, district)


func _building(b: AABB, district: String) -> void:
	var c := Vector3(b.get_center().x, 0, b.get_center().z)
	var s := b.size
	s.y = roundf(s.y / 3.2) * 3.2
	b.size.y = s.y
	_solid(b)
	_foot(b)
	if s.y > 12.0:
		big.append(b)
	if s.y > 28.0 and minf(s.x, s.z) > 10.0:
		_tower(c, s, district)
		_shop_signs(b, district)
		return
	var choice: Array = {"Docks": ["panel", "brown", "slab"], "Kilns": ["brick", "panel", "brown"], "Terraces": ["plaster", "panel", "blue"], "Spire": ["panel", "slab"]}.get(district, ["slab", "plaster", "brown"])
	var wall: String = choice[_rng.randi() % choice.size()]
	_box(wall + "_w", c, s)
	_box("concrete", c, Vector3(s.x + 0.24, 0.5, s.z + 0.24))
	_box("concrete", c + Vector3.UP * (s.y - 0.25), Vector3(s.x + 0.7, 0.35, s.z + 0.7))
	for k: float in [-1.0, 1.0]: # wall around the roof
		_box(wall, c + Vector3(k * (s.x / 2.0 - 0.15), s.y, 0), Vector3(0.3, 0.9, s.z))
		_box(wall, c + Vector3(0, s.y, k * (s.z / 2.0 - 0.15)), Vector3(s.x - 0.6, 0.9, 0.3))
	if Downtown.NEON.has(district) and _deco.randf() < 0.45: # light up the corners
		var up: String = Downtown.NEON[district]
		for a: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			_box(up, c + Vector3(a.x * s.x / 2.0, 3.6, a.y * s.z / 2.0), Vector3(0.16, s.y - 4.2, 0.16))
	_box("deck", c + Vector3.UP * (s.y - 0.02), Vector3(s.x - 0.6, 0.06, s.z - 0.6))
	if Downtown.NEON.has(district) and minf(s.x, s.z) > 7.5 and _deco.randf() < 0.5:
		_prop("rig", Downtown.NEON[district], c + Vector3.UP * s.y, 0.0 if s.x > s.z else PI / 2.0)
	else:
		_roof_things(c + Vector3.UP * s.y, s)
	_shop_signs(b, district)
	if wall in ["plaster", "ochre", "blue"] and s.y > 9.0:
		_balconies(c, s)
	if _rng.randf() < 0.6: # awnings
		var shade: String = ["container0", "container2", "container4", "wood"][_rng.randi() % 4]
		for k: float in [-1.0, 1.0]:
			_box(shade, c + Vector3(0, 2.55, k * (s.z / 2.0 + 0.55)), Vector3(s.x * 0.72, 0.1, 1.2), Basis(Vector3.RIGHT, k * 0.28))


func _balconies(c: Vector3, s: Vector3) -> void:
	var cols := maxi(1, floori(s.x / 3.0))
	for col in range(_rng.randi() % 2, cols, 2):
		var x := -s.x / 2.0 + (col + 0.5) * s.x / cols
		for level in range(1, int(s.y / 3.2)):
			for k: float in [-1.0, 1.0]:
				var p := c + Vector3(x, level * 3.2 + 0.55, k * (s.z / 2.0 + 0.5))
				_box("concrete", p, Vector3(2.0, 0.14, 1.0))
				_box("steel_dark", p + Vector3(0, 0.14, k * 0.46), Vector3(2.0, 0.85, 0.05))


func _roof_things(top: Vector3, s: Vector3) -> void:
	if minf(s.x, s.z) < 7.0:
		return
	var spot := func(room: float) -> Vector3:
		return top + Vector3(_rng.randf_range(-0.5, 0.5) * (s.x - room), 0, _rng.randf_range(-0.5, 0.5) * (s.z - room))
	_box("slab", spot.call(5.0), Vector3(3.2, 2.6, 3.6))
	for i in _rng.randi_range(1, 3):
		var p: Vector3 = spot.call(3.0)
		_box("white", p, Vector3(1.6, 1.1, 1.1))
		_box("steel_dark", p + Vector3.UP * 1.1, Vector3(0.9, 0.06, 0.9))
	if _rng.randf() < 0.4: # water tank
		var p: Vector3 = spot.call(5.0)
		for a: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			_box("steel_dark", p + Vector3(a.x, 0, a.y), Vector3(0.15, 2.2, 0.15))
		for k in 2:
			_box("wood", p + Vector3.UP * 2.2, Vector3(2.7, 2.6, 2.7), Basis(Vector3.UP, k * PI / 4.0))
	elif _rng.randf() < 0.4:
		_box("steel", spot.call(4.0), Vector3(0.1, 5.0, 0.1))


## One of the Blender models, standing at `at` and facing `yaw`.
func _prop(kind: String, neon: String, at: Vector3, yaw := 0.0, size := 1.0, solid := Vector3.ZERO) -> void:
	var key := chunk_at(at.x, at.z)
	if not props.has(key):
		props[key] = {}
	var id := kind + "|" + neon
	if not props[key].has(id):
		props[key][id] = []
	props[key][id].append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), at))
	if solid != Vector3.ZERO:
		var half := solid if absf(sin(yaw)) < 0.5 else Vector3(solid.z, solid.y, solid.x)
		_solid(AABB(at - Vector3(half.x, 0, half.z) / 2.0, half))


## The colour of the district this spot belongs to.
func neon_at(x: float, z: float) -> String:
	return "neon_violet" if x > 0.0 and z <= 0.0 else "neon_pink" if x > 0.0 else "neon_aqua" if z <= 0.0 else "neon_orange"


## A lit sign over the shops on every side that looks at a street.
func _shop_signs(b: AABB, district: String) -> void:
	var words: Array = Downtown.WORDS.get(district, [])
	if words.is_empty():
		return
	var c := b.get_center()
	for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var half := absf(n.dot(b.size)) / 2.0
		var wide := b.size.z if n.x != 0.0 else b.size.x
		var street := false
		for out: float in [4.5, 11.0]:
			var p := c + n * (half + out)
			for r in road_rects:
				street = street or r.has_point(Vector2(p.x, p.z))
		if not street or wide < 6.0:
			continue
		var text: String = words[_deco.randi() % words.size()]
		var long := minf(wide - 1.0, text.length() * 0.52 + 0.8)
		var at := Vector3(c.x, 3.0, c.z) + n * (half + 0.22)
		var size := Vector3(0.4, 1.1, long) if n.x != 0.0 else Vector3(long, 1.1, 0.4)
		var neon: String = Downtown.NEON[district]
		_box("steel_dark", at, size)
		_box(neon, at + Vector3.DOWN * 0.1, Vector3(size.x, 0.1, size.z))
		sign_text(text, at + Vector3.UP * 0.55 + n * 0.23, n, (long - 0.6) / (text.length() * 0.52), neon, 80.0)
		var beside := Vector3(-n.z, 0, n.x)
		var wall := Vector3(c.x, 0, c.z) + n * half
		var spot := wall + n * 0.5 - beside * (wide / 2.0 - 1.8)
		if wide > 9.0 and _deco.randf() < 0.35 and _free(Vector2(spot.x, spot.z), -0.2):
			_prop("vendor", neon, spot, atan2(n.x, n.z), 1.0, Vector3(2.1, 2.1, 0.9))
			_prop("pool", neon, wall + n * 2.0 - beside * (wide / 2.0 - 1.8) + Vector3.UP * 0.17, 0.0, 5.0)
		if b.size.y > 12.0 and _deco.randf() < 0.6:
			_prop("wallbox", neon, wall + Vector3.UP * 5.6 - beside * (wide / 2.0 - 1.4), atan2(n.x, n.z))
		if b.size.y > 11.0 and _deco.randf() < 0.55: # a tall sign that sticks out over the pavement
			var along := Vector3(-n.z, 0, n.x) * (wide / 2.0 - 0.8)
			var post := Vector3(c.x, 5.2, c.z) + n * (half + 0.9) + along
			_box("steel_dark", post, Vector3(1.3, 4.6, 0.3) if n.x != 0.0 else Vector3(0.3, 4.6, 1.3))
			for k in 3:
				_box(neon, post + Vector3.UP * (0.45 + k * 1.35), Vector3(0.9, 0.9, 0.42) if n.x != 0.0 else Vector3(0.42, 0.9, 0.9))


## Lettering that glows. `high` is the height of a capital letter in metres, about.
func sign_text(text: String, at: Vector3, face: Vector3, high: float, neon: String, far: float) -> void:
	var key := chunk_at(at.x, at.z)
	if not signs.has(key):
		signs[key] = []
	signs[key].append({"text": text, "at": at, "yaw": atan2(face.x, face.z), "high": high, "neon": neon, "far": far})


func _tower(c: Vector3, s: Vector3, district := "Spire") -> void:
	var skin: String = ["tower_w", "tower2_w", "tower_w", "slab_w"][_rng.randi() % 4]
	var base := minf(12.8, s.y * 0.3)
	_box("slab_w", c, Vector3(s.x, base, s.z))
	_box("concrete", c + Vector3.UP * base, Vector3(s.x + 0.6, 0.4, s.z + 0.6))
	var a := Vector3(s.x - 2.4, (s.y - base) * _rng.randf_range(0.6, 0.8), s.z - 2.4)
	_box(skin, c + Vector3.UP * base, a)
	_box("steel_dark", c + Vector3.UP * (base + a.y), Vector3(a.x + 0.4, 0.6, a.z + 0.4))
	var t := Vector3(a.x * 0.68, s.y - base - a.y, a.z * 0.68)
	_box(skin, c + Vector3.UP * (base + a.y), t)
	_box("steel_dark", c + Vector3.UP * s.y, Vector3(t.x + 0.3, 0.8, t.z + 0.3))
	var neon: String = Downtown.NEON.get(district, "neon_lime") # a crown in the district's colour
	for y: float in [base + a.y + 0.7, s.y + 0.9]:
		var ring := a if y < s.y else t
		_box(neon, c + Vector3.UP * y, Vector3(ring.x + 0.5, 0.35, ring.z + 0.5))
	if not crowns.has(neon):
		crowns[neon] = []
	crowns[neon].append([Transform3D(Basis.IDENTITY, c + Vector3.UP * (s.y + 1.1)), Vector3(t.x + 0.4, 0.6, t.z + 0.4)])
	if minf(t.x, t.z) > 5.0 and _deco.randf() < 0.5:
		_prop("holo", neon, c + Vector3.UP * (s.y + 0.8))
	elif s.y > 48.0:
		_box("steel", c + Vector3.UP * s.y, Vector3(0.4, 13.0, 0.4))
	for k: float in [-0.5, 0.5]: # fins that catch the evening light
		for f: float in [-0.5, 0.5]:
			_box("steel", c + Vector3(k * a.x, base, f * a.z), Vector3(0.5, a.y, 0.5))


func _lamp(p: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	if maxf(absf(p.x), absf(p.z)) < CITY:
		var neon := neon_at(p.x, p.z)
		_prop("lamp", neon, p, yaw, 1.0, Vector3(0.3, 6.0, 0.3))
		_prop("pool", neon, p + turn * Vector3(2.2, 0.0, 0) + Vector3.UP * 0.17, yaw, 11.0)
		return
	_box("steel_dark", p, Vector3(0.36, 0.5, 0.36))
	_box("steel_dark", p, Vector3(0.13, 6.2, 0.13))
	_box("steel_dark", p + turn * Vector3(0.9, 6.1, 0), Vector3(1.9, 0.09, 0.09), turn)
	_box("lamp", p + turn * Vector3(1.6, 6.0, 0), Vector3(0.7, 0.1, 0.28), turn)
	_solid(AABB(p - Vector3(0.15, 0, 0.15), Vector3(0.3, 6.0, 0.3)))


func _park(p: Vector2, yaw: float) -> void:
	var y := terrain(p.x, p.y)
	parked.append(Transform3D(Basis(Vector3.UP, yaw + (PI if _rng.randf() < 0.5 else 0.0)), Vector3(p.x, y, p.y)))
	var half := Vector3(1.0, 0, 2.25) if absf(sin(yaw)) < 0.5 else Vector3(2.25, 0, 1.0)
	parked_boxes.append(AABB(Vector3(p.x, y, p.y) - half, half * 2.0 + Vector3.UP * 1.25))
	_solid(parked_boxes.back())


# ================================================================ the port
func _port() -> void:
	_floor("asphalt", Rect2(212, -200, 242, 400), 0.03)
	_box("concrete", Vector3(453, -4, 0), Vector3(3, 4.3, 400))
	for z in range(-190, 191, 20):
		_box("steel_dark", Vector3(452, 0.3, z), Vector3(0.5, 0.6, 0.5))
	# container rows, with lanes wide enough to throw a car down
	for row in 6:
		for col in 5:
			var x := 356.0 + row * 13.0
			var z := -176.0 + col * 32.0
			if _rng.randf() < 0.12:
				continue
			var high := _rng.randi_range(1, 4)
			for level in high:
				for side in 2:
					for k in 2:
						if level == high - 1 and _rng.randf() < 0.3:
							continue
						_box("container%d" % (_rng.randi() % 5), Vector3(x + side * 2.6, level * 2.62, z + k * 12.4), Vector3(2.44, 2.59, 12.2))
			_solid(AABB(Vector3(x - 1.3, 0, z - 6.2), Vector3(5.2, high * 2.62, 24.8)))
			_foot(AABB(Vector3(x - 1.3, 0, z - 6.2), Vector3(5.2, high * 2.62, 24.8)))
	# a level container route: drive up, jump, and land on the next stack
	for i in 3:
		var z := 40.0 + i * 38.0
		for level in 2:
			for side in 3:
				_box("container%d" % ((i + side + level) % 5), Vector3(368 + side * 2.5, level * 2.62, z + 6.1), Vector3(2.44, 2.59, 12.2))
				_box("container%d" % ((i * 2 + side) % 5), Vector3(368 + side * 2.5, level * 2.62, z + 18.4), Vector3(2.44, 2.59, 12.2))
		var top := AABB(Vector3(366.7, 0, z), Vector3(7.6, 5.3, 24.5))
		_box("deck", Vector3(370.5, 5.2, z + 12.25), Vector3(7.6, 0.1, 24.5))
		_solid(top)
		_foot(top)
		if i > 0:
			gaps.append({"a": Vector3(370.5, 5.3, z - 13.5), "b": Vector3(370.5, 5.3, z)})
			crossing_edges["port_first" if i == 1 else "port_last"] = gaps.back()
	_ramp(Vector3(370.5, 0, 14), Vector3(370.5, 5.3, 40), 7.0)
	landmarks.append({"name": "Container port", "pos": Vector3(345, 0, 20)})
	for i in 3:
		_crane(Vector3(436, 0, -130 + i * 95))
	for i in 3: # sheds
		var at := Vector3(262, 0, -160 + i * 62)
		_shed(at, Vector3(58, 11, 40), "sheet" if i != 1 else "brick")
	for i in 16:
		_box("wood", Vector3(_rng.randf_range(300, 322), 0, _rng.randf_range(-190, 190)), Vector3(1.3, _rng.randf_range(0.8, 1.6), 1.3), Basis(Vector3.UP, _rng.randf()), true)
	_ship(Vector3(476, 0, -40))


func _shed(c: Vector3, s: Vector3, wall: String) -> void:
	_box(wall, c, s)
	_box("concrete", c, Vector3(s.x + 0.2, 1.0, s.z + 0.2))
	for k: float in [-1.0, 1.0]:
		var a := 0.16
		_box("roof_grey", c + Vector3(0, s.y + s.z / 4.0 * tan(a) - 0.1, k * s.z / 4.0), Vector3(s.x + 1.0, 0.25, s.z / 2.0 / cos(a) + 0.4), Basis(Vector3.RIGHT, k * a))
		for d in 3:
			_box("steel_dark", c + Vector3((d - 1) * s.x * 0.3, 0, k * (s.z / 2.0 + 0.03)), Vector3(7, 5.5, 0.12))
	var b := AABB(c - Vector3(s.x / 2, 0, s.z / 2), s)
	_solid(b)
	_foot(b)
	if s.y > 8.0:
		big.append(b)


func _crane(p: Vector3) -> void:
	for x: float in [-9.0, 9.0]:
		for z: float in [-7.0, 7.0]:
			_box("steel_yellow", p + Vector3(x, 0, z), Vector3(1.1, 26, 1.1), Basis.IDENTITY, true)
			_box("steel_dark", p + Vector3(x, 0, z), Vector3(1.9, 1.4, 3.4), Basis.IDENTITY, true)
	for z: float in [-7.0, 7.0]:
		_box("steel_yellow", p + Vector3(0, 12, z), Vector3(19, 1, 0.9))
		_box("steel_yellow", p + Vector3(0, 25, z), Vector3(19, 1.3, 1.0))
	for z: float in [-2.2, 2.2]:
		_box("steel_yellow", p + Vector3(8, 26.4, z), Vector3(62, 1.4, 0.8))
	for i in 9:
		_box("steel", p + Vector3(-20 + i * 7, 26.6, 0), Vector3(0.3, 0.3, 4.2))
	_box("white", p + Vector3(12, 23.6, 0), Vector3(3, 2.6, 2.6))
	_box("steel_yellow", p + Vector3(-6, 27.4, 0), Vector3(1.0, 13, 1.0))
	for k: float in [-1.0, 1.0]:
		_box("steel_dark", p + Vector3(-6 + k * 13.0, 32.6, 0), Vector3(27.5, 0.22, 0.22), Basis(Vector3.BACK, -k * 0.40))
	_box("container0", p + Vector3(20, 13, 0), Vector3(2.44, 2.59, 12.2))
	for z: float in [-4.0, 4.0]:
		_box("steel_dark", p + Vector3(20, 15.6, z), Vector3(0.08, 10.8, 0.08))
	big.append(AABB(p + Vector3(-9, 24, -2), Vector3(18, 4, 4)))


func _ship(p: Vector3) -> void:
	_box("container0", p + Vector3(0, -3, 0), Vector3(24, 9, 150))
	_box("container0", p + Vector3(0, -3, 78), Vector3(17, 10, 17), Basis(Vector3.UP, PI / 4.0))
	_box("white", p + Vector3(0, 6, -58), Vector3(20, 18, 14))
	_box("glass", p + Vector3(0, 20, -50.9), Vector3(18, 2, 0.2))
	for i in 9:
		for k in 7:
			for level in _rng.randi_range(1, 3):
				_box("container%d" % (_rng.randi() % 5), p + Vector3(-9 + k * 3, 6 + level * 2.6, -40 + i * 12.6), Vector3(2.44, 2.59, 12.2))
	big.append(AABB(p + Vector3(-10, 0, -66), Vector3(20, 24, 14)))
	big.append(AABB(p + Vector3(-12, -3, -75), Vector3(24, 9, 150)))
	_solid(AABB(p + Vector3(-12, -3, -75), Vector3(24, 9, 150)))


# ================================================================ the suburbs
func _suburbs() -> void:
	for x: int in [-250, -310, -370, -430]:
		_road(PackedVector2Array([Vector2(x, -138), Vector2(x, 138)]), 6.5, false)
	for x: int in [-250, -310, -370, -430]:
		for z in range(-128, 129, 24):
			if absi(z) < 14:
				continue
			for side: float in [-1.0, 1.0]:
				if x == -250 and side > 0.0 and absi(z) < 40:
					continue
				var at := Vector2(x + side * 16.0, z + _rng.randf_range(-1.5, 1.5))
				if _rng.randf() < 0.1:
					_plant("leaf", at.x, at.y, 1.3)
					continue
				_house(Vector3(at.x, 0, at.y), side)
	for x: int in [-250, -310, -370, -430]:
		for z in range(-120, 121, 40):
			_lamp(Vector3(x + 4.4, 0, z + 10), PI)
	_fuel_station(Vector3(-236, 0, 22))
	landmarks.append({"name": "Suburbs", "pos": Vector3(-340, 0, 6)})


func _house(c: Vector3, side: float) -> void:
	var levels := 1 + int(_rng.randf() < 0.55)
	var s := Vector3(_rng.randf_range(9.0, 11.0), levels * 3.2, _rng.randf_range(9.5, 12.5))
	var wall: String = ["plaster", "ochre", "blue", "brick", "brown"][_rng.randi() % 5]
	var tiles: String = "roof" if _rng.randf() < 0.6 else "roof_grey"
	_box(wall + "_h", c, s)
	_box("concrete", c, Vector3(s.x + 0.2, 0.45, s.z + 0.2))
	var rise := s.x * 0.30
	var a := atan2(rise, s.x / 2.0)
	for k: float in [-1.0, 1.0]: # two roof sides, the ridge runs along the street
		_box(tiles, c + Vector3(k * s.x / 4.0, s.y + rise / 2.0 - 0.08, 0), Vector3(s.x / 2.0 / cos(a) + 0.6, 0.2, s.z + 1.0), Basis(Vector3.BACK, -k * a))
		var z := c.z + k * s.z / 2.0
		_quad(wall, Vector3(c.x - s.x / 2, s.y, z), Vector3(c.x, s.y + rise, z), Vector3(c.x + s.x / 2, s.y, z), Vector3(c.x, s.y - 0.01, z))
		_quad(wall, Vector3(c.x + s.x / 2, s.y, z), Vector3(c.x, s.y + rise, z), Vector3(c.x - s.x / 2, s.y, z), Vector3(c.x, s.y - 0.01, z))
	_box("brick", c + Vector3(s.x * 0.22, s.y, s.z * 0.28), Vector3(0.9, rise + 0.9, 0.9))
	# porch, door, drive and garden, all facing the street
	var f := -side
	var front := c.x + f * s.x / 2.0
	_box("wood", Vector3(front + f * 0.05, 0.3, c.z), Vector3(0.12, 2.2, 1.1))
	_box("concrete", Vector3(front + f * 1.0, 0, c.z), Vector3(2.0, 0.3, 2.8))
	_box(tiles, Vector3(front + f * 1.0, 2.75, c.z), Vector3(2.4, 0.14, 3.2), Basis(Vector3.BACK, -f * 0.12))
	for k: float in [-1.4, 1.4]:
		_box("white", Vector3(front + f * 1.9, 0.3, c.z + k), Vector3(0.14, 2.4, 0.14))
	var drive := Rect2(minf(front, front + f * 8.0), c.z + s.z / 2.0 - 1.0, 8.0, 3.2)
	_floor("pavement", drive, 0.045)
	if _rng.randf() < 0.45:
		_park(Vector2(front + f * 4.0, drive.get_center().y), PI / 2.0)
	var line := front + f * 5.6
	for k in 5:
		var z := c.z - s.z / 2.0 - 3.0 + k * 1.9
		_box("white", Vector3(line, 0, z), Vector3(0.08, 0.85, 1.7))
	if _rng.randf() < 0.7:
		_plant("leaf", c.x + side * (s.x / 2.0 + 3.0), c.z + _rng.randf_range(-4, 4), _rng.randf_range(0.7, 1.1))
	for k in 2:
		_plant("bush", front + f * 1.0, c.z + (k * 2 - 1) * _rng.randf_range(2.6, 3.6), _rng.randf_range(0.7, 1.0), false)
	var b := AABB(c - Vector3(s.x / 2, 0, s.z / 2), s + Vector3.UP * rise * 0.6)
	_solid(b)
	_foot(b)


func _fuel_station(c: Vector3) -> void:
	_floor("asphalt", Rect2(c.x - 13, c.z - 13, 24, 32), 0.05)
	_box("white", c + Vector3(-1, 4.6, 6), Vector3(17, 0.8, 11))
	_box("container0", c + Vector3(-1, 4.75, 6), Vector3(17.2, 0.4, 11.2))
	for x: float in [-6.0, 4.0]:
		_box("steel", c + Vector3(x, 0, 6), Vector3(0.4, 4.6, 0.4), Basis.IDENTITY, true)
		_box("concrete", c + Vector3(x, 0, 3.5), Vector3(1.2, 0.2, 2.6))
		_box("container0", c + Vector3(x, 0.2, 3.5), Vector3(0.7, 1.6, 0.9), Basis.IDENTITY, true)
	_box("plaster_w", c + Vector3(-1, 0, -7), Vector3(16, 3.6, 8), Basis.IDENTITY, true)
	_foot(AABB(c + Vector3(-9, 0, -11), Vector3(16, 3.6, 8)))


# ================================================================ the airfield
func _airfield() -> void:
	_floor("asphalt", Rect2(-250, -378, 500, 34), 0.05)
	_floor("asphalt", Rect2(-250, -330, 420, 14), 0.05)
	_floor("asphalt", Rect2(-120, -346, 40, 46), 0.045)
	for x in range(-240, 240, 16):
		_floor("paint", Rect2(x, -361.4, 8, 0.8), 0.09)
	for k in 8:
		_floor("paint", Rect2(-246, -375 + k * 3.8, 12, 1.6), 0.09)
		_floor("paint", Rect2(234, -375 + k * 3.8, 12, 1.6), 0.09)
	for x: int in [30, 90, 150]:
		_shed(Vector3(x, 0, -300), Vector3(44, 10, 26), "sheet")
	_box("slab_w", Vector3(-30, 0, -300), Vector3(9, 12.8, 9), Basis.IDENTITY, true)
	_box("glass", Vector3(-30, 12.8, -300), Vector3(11, 3, 11))
	_box("steel_dark", Vector3(-30, 15.8, -300), Vector3(12, 0.5, 12))
	_foot(AABB(Vector3(-34.5, 0, -304.5), Vector3(9, 15, 9)))
	big.append(AABB(Vector3(-34.5, 0, -304.5), Vector3(9, 15, 9)))
	# the long jump: a run-up, one big ramp, and a landing deck to reach
	_ramp(Vector3(-60, 0, -361), Vector3(-26, 7.5, -361), 9.0)
	var land := AABB(Vector3(14, 0, -368), Vector3(46, 5.2, 14))
	_deck(land)
	crossing_edges.airfield = {"a": ramps.back().b, "b": Vector3(land.position.x, land.end.y, land.get_center().z)}
	_ramp(Vector3(84, 0, -361), Vector3(60, 5.2, -361), 9.0)
	landmarks.append({"name": "Long jump", "pos": Vector3(-190, 0, -361)})


# ================================================================ farmland, tower and forest
func _country() -> void:
	for f: Array in [[Vector2(120, 330), 0.0], [Vector2(-150, 420), 1.2], [Vector2(190, 540), 0.4]]:
		_farm(f[0])
	# radio mast on the highest hill near the forest road
	var best := Vector2(-300, 400)
	for i in 160:
		var p := Vector2(_rng.randf_range(-450, -60), _rng.randf_range(350, 460))
		if terrain(p.x, p.y) > terrain(best.x, best.y) and _clear_of_roads(p, 14.0):
			best = p
	var y := terrain(best.x, best.y)
	var at := Vector3(best.x, y, best.y)
	_box("concrete", at - Vector3.UP * 3.0, Vector3(9, 3.4, 9), Basis.IDENTITY, true)
	_box("slab", at + Vector3(2.4, 0.4, 0), Vector3(3, 2.8, 4))
	for level in 9:
		var w := 3.0 - level * 0.28
		for a: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			_box("container0" if level % 2 == 0 else "white", at + Vector3(a.x * w / 2, 0.4 + level * 4.4, a.y * w / 2), Vector3(0.2, 4.4, 0.2))
		for k in 2:
			_box("steel", at + Vector3(0, 0.4 + level * 4.4, 0), Vector3(w * 1.38, 0.12, 0.12), Basis(Vector3.UP, PI / 4.0 + k * PI / 2.0))
	big.append(AABB(at + Vector3(-1, 0, -1), Vector3(2, 40, 2)))
	landmarks.append({"name": "Radio mast", "pos": at + Vector3(8, 0, 0)})


func _farm(p: Vector2) -> void:
	var y := terrain(p.x, p.y)
	var c := Vector3(p.x, y, p.y)
	_box("dirt", c - Vector3.UP * 4.0, Vector3(46, 4.1, 34), Basis.IDENTITY, true)
	var s := Vector3(12, 6, 18)
	var at := c + Vector3(-12, 0, 0)
	_box("barn", at, s)
	for k: float in [-1.0, 1.0]:
		_box("roof_grey", at + Vector3(k * 3.2, 7.35, 0), Vector3(7.6, 0.25, 19.4), Basis(Vector3.BACK, -k * 0.55))
		for f: float in [-1.0, 1.0]:
			var z := at.z + f * 9.0
			_quad("barn", Vector3(at.x - 6, y + 6, z), Vector3(at.x, y + 9.6, z), Vector3(at.x + 6, y + 6, z), Vector3(at.x, y + 5.9, z))
			_quad("barn", Vector3(at.x + 6, y + 6, z), Vector3(at.x, y + 9.6, z), Vector3(at.x - 6, y + 6, z), Vector3(at.x, y + 5.9, z))
	_box("white", at + Vector3(0, 0, 9.05), Vector3(4.4, 4.2, 0.1))
	_solid(AABB(at - Vector3(6, 0, 9), Vector3(12, 8, 18)))
	_foot(AABB(at - Vector3(6, 0, 9), Vector3(12, 8, 18)))
	for i in 2:
		var q := c + Vector3(6 + i * 6, 0, -9)
		for k in 3:
			_box("steel", q, Vector3(4.2, 11, 2.45), Basis(Vector3.UP, k * PI / 3.0))
		_box("steel_dark", q + Vector3.UP * 11, Vector3(3.0, 1.0, 3.0), Basis(Vector3.UP, 0.4))
		_solid(AABB(q - Vector3(2, 0, 2), Vector3(4, 12, 4)))
	for i in 7:
		_box("wood", c + Vector3(_rng.randf_range(4, 18), 0, _rng.randf_range(2, 13)), Vector3(1.8, 1.2, 1.2), Basis(Vector3.UP, _rng.randf() * 3.0), true)
	_house(Vector3(p.x + 32, 0, p.y), 1.0) if y < 0.1 else _cabin(c + Vector3(13, 0, 7))


func _cabin(c: Vector3) -> void:
	_box("plaster_h", c, Vector3(9, 3.2, 7), Basis.IDENTITY, true)
	for k: float in [-1.0, 1.0]:
		_box("roof", c + Vector3(0, 4.05, k * 1.95), Vector3(10, 0.2, 4.6), Basis(Vector3.RIGHT, k * 0.5))


func _clear_of_roads(p: Vector2, room: float) -> bool:
	for line in roads:
		for i in line.size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1]).distance_to(p) < room:
				return false
	return true


func _forest() -> void:
	# keep plants off the levelled places, except their grassy edges
	for gx in range(-39, 39):
		for gz in range(-39, 39):
			var p := Vector2(gx, gz) * 15.0 + Vector2(_rng.randf(), _rng.randf()) * 14.0
			if FLAT[0].grow(4).has_point(p) or FLAT[1].grow(4).has_point(p) or FLAT[2].grow(-2).has_point(p) or FLAT[3].grow(-2).has_point(p):
				continue
			var y := terrain(p.x, p.y)
			if y < 0.6 or not _clear_of_roads(p, 8.5) or not _solids.get(_cell(p.x, p.y), []).is_empty() and not _free(p, 2.0):
				continue
			var wood := _woods.get_noise_2d(p.x, p.y) + smoothstep(8.0, 22.0, y) * 0.35
			if wood > 0.05:
				_plant("pine" if _rng.randf() < 0.65 else "leaf", p.x, p.y, _rng.randf_range(0.9, 1.6))
				if _rng.randf() < 0.6:
					_plant("pine", p.x + _rng.randf_range(4, 8), p.y + _rng.randf_range(-6, 6), _rng.randf_range(0.7, 1.3))
				if _rng.randf() < 0.4:
					_plant("bush", p.x + _rng.randf_range(-4, 4), p.y + _rng.randf_range(-4, 4), _rng.randf_range(0.7, 1.3), false)
			elif _rng.randf() < 0.07:
				var s := Vector3(_rng.randf_range(1.2, 3.4), _rng.randf_range(0.9, 2.2), _rng.randf_range(1.2, 3.0))
				_box("rock", Vector3(p.x, y - s.y * 0.3, p.y), s, Basis.from_euler(Vector3(_rng.randf_range(-0.2, 0.2), _rng.randf() * 3.0, _rng.randf_range(-0.2, 0.2))), true)
			else:
				for k in 5:
					_plant("tuft", p.x + _rng.randf_range(-7, 7), p.y + _rng.randf_range(-7, 7), _rng.randf_range(0.8, 1.6), false)
