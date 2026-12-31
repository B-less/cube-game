extends RefCounted
## The heart of the city. Four avenues of buildings step down like a bowl towards
## the Core, a tower with an open deck and a giant cube that keeps building itself.
## Everything is laid out for one quarter and turned three times, like the streets.
## The roof routes and ramps stay clear: only the outer six metres are built on.

const NAMES := ["Docks", "Kilns", "Terraces", "Spire"]
const NEON := {"Docks": "neon_aqua", "Kilns": "neon_orange", "Terraces": "neon_pink", "Spire": "neon_violet"}
const WORDS := {
	"Docks": ["DOCKSIDE DINER", "NET & ANCHOR", "SALT BAR", "TIDE TOOLS", "HARBOUR RADIO", "GULL CAFE"],
	"Kilns": ["KILN COFFEE", "HOT BREAD", "CLAY WORKS", "EMBER GRILL", "BRICK & CO", "NIGHT OVEN"],
	"Terraces": ["ROOFTOP TEA", "BALCONY BOOKS", "PINK NOODLES", "TERRACE HOTEL", "SKY GARDEN", "SOFT SHOES"],
	"Spire": ["SPIRE BANK", "LIFT 24", "GLASSHOUSE", "ORBIT GYM", "HIGH LINE", "NEON LAB"]}
const HUGE := ["THROW IT", "FOLD & GO", "CATCH IT", "CUBE CITY"]
const DECK := 42.0 # height of the Core's open deck
const COUNTER := Vector3(-58.5, 0, -124.6) # where the player stands at Cube Works
const LIFT := Vector2(-13.0, -20.0)

var _map: WorldMap
var _rng := RandomNumberGenerator.new()


static func turn(q: int, x: float, z: float, y := 0.0) -> Vector3:
	match q:
		1: return Vector3(z, y, -x)
		2: return Vector3(-x, y, -z)
		3: return Vector3(-z, y, x)
		_: return Vector3(x, y, z)


func build(map: WorldMap, seed_value: int) -> void:
	_map = map
	_rng.seed = seed_value + 77
	for q in 4:
		_avenue(q)
		_core_corner(q)
	_core_deck()
	_cube_works()
	map.landmarks.append({"name": "The Core", "pos": Vector3.ZERO})


func _area(q: int, x: float, z: float, w: float, d: float) -> Rect2:
	var a := turn(q, x, z)
	var b := turn(q, x + w, z + d)
	return Rect2(a.x, a.z, b.x - a.x, b.z - a.z).abs()


func _put(mat: String, q: int, x: float, z: float, y: float, w: float, h: float, d: float, solid := false) -> void:
	_map._box(mat, turn(q, x, z, y), Vector3(w, h, d) if q % 2 == 0 else Vector3(d, h, w), Basis.IDENTITY, solid)


func _house(q: int, x: float, z: float, w: float, d: float, h: float) -> void:
	var r := _area(q, x, z, w, d)
	_map._building(AABB(Vector3(r.position.x, 0, r.position.y), Vector3(r.size.x, h, r.size.y)), NAMES[q])


# ================================================================ the avenues
func _avenue(q: int) -> void:
	var neon: String = NEON[NAMES[q]]
	# slim houses on the street side of the roof route, lower near the Core
	_house(q, -24.0, -66.0, 6.3, 17.0, 38.4)
	_house(q, -24.0, -37.0, 6.3, 13.0, 25.6)
	_house(q, -24.0, -24.0, 6.3, 14.0, 16.0)
	# a lit gate where the roof route ends
	var y := 5.0 + 1.4 * q
	_put("steel_dark", q, -41.5, -12.5, 0.0, 4.0, y + 9.0, 4.0, true)
	_put("steel_dark", q, -33.5, -12.5, y + 7.4, 20.0, 1.6, 1.6)
	_put(neon, q, -33.5, -11.6, y + 8.0, 19.0, 0.35, 0.2)
	_put(neon, q, -41.5, -10.4, 1.0, 0.35, y + 7.5, 0.2)
	# light along both kerbs leads the eye to the middle
	for x: float in [-8.35, 8.1]:
		_map._floor(neon, _area(q, x, -188.0, 0.25, 158.0), 0.12)
	# big boards: one on the tall house, one over the avenue
	_board(HUGE[q], q, -17.4, -57.5, 27.0, 13.0, 6.0, neon)
	_portal(q, -96.0, neon)
	_portal(q, -186.0, neon)
	_street_life(q, neon)


## The gate model across the avenue, with the district's name on both sides.
func _portal(q: int, z: float, neon: String) -> void:
	_map._prop("gate", neon, turn(q, 0.0, z), q * PI / 2.0)
	for s: float in [-1.0, 1.0]:
		_map._solid(AABB(turn(q, s * 10.4, z) - Vector3(0.8, 0, 0.8), Vector3(1.6, 9.0, 1.6)))
		_map._prop("pool", neon, turn(q, s * 8.0, z, 0.17), 0.0, 9.0)
		_map.sign_text(NAMES[q].to_upper(), turn(q, 0.0, z + s * 0.62, 12.72), turn(q, 0.0, s), 1.25, neon, 160.0)


