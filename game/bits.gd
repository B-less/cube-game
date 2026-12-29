class_name Bits
extends MultiMeshInstance3D
## The small glowing cubes that crashes leave in the street.
##
## Whatever breaks calls `burst()`. Everyone in a room works out the same bits from the
## same seed. The phone that made a burst decides who gets each of its bits, so no bit
## is ever counted twice. What a player carries is `parts.carried`; half of it spills in
## a crash. At Cube Works it moves to `parts.bank`, where it is safe and can be spent.
##
## Messages:  burst {k, p, v, n, c, s, car, wreck}   k names it, c is what it is worth
##            want {k, i}   to the maker: "may I have these?"
##            got {k, i, w} the maker's answer to all: they went to player w

signal collected(worth: int)

const STEP := 1.0 / 30.0 # the same on every phone, so the bits come to rest in the same places
const LIFE := 30.0
const MOST := 40 # in one burst
const LIMIT := [80, 140, 200] # for each graphics level

class Bit:
	var key := ""
	var i := 0
	var worth := 1
	var pos := Vector3.ZERO
	var was := Vector3.ZERO
	var vel := Vector3.ZERO
	var rest := false
	var age := 0.0
	var wait := 0.6 # seconds before it can be picked up
	var pull := false
	var asked := 0.0 # waiting for the maker's answer
	var turn := 0.0

var g: Node
var all: Array[Bit] = []
var asked := {} # "key/i" -> worth, for bits the maker has not answered about yet
var _count := 0
var _left := 0.0 # time not yet stepped
var _row := 0 # picked up quickly one after the other
var _row_t := 0.0
var _wants := {} # key -> indexes to ask for in the next message
var _gots := {} # "key|winner" -> indexes to announce
var _post_t := 0.0
var _budget := {} # friend -> bursts they may still send


func setup(game: Node) -> void:
	g = game
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.22
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.75, 0.05)
	mat.emission_enabled = true
	mat.emission = Color(0.62, 1.0, 0.10)
	mat.emission_energy_multiplier = 1.5
	box.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = box
	multimesh.instance_count = LIMIT[2]
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0) # they are all over the city
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _me() -> int:
	return g.online.net.id if g.online.net.is_in() else -1


func _maker(key: String) -> int:
	return int(key.get_slice(":", 0))


## Break something into `n` bits worth `worth` together, and show it to the room.
## `more` can say what broke: {"car": number of the parked car} or {"wreck": 1}.
func burst(at: Vector3, v: Vector3, n: int, worth: int, more := {}) -> void:
	_count += 1
	var key := "%d:%d:%d" % [_me(), _count, randi() % 100000]
	var s := randi() % 1000000
	n = clampi(n, 1, MOST)
	_make(key, at, v, n, worth, s)
	if more.has("wreck"): # friends may grab what the player spilled a moment earlier
		for b in all:
			if b.key == key:
				b.wait = 1.6
	if g.online.net.is_in():
		var m := {"t": "burst", "k": key, "p": [at.x, at.y, at.z], "v": [v.x, v.y, v.z], "n": n, "c": worth, "s": s}
		m.merge(more)
		g.online.net.tell(m)


