extends RefCounted
## The trial city with a first crossing on the Docks runway.
## Four rotated neighbourhoods. Each has a runway, a launch deck, a fork
## in the roof route and a clear return lane. Local +z points up the runway.

const HALF := 208.0
const STREET := 16.0
const NAMES := ["Docks", "Kilns", "Terraces", "Spire"]
const HEIGHTS := [9.0, 15.0, 22.0, 32.0]
const AVENUE := [30.0, 40.0, 50.0, 64.0] # the main avenues are the tall ones
const RUNWAY_X := -69.0

var _city: Dictionary
var _rng := RandomNumberGenerator.new()
var _district: int


func build(seed_value: int) -> Dictionary:
	_rng.seed = seed_value
	_city = {"half": HALF, "roads": [], "buildings": [], "ramps": [], "gaps": [],
		"plazas": [], "props": [], "landmarks": [], "crossing_edges": {},
		"spawn": Vector3(RUNWAY_X, 0, -138), "spawn_yaw": 0.0}
	for line in range(-200, 201, 100):
		_city.roads.append(Rect2(-HALF, line - STREET / 2, HALF * 2, STREET))
		_city.roads.append(Rect2(line - STREET / 2, -HALF, STREET, HALF * 2))
	for i in 4:
		_district = i
		_approach()
		_roofs()
		_skyline()
		_court()
	return _city


# Exact quarter turns keep road seams and bridge endpoints coincident.
func _point(x: float, z: float, y := 0.0) -> Vector3:
	match _district:
		1: return Vector3(z, y, -x)
		2: return Vector3(-x, y, -z)
		3: return Vector3(-z, y, x)
		_: return Vector3(x, y, z)


func _rect(x: float, z: float, width: float, depth: float) -> Rect2:
	var a := _point(x, z)
	var b := _point(x + width, z + depth)
	return Rect2(a.x, a.z, b.x - a.x, b.z - a.z).abs()


func _block(x: float, z: float, width: float, depth: float, high: float) -> void:
	var r := _rect(x, z, width, depth)
	var box := AABB(Vector3(r.position.x, 0, r.position.y), Vector3(r.size.x, high, r.size.y))
	_city.buildings.append({"aabb": box, "district": NAMES[_district]})


func _approach() -> void:
	# The feeder connects both cross streets. Its wide apron takes missed throws.
	_city.roads.append(_rect(RUNWAY_X - 6, -192, 12, 84))
	_city.plazas.append(_rect(-90, -152, 45, 42))
	_city.landmarks.append({"name": NAMES[_district] + " gate", "pos": _point(-52, -98)})
	for x in [-82, -56]:
		for z in [-187, -173, -159]:
			_city.props.append({"kind": "lamp", "pos": _point(x, z)})
	var h: float = AVENUE[_district]
	for j in 3:
		_block(-40, -189 + j * 28, 28, 22, h * _rng.randf_range(0.78, 1.15))
		_city.props.append({"kind": "crate", "pos": _point(-43, -181 + j * 28)})


func _gap(a: Vector3, b: Vector3) -> void:
	_city.gaps.append({"a": a, "b": b})


func _roofs() -> void:
	# Two parallel lanes with a transverse bridge at each end. A longer jump
	# saves a turn. The second ramp offers a retry after a miss.
	var y := 5.0 + 1.4 * _district
	var short_span := float(_rng.randi_range(7, 10))
	var long_span := float(_rng.randi_range(14, 18))
	for x: float in [RUNWAY_X, -31.0]:
		var gap := long_span if x == RUNWAY_X else short_span
		var ramp_start := -90.0
		var ramp_end := -66.0
		var landing := y
		# A short takeoff deck preserves the jump from an ordinary running
		# throw. A slightly lower landing also lets the robot clear the lip.
		if _district == 0 and x == RUNWAY_X:
			gap = 8.0
			ramp_start = -77.0
			ramp_end = -59.0
			landing = 3.8
			_city.docks = {"start": _point(x, -130), "ramp": _point(x, ramp_start),
				"crest": _point(x, ramp_end, y), "lip": _point(x, -49, y), "land": _point(x, -49 + gap, landing),
				"end": _point(x, -10, landing)}
		var far_edge := -49.0 + gap
		_block(x - 13, ramp_end, 26, -49.0 - ramp_end, y)
		_block(x - 13, far_edge, 26, -10 - far_edge, landing)
		_gap(_point(x, -49, y), _point(x, far_edge, landing))
		if _district == 0 and x != RUNWAY_X:
			_city.crossing_edges.link = _city.gaps.back()
		elif _district == 3 and x != RUNWAY_X:
			_city.crossing_edges.sky = _city.gaps.back()
		elif _district == 1 and x != RUNWAY_X:
			_city.crossing_edges.kilns = _city.gaps.back()
		elif _district == 3 and x == RUNWAY_X:
			_city.crossing_edges.spire = _city.gaps.back()
		_city.ramps.append({"a": _point(x, ramp_start), "b": _point(x, ramp_end, y), "width": 10.0})
	_gap(_point(-56, -57, y), _point(-44, -57, y))
	if _district == 2:
		_city.crossing_edges.terraces = _city.gaps.back()
	_gap(_point(-56, -20, _city.docks.land.y if _district == 0 else y), _point(-44, -20, y))


func _skyline() -> void:
	# The corner lots trade a broad warehouse for narrower towers as we climb.
	# Offsetting the service court changes the path between the two rows.
	var h: float = HEIGHTS[_district]
	var split := _rng.randf_range(-163.0, -137.0)
	var columns := 2 if _district < 2 else 3
	var pitch := 78.0 / columns
	for j in columns:
		var x := -189.0 + pitch * j
		var width := pitch - _rng.randf_range(4.0, 9.0)
		_block(x, -189, width, split - 6 + 189, h * _rng.randf_range(0.82, 1.18))
		_block(x, split + 6, width, -117 - split, h * _rng.randf_range(0.78, 1.26))
		_city.props.append({"kind": "lamp", "pos": _point(x + 2, split - 4)})


func _court() -> void:
	# An east-west cut through the block opens into a second practice space.
	var lane := float(_rng.randi_range(-59, -41))
	_city.roads.append(_rect(-192, lane - 5, 84, 10))
	_city.plazas.append(_rect(-153, lane - 14, 42, 28))
	var h: float = HEIGHTS[_district]
	for x in [-189, -151]:
		_block(x, -90, 35, lane - 16 + 90, h * _rng.randf_range(0.8, 1.1))
		_block(x, lane + 16, 35, -26 - lane, h * _rng.randf_range(0.9, 1.2))
