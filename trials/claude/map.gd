extends RefCounted
## Claude's map entry: a small city made for throwing cubes.
## Streets are uneven on purpose, roofs line up for bridge throws, and every district plays differently.

const HALF := 190.0
const LINES_X: Array[Vector2] = [ # centre, width
	Vector2(-180, 12), Vector2(-112, 10), Vector2(-50, 18), Vector2(24, 10), Vector2(98, 14), Vector2(180, 12)]
const LINES_Z: Array[Vector2] = [
	Vector2(-180, 12), Vector2(-104, 14), Vector2(-34, 10), Vector2(40, 18), Vector2(108, 10), Vector2(180, 12)]
const PAVEMENT := 3.0
const ALLEY := 8.0

var _rng := RandomNumberGenerator.new()
var _out: Dictionary


func build(seed_value: int) -> Dictionary:
	_rng.seed = seed_value
	_out = {
		"half": HALF, "roads": [], "buildings": [], "ramps": [], "gaps": [], "plazas": [],
		"props": [], "landmarks": [], "spawn": Vector3.ZERO, "spawn_yaw": 0.0,
	}
	for x in LINES_X:
		_out.roads.append(Rect2(x.x - x.y / 2, -HALF, x.y, HALF * 2))
	for z in LINES_Z:
		_out.roads.append(Rect2(-HALF, z.x - z.y / 2, HALF * 2, z.y))
	for i in LINES_X.size() - 1:
		for j in LINES_Z.size() - 1:
			var a := Vector2(LINES_X[i].x + LINES_X[i].y / 2, LINES_Z[j].x + LINES_Z[j].y / 2)
			var b := Vector2(LINES_X[i + 1].x - LINES_X[i + 1].y / 2, LINES_Z[j + 1].x - LINES_Z[j + 1].y / 2)
			_block(i, j, Rect2(a, b - a).grow(-PAVEMENT))
	_street_props()
	_out.spawn = Vector3(LINES_X[2].x, 0, -150)
	return _out


func _district(i: int, j: int) -> String:
	if i == 2 and j == 2:
		return "plaza"
	if i >= 3 and j <= 1:
		return "scrapyard"
	if i <= 1 and j >= 3:
		return "old_town"
	if i >= 3 and j >= 3:
		return "rooftops"
	return "downtown" if absi(i - 2) + absi(j - 2) <= 2 else "midtown"


func _block(i: int, j: int, area: Rect2) -> void:
	var kind := _district(i, j)
	match kind:
		"plaza":
			_out.plazas.append(area)
			_out.landmarks.append({"name": "Cube Monument", "pos": Vector3(area.get_center().x, 0, area.get_center().y)})
			return
		"scrapyard":
			# mostly open: big landing space, sheds along one side, stacks to jump from
			var yard := area
			yard.size.y -= 16.0
			_out.plazas.append(yard)
			var sheds := Rect2(area.position.x, area.end.y - 14.0, area.size.x, 14.0)
			_lots(sheds, kind, 5.0, 8.0, 18.0, ALLEY)
			return
		"old_town":
			_lots(area, kind, 5.0, 9.0, 15.0, 7.0)
		"rooftops":
			_lots(area, kind, 6.0, 8.6, 19.0, ALLEY)
		"downtown":
			_lots(area, kind, 32.0, 70.0, 26.0, ALLEY)
		_:
			_lots(area, kind, 13.0, 26.0, 21.0, ALLEY)
	if (i + j) % 4 == 0 and kind == "midtown":
		_out.landmarks.append({"name": "Corner %d" % _out.landmarks.size(), "pos": Vector3(area.position.x, 0, area.position.y)})


## Cut a block into lots with driveable alleys between, then look for roofs that face each other.
func _lots(area: Rect2, kind: String, low: float, high: float, lot: float, alley: float) -> void:
	var nx := maxi(1, int((area.size.x + alley) / (lot + alley)))
	var nz := maxi(1, int((area.size.y + alley) / (lot + alley)))
	var w := (area.size.x - alley * (nx - 1)) / nx
	var d := (area.size.y - alley * (nz - 1)) / nz
	var roofs := {}
	for x in nx:
		for z in nz:
			var h := snappedf(_rng.randf_range(low, high), 0.1)
			var cut := _rng.randf_range(0.0, 1.2) if kind != "rooftops" else 0.0
			var at := Vector3(area.position.x + x * (w + alley) + cut, 0, area.position.y + z * (d + alley) + cut)
			var box := AABB(at, Vector3(w - cut * 2, h, d - cut * 2))
			_out.buildings.append({"aabb": box, "district": kind})
			roofs[Vector2i(x, z)] = box
	var ramped := false
	for cell: Vector2i in roofs:
		var a: AABB = roofs[cell]
		for side: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			if not roofs.has(cell + side):
				continue
			var b: AABB = roofs[cell + side]
			if absf(a.end.y - b.end.y) > 3.0 or high > 30.0:
				continue
			var ca := a.get_center()
			var cb := b.get_center()
			if side.x == 1:
				_out.gaps.append({"a": Vector3(a.end.x, a.end.y, ca.z), "b": Vector3(b.position.x, b.end.y, ca.z)})
			else:
				_out.gaps.append({"a": Vector3(ca.x, a.end.y, a.end.z), "b": Vector3(ca.x, b.end.y, b.position.z)})
			# one ramp per low block, running up the alley beside the first roof
			if not ramped and side.x == 1 and a.end.y <= 8.6 and a.size.z >= a.end.y * 1.75:
				ramped = true
				var x0 := a.end.x + 2.1
				_out.ramps.append({"a": Vector3(x0, 0, a.position.z), "b": Vector3(x0, a.end.y, a.end.z), "width": 4.0})
				_out.gaps.pop_back()


func _street_props() -> void:
	for line in LINES_X:
		var z := -HALF + 14.0
		while z < HALF - 10.0:
			for s: float in [-1.0, 1.0]:
				var p := Vector3(line.x + s * (line.y / 2 + 1.0), 0, z)
				if _off_road(p):
					_out.props.append({"kind": "lamp", "pos": p})
			z += 24.0
	for yard: Rect2 in _out.plazas:
		if yard.size.x < 20.0:
			continue
		for k in 6: # keep the middle clear for landing
			var edge := Vector2(_rng.randf_range(yard.position.x, yard.end.x), yard.position.y + 1.5 if k % 2 == 0 else yard.end.y - 1.5)
			_out.props.append({"kind": "crate", "pos": Vector3(edge.x, 0, edge.y)})


func _off_road(p: Vector3) -> bool:
	for r: Rect2 in _out.roads:
		if r.has_point(Vector2(p.x, p.z)):
			return false
	return true