func _make(key: String, at: Vector3, v: Vector3, n: int, worth: int, s: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	for i in n:
		var b := Bit.new()
		b.key = key
		b.i = i
		b.worth = worth / n + int(i < worth % n)
		var a := rng.randf() * TAU
		b.pos = at + Vector3(cos(a) * 0.5, rng.randf_range(0.2, 0.9), sin(a) * 0.5)
		b.was = b.pos
		b.vel = v * rng.randf_range(0.25, 0.75) + Vector3(cos(a), 0, sin(a)) * rng.randf_range(1.5, 6.0) + Vector3.UP * rng.randf_range(4.0, 8.5)
		b.turn = rng.randf() * TAU
		all.append(b)
	var most: int = LIMIT[g.look.quality]
	if all.size() > most:
		all = all.slice(all.size() - most)


## One frame. `dt` follows the slow motion of the game, `real` does not.
func frame(dt: float, real: float) -> void:
	for id: Variant in _budget:
		_budget[id] = minf(8.0, _budget[id] + real)
	_row_t += real
	_left = minf(_left + dt, 0.2)
	while _left >= STEP:
		_left -= STEP
		for b in all:
			if not b.rest and not b.pull:
				_fly(b)
	_collect(dt, real)
	_post(real)
	_draw_all(dt)


func _fly(b: Bit) -> void:
	var map: WorldMap = g.world.map
	b.was = b.pos
	b.vel.y -= 16.0 * STEP
	var next := b.pos + b.vel * STEP
	for w in map.walls_near(next):
		if next.y < w.end.y and w.grow(0.1).has_point(next) and not w.has_point(b.pos):
			if b.pos.y < w.end.y:
				b.vel.x *= -0.4
				b.vel.z *= -0.4
				next.x = b.pos.x
				next.z = b.pos.z
			break
	b.pos = next
	var ground := maxf(map.floor_at(b.pos.x, b.pos.z, b.was.y + 0.4), WorldMap.SEA) + 0.2
	if b.pos.y <= ground:
		b.pos.y = ground
		b.vel = Vector3(b.vel.x * 0.62, absf(b.vel.y) * 0.45, b.vel.z * 0.62)
		if b.vel.y < 1.0:
			b.rest = true
			b.was = b.pos


func _collect(dt: float, real: float) -> void:
	var driving: bool = g.me == g.Me.DRIVE
	var can: bool = driving or g.me == g.Me.FOOT
	var to: Vector3 = g.body.pos if driving else g.pos + Vector3.UP * 0.9
	var near := {"robot": 7.0}.get(g.kind, 5.0) as float if driving else 3.4
	if driving and g.kind == "robot":
		to = g.body.pos + Vector3.UP * 1.5
	var quick: float = 15.0 + (g.body.vel.length() if driving else g.vel.length())
	var stay: Array[Bit] = []
	for b in all:
		b.age += dt
		b.turn += dt * 2.6
		if b.asked > 0.0:
			b.asked -= real
			if b.asked <= 0.0: # no answer: it lies in the street again
				b.pull = false
				b.wait = b.age + 1.0
				asked.erase("%s/%d" % [b.key, b.i])
			stay.append(b)
			continue
		if b.age > LIFE:
			continue
		if can and b.age > b.wait:
			var gap := b.pos.distance_to(to)
			b.pull = b.pull and gap < near * 2.5 or gap < near
			if b.pull:
				b.rest = false
				b.pos = b.pos.move_toward(to, quick * dt)
				b.was = b.pos
				if gap < 1.0 + quick * dt:
					if _take(b):
						continue
		else:
			b.pull = false
		stay.append(b)
	all = stay


## Returns true if it is ours at once, false if another phone has to decide.
func _take(b: Bit) -> bool:
	var maker := _maker(b.key)
	if maker == _me() or maker < 0 or not g.online.everyone.has(maker):
		_credit(b.worth)
		_announce(b.key, _me(), b.i)
		return true
	b.asked = 3.0
	asked["%s/%d" % [b.key, b.i]] = b.worth
	if not _wants.has(b.key):
		_wants[b.key] = []
	_wants[b.key].append(b.i)
	return false


func _credit(worth: int) -> void:
	_row = _row + 1 if _row_t < 0.9 else 0
	_row_t = 0.0
	g.sounds.play("bit", -7.0, pow(2.0, mini(_row, 14) / 12.0))
	collected.emit(worth)


func _announce(key: String, winner: int, i: int) -> void:
	if g.online.net.is_in():
		var id := "%s|%d" % [key, winner]
		if not _gots.has(id):
			_gots[id] = []
		_gots[id].append(i)


## Several bits share a message, so a whole street of them costs only a few.
func _post(real: float) -> void:
	_post_t += real
	if _post_t < 0.12 or not g.online.net.is_in():
		return
	_post_t = 0.0
	for key: String in _wants:
		g.online.net.tell({"t": "want", "k": key, "i": _wants[key]}, _maker(key))
	for id: String in _gots:
		g.online.net.tell({"t": "got", "k": id.get_slice("|", 0), "w": int(id.get_slice("|", 1)), "i": _gots[id]})
	_wants.clear()
	_gots.clear()


func _draw_all(_dt: float) -> void:
	var n := mini(all.size(), multimesh.instance_count)
	var shown := 0
	for k in n:
		var b := all[k]
		if b.asked > 0.0:
			continue
		var size := minf(1.0, b.age * 6.0) * clampf((LIFE - b.age) * 0.5, 0.0, 1.0)
		var at := b.was.lerp(b.pos, _left / STEP) if not b.rest else b.pos + Vector3.UP * (0.12 + 0.07 * sin(b.turn * 1.4))
		multimesh.set_instance_transform(shown, Transform3D(Basis.from_euler(Vector3(0.6, b.turn, 0.0)).scaled(Vector3.ONE * maxf(size, 0.01)), at))
		shown += 1
	multimesh.visible_instance_count = shown


func clear() -> void:
	all.clear()
	asked.clear()
	_wants.clear()
	_gots.clear()


# ================================================================ from other phones: trust nothing
func _whole(v: Variant, low: int, high: int) -> bool:
	return v is float and v >= low and v <= high and floorf(v) == v


func _list(v: Variant) -> Array:
	return v if v is Array and v.size() <= MOST and v.all(func(n: Variant) -> bool: return _whole(n, 0, MOST - 1)) else []


## Returns true if the message was a proper burst, so the wreck can be shown as well.
func hear(id: int, m: Dictionary) -> bool:
	var key: Variant = m.get("k")
	if not key is String or key.length() > 24 or key.split(":").size() != 3 or key.contains("|"):
		return false
	match m.t:
		"burst":
			var at: Variant = g.online._vector(m.get("p"))
			var v: Variant = g.online._vector(m.get("v"))
			var left: float = _budget.get(id, 8.0)
			if _maker(key) != id or at == null or v == null or v.length() > 80.0 or left < 1.0 \
					or not _whole(m.get("n"), 1, MOST) or not _whole(m.get("c"), 0, 100000) or not _whole(m.get("s"), 0, 1000000) \
					or all.any(func(b: Bit) -> bool: return b.key == key):
				return false
			_budget[id] = left - 1.0
			_make(key, at, v, int(m.n), int(m.c), int(m.s))
			return true
		"want":
			if _maker(key) != _me():
				return false
			for i: float in _list(m.get("i")):
				for b in all:
					if b.key == key and b.i == int(i):
						all.erase(b)
						_announce(key, id, b.i)
						break
		"got": # only the maker may say so, or anyone once the maker has left
			var maker := _maker(key)
			if maker != id and (maker == _me() or g.online.everyone.has(maker)) or not _whole(m.get("w"), -1, 15):
				return false
			for i: float in _list(m.get("i")):
				var name_ := "%s/%d" % [key, int(i)]
				if int(m.w) == _me() and asked.has(name_):
					_credit(asked[name_])
				asked.erase(name_)
				for b in all:
					if b.key == key and b.i == int(i):
						all.erase(b)
						break
	return false