## Food, machines and cube points on the wide pavement.
func _street_life(q: int, neon: String) -> void:
	var face := PI / 2.0 + q * PI / 2.0 # towards the avenue
	for z: float in [-75.0, -43.0, -28.0]:
		_map._prop("stall", neon, turn(q, -15.4, z), face, 1.0, Vector3(3.6, 3.0, 2.4))
		_map._prop("pool", "neon_orange", turn(q, -12.5, z, 0.17), 0.0, 8.0)
	for z: float in [-52.0, -34.0, -88.0]:
		_map._prop("kiosk", "neon_lime", turn(q, -10.6, z), face, 1.0, Vector3(1.2, 2.9, 1.2))
		_map._prop("pool", "neon_lime", turn(q, -10.6, z, 0.17), 0.0, 5.0)


## A billboard whose face looks towards the avenue.
func _board(text: String, q: int, x: float, z: float, y: float, wide: float, high: float, neon: String) -> void:
	_put("steel_dark", q, x, z, y, 0.5, high, wide)
	for s: float in [-1.0, 1.0]:
		_put(neon, q, x + 0.27, z, y + (high - 0.3 if s > 0.0 else 0.0), 0.1, 0.3, wide)
		_put(neon, q, x + 0.27, z + s * (wide / 2.0 - 0.15), y, 0.1, high, 0.3)
	_map.sign_text(text, turn(q, x + 0.36, z, y + high / 2.0), turn(q, 1.0, 0.0), wide / (text.length() * 0.56), neon, 260.0)


## The owner's parts shop, beside the start and clear of the run-up.
func _cube_works() -> void:
	var at := Vector3(-58.5, 0, -121.0)
	_map._prop("cube_works", "neon_aqua", at, PI)
	_map._solid(AABB(at + Vector3(-2.9, 0, -1.3), Vector3(5.8, 3.05, 2.8)))
	_map._solid(AABB(at + Vector3(2.45, 0, 1.05), Vector3(1.05, 1.2, 1.0))) # the cases
	_map._prop("pool", "neon_orange", at + Vector3(0, 0.17, -3.0), 0.0, 9.0)
	_map._foot(AABB(at + Vector3(-2.9, 0, -1.3), Vector3(5.8, 3.05, 2.6)))
	_map.landmarks.append({"name": "Cube Works", "pos": at + Vector3(0, 0, -4.0)})


# ================================================================ the Core
func _core_corner(q: int) -> void:
	var leg := turn(q, -13.0, -13.0)
	_map._prop("core_leg", "neon_lime", leg)
	_map._prop("pool", "neon_lime", leg + Vector3.UP * 0.17, 0.0, 16.0)
	_map._solid(AABB(leg - Vector3(3.0, 0, 3.0), Vector3(6.0, 2.4, 6.0)))
	var b := AABB(leg - Vector3(2.1, 0, 2.1), Vector3(4.2, DECK, 4.2))
	_map._solid(b)
	_map._foot(b)
	_map.big.append(b)
	_put("steel_dark", q, 0.0, -13.0, 27.0, 21.6, 1.6, 1.6) # braces high above the road
	_put("neon_lime", q, 0.0, -13.9, 27.65, 21.0, 0.3, 0.2)
	# rails of the lift
	for s: float in [-1.0, 1.0]:
		_put("steel", q, LIFT.x + s * 2.35, LIFT.y + 2.4, 0.0, 0.3, DECK, 0.3)
	_put("neon_lime", q, LIFT.x, LIFT.y, 0.03, 4.8, 0.05, 4.8)
	# a cube seen from its corner, painted across the crossroads
	var ring := [Vector2(0, -7.4), Vector2(6.4, -3.7), Vector2(6.4, 3.7), Vector2(0, 7.4), Vector2(-6.4, 3.7), Vector2(-6.4, -3.7)]
	if q == 0:
		for i in 6:
			_line(ring[i], ring[(i + 1) % 6])
		for i: int in [1, 3, 5]:
			_line(Vector2.ZERO, ring[i])


func _line(a: Vector2, b: Vector2) -> void:
	var side := (b - a).normalized().orthogonal() * 0.22
	var p := [a - side, b - side, b + side, a + side]
	_map._quad("neon_lime", Vector3(p[0].x, 0.13, p[0].y), Vector3(p[1].x, 0.13, p[1].y), Vector3(p[2].x, 0.13, p[2].y), Vector3(p[3].x, 0.13, p[3].y))


func _core_deck() -> void:
	# a square ring to stand on, open in the middle and without rails: jump off!
	for s: float in [-1.0, 1.0]:
		_slab(Vector3(0, 0, s * 13.0), Vector2(36.0, 10.0))
		_slab(Vector3(s * 13.0, 0, 0), Vector2(10.0, 16.0))
		for e: float in [18.0, 8.0]:
			var long := 36.0 if e == 18.0 else 16.6
			_map._box("hazard", Vector3(0, DECK, s * (e - 0.25 if e == 18.0 else e + 0.25)), Vector3(long, 0.04, 0.5))
			_map._box("hazard", Vector3(s * (e - 0.25 if e == 18.0 else e + 0.25), DECK, 0), Vector3(0.5, 0.04, long - 1.0))
		_map._box("neon_lime", Vector3(0, DECK - 0.8, s * 18.05), Vector3(36.0, 0.4, 0.12))
		_map._box("neon_lime", Vector3(s * 18.05, DECK - 0.8, 0), Vector3(0.12, 0.4, 36.0))


func _slab(c: Vector3, s: Vector2) -> void:
	_map._box("deck", c + Vector3.UP * (DECK - 1.2), Vector3(s.x, 1.2, s.y), Basis.IDENTITY, true)
	_map.big.append(AABB(c + Vector3(-s.x / 2.0, DECK - 1.2, -s.y / 2.0), Vector3(s.x, 1.2, s.y)))
