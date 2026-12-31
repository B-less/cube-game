class_name Shards
extends Node3D
## The enemies: broken pieces of the Core that guard the Breakfield. Red ones keep their
## distance and shoot, gold ones rush in and strike.
##
## In a room one phone thinks for all of them: the player in the field with the lowest
## number. The others see what it sends and tell it what they hit, so everybody fights the
## same Shards. If that player leaves, the next one carries on from what they last saw.
##
## Messages:  herd {s}          all of them: x, y, z, turn, health
##            nick {i, d}       to the thinking phone: "I hit number i"
##            fell {i, w, p}    number i broke, player w did it
##            zap {a, b, w, d}  one of them fired at player w. d is 0 for a miss

const COUNT := 10
const RUSHERS := 3 # the last ones in the list
const SIZE := 0.75
const SEES := 58.0
const REST := 14.0 # seconds until a broken one is replaced
const WORTH := 10 # bits

class Shard:
	var rush := false
	var most := 60.0
	var health := 0.0
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var turn := 0.0
	var home := Vector3.ZERO
	var rest := 0.0 # seconds until it is back
	var foe := -2 # who it is after; -2 nobody, -1 the player alone, 0 to 3 in a room
	var looked := 0.0
	var aim := Vector3.ZERO # lags behind its foe, so moving helps
	var wait := 2.0
	var left := 0 # shots left in this burst
	var side := 1.0
	var glow := 0.0
	var goal := Vector3.ZERO # where the thinking phone says it is
	var last := -2 # who hit it last

var g: Node
var combat: Combat
var all: Array[Shard] = []
var _look: Array[MeshInstance3D] = []
var _mats: Array[ShaderMaterial] = []
var _time := 0.0
var _send := 0.0
var _heard := 99.0 # seconds since the thinking phone last spoke
var _allow := {} # friend -> damage they may still do
var _bite := 60.0 # what Shards run by another phone may still do to us


func setup(p_combat: Combat) -> void:
	combat = p_combat
	g = combat.g
	var scene: Node = (load("res://assets/weapons/shard.glb") as PackedScene).instantiate()
	var mesh: Mesh = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	scene.free()
	var spots := Breakfield.shard_spots()
	for i in COUNT:
		var s := Shard.new()
		s.rush = i >= COUNT - RUSHERS
		s.most = 45.0 if s.rush else 60.0
		s.home = spots[(i * 5) % spots.size()]
		s.side = 1.0 if i % 2 == 0 else -1.0
		all.append(s)
		var m := MeshInstance3D.new()
		var mat := ShaderMaterial.new()
		mat.shader = Runner.SKIN
		mat.set_shader_parameter("own_trim", 1.0)
		m.mesh = mesh
		m.material_override = mat
		m.scale = Vector3.ONE * (0.86 if s.rush else 1.0)
		m.visible = false
		add_child(m)
		_look.append(m)
		_mats.append(mat)
	reset()


func reset() -> void:
	for s in all:
		s.health = s.most
		s.pos = s.home + Vector3.UP * 1.6
		s.goal = s.pos
		s.vel = Vector3.ZERO
		s.foe = -2
		s.wait = randf_range(1.5, 3.0)
		s.rest = 0.0


## True on the phone that thinks for the Shards.
func leading() -> bool:
	var me: int = g.online.net.id if g.online.net.is_in() else -1
	for id: int in g.online.everyone:
		if id < me and g.online.everyone[id].field:
			return false
	return true


func alive() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in all.size():
		if all[i].health > 0.0:
			out.append({"what": "shard", "id": i, "at": all[i].pos, "size": SIZE})
	return out


func frame(dt: float) -> void:
	_time += dt
	_heard += dt
	_bite = minf(60.0, _bite + 45.0 * dt)
	for id: int in _allow:
		_allow[id] = minf(170.0, _allow[id] + 130.0 * dt)
	if leading():
		var foes := combat.players()
		for i in all.size():
			_think(i, all[i], foes, dt)
		_send += dt
		if _send > 0.2 and g.online.net.is_in() and not g.online.everyone.is_empty():
			_send = 0.0
			var list := []
			for s in all:
				list.append([snappedf(s.pos.x, 0.1), snappedf(s.pos.y, 0.1), snappedf(s.pos.z, 0.1), snappedf(s.turn, 0.1), roundi(s.health)])
			g.online.net.post({"t": "herd", "s": list})
	else:
		for s in all:
			s.vel = (s.goal - s.pos) * 5.0
			s.pos = s.goal if s.pos.distance_to(s.goal) > 12.0 else s.pos.lerp(s.goal, 1.0 - exp(-7.0 * dt))
	for i in all.size():
		_show(i, all[i], dt)


func _think(i: int, s: Shard, foes: Array[Dictionary], dt: float) -> void:
	if s.health <= 0.0:
		s.rest -= dt
		if s.rest <= 0.0:
			var spots := Breakfield.shard_spots()
			spots.shuffle()
			for spot in spots: # never right beside somebody
				if foes.all(func(f: Dictionary) -> bool: return f.head.distance_to(spot) > 32.0):
					s.home = spot
					s.pos = spot + Vector3.UP * 1.6
					s.vel = Vector3.ZERO
					s.health = s.most
					s.foe = -2
					s.wait = 1.5
					break
			if s.rest <= 0.0 and s.health <= 0.0:
				s.rest = 1.0
		return
	s.looked -= dt
	if s.looked <= 0.0: # looking round is the expensive part, so they take turns
		s.looked = 0.35 + 0.02 * i
		var was := s.foe
		s.foe = -2
		var closest := SEES
		for f in foes:
			var d: float = f.head.distance_to(s.pos)
			if d < closest and not combat.blocked(s.pos, f.head):
				closest = d
				s.foe = f.id
		if s.foe != was and s.foe != -2:
			s.wait = maxf(s.wait, 0.9) # it has to notice first
			s.aim = Vector3.INF
	var foe := {}
	for f in foes:
		if f.id == s.foe:
			foe = f
	var want := Vector3.ZERO
	if foe.is_empty():
		if i % 2 == 0: # these go looking for somebody
			var close := 110.0
			for f in foes:
				var d: float = f.head.distance_to(s.home)
				if d < close and d > 14.0:
					close = d
					s.home = s.home.move_toward(Vector3(f.head.x, s.home.y, f.head.z), 3.2 * dt)
		var back := s.home + Vector3(sin(_time * 0.4 + i) * 5.0, 0, cos(_time * 0.33 + i * 2) * 5.0) - s.pos
		want = Vector3(back.x, 0, back.z).limit_length(3.8)
		s.left = 0
		if want.length() > 0.4:
			s.turn = lerp_angle(s.turn, atan2(want.x, want.z), 1.0 - exp(-3.0 * dt))
	else:
		var to: Vector3 = foe.head - s.pos
		var flat := Vector3(to.x, 0, to.z)
		var gap := flat.length()
		var ahead := flat.normalized()
		var across := Vector3(ahead.z, 0, -ahead.x) * s.side
		s.turn = lerp_angle(s.turn, atan2(to.x, to.z), 1.0 - exp(-8.0 * dt))
		if s.rush:
			want = ahead * (7.6 if gap > 1.7 else 0.0) + across * sin(_time * 2.2 + i) * 2.4
		else:
			want = ahead * clampf(gap - 17.0, -3.4, 3.4) + across * 2.6
			if fmod(_time + i * 1.7, 5.0) < dt:
				s.side = -s.side
		_attack(s, foe, to.length(), dt)
	s.vel = s.vel.lerp(want, 1.0 - exp(-3.5 * dt))
	_glide(s, dt)


func _attack(s: Shard, foe: Dictionary, gap: float, dt: float) -> void:
	var chest: Vector3 = foe.head + Vector3.DOWN * 0.45
	s.aim = chest if not s.aim.is_finite() else s.aim.lerp(chest, 1.0 - exp(-4.5 * dt))
	s.wait -= dt
	s.glow = clampf(1.0 - s.wait / 0.55, 0.0, 1.0) # it lights up before it attacks
	if s.wait > 0.0:
		return
	if s.rush:
		s.wait = 0.3
		if gap < 2.5:
			s.wait = 1.25
			_zap(s.pos, foe.head, foe.id, 13.0)
		return
	if s.left <= 0:
		s.left = 3
	s.left -= 1
	s.wait = 0.2 if s.left > 0 else randf_range(1.7, 2.7)
	var from := s.pos + Basis(Vector3.UP, s.turn) * Vector3(0.27 * s.side, -0.05, 0.6)
	var way := Weapons.scatter(from.direction_to(s.aim), deg_to_rad(1.5))
	var hit := combat.trace(from, way, 80.0, false)
	var close := Geometry3D.get_closest_point_to_segment(chest, from, hit.at)
	var hits: bool = close.distance_to(chest) < foe.size
	_zap(from, close if hits else hit.at, foe.id, 7.0 if hits else 0.0)


func _zap(from: Vector3, to: Vector3, who: int, d: float) -> void:
	combat.shot_at(from, to, who, d)
	if g.online.net.is_in():
		g.online.net.post({"t": "zap", "a": _flat(from), "b": _flat(to), "w": who, "d": d})


func _flat(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


## They hover over low cover and slide round what is tall.
func _glide(s: Shard, dt: float) -> void:
	var map: WorldMap = g.world.map
	var next := s.pos + Vector3(s.vel.x, 0, s.vel.z) * dt
	for other in all:
		var off := next - other.pos
		if other != s and other.health > 0.0 and off.length() < 2.4 and off.length() > 0.01:
			next += Vector3(off.x, 0, off.z).normalized() * (2.4 - off.length()) * minf(1.0, dt * 4.0)
	var lift := Breakfield.ground(next.x, next.z)
	for w in map.walls_near(next):
		var c := Vector3(clampf(next.x, w.position.x, w.end.x), 0, clampf(next.z, w.position.z, w.end.z))
		var out := Vector3(next.x - c.x, 0, next.z - c.z)
		if out.length() > 1.1:
			continue
		if w.end.y < lift + 3.2:
			lift = maxf(lift, w.end.y)
		elif out.length() > 0.01:
			next += out.normalized() * (1.1 - out.length())
		else:
			next = s.pos
			s.vel = -s.vel
			s.side = -s.side
	var rim := Vector2(next.x - 900.0, next.z).length()
	if rim > 168.0 and rim > Vector2(s.pos.x - 900.0, s.pos.z).length(): # never out over the sea, but always back
		next = s.pos
		s.vel = Vector3(900.0 - s.pos.x, 0, -s.pos.z).limit_length(3.0)
	next.y = lerpf(s.pos.y, lift + 1.55 + 0.12 * sin(_time * 2.0 + s.home.x), 1.0 - exp(-6.0 * dt))
	s.pos = next


func _show(i: int, s: Shard, dt: float) -> void:
	var m := _look[i]
	m.visible = s.health > 0.0 and s.pos.distance_to(g.cam.position) < 170.0
	if not m.visible:
		return
	m.position = s.pos
	var local := Basis(Vector3.UP, -s.turn) * s.vel
	m.rotation = Vector3(clampf(local.z * 0.05, -0.3, 0.3), s.turn, clampf(-local.x * 0.05, -0.3, 0.3) + 0.05 * sin(_time * 1.7 + i))
	s.glow = move_toward(s.glow, 0.0, dt * 0.4)
	var c := Color(2.0, 0.75, 0.03) if s.rush else Color(2.0, 0.10, 0.04)
	_mats[i].set_shader_parameter("trim", c.lerp(Color(2.4, 1.9, 1.3), s.glow * 0.8))


# ================================================================ being hit
## The nearest one a shot from `from` along `way` meets: [distance, number], or [far, -1].
func ray(from: Vector3, way: Vector3, far: float) -> Array:
	var best := [far, -1]
	for i in all.size():
		if all[i].health > 0.0:
			var d := Combat.ball(from, way, all[i].pos, SIZE)
			if d >= 0.0 and d < best[0]:
				best = [d, i]
	return best


## Somebody on this phone hit one.
func strike(i: int, d: float) -> void:
	var me: int = g.online.net.id if g.online.net.is_in() else -1
	if leading():
		_lose(i, d, me)
	else:
		g.online.net.post({"t": "nick", "i": i, "d": snappedf(d, 0.1)}, _leader())
		combat.fight.landed(all[i].pos, d, false)


func _leader() -> int:
	var low := 99
	for id: int in g.online.everyone:
		if g.online.everyone[id].field:
			low = mini(low, id)
	return low


func _lose(i: int, d: float, who: int) -> void:
	var s := all[i]
	if s.health <= 0.0:
		return
	s.health -= d
	s.foe = who if s.foe == -2 else s.foe
	s.looked = maxf(s.looked, 0.3)
	var mine: bool = who == (g.online.net.id if g.online.net.is_in() else -1)
	if mine:
		combat.fight.landed(s.pos, d, s.health <= 0.0)
	if s.health <= 0.0:
		s.rest = REST
		_pop(s)
		g.bits.burst(s.pos, s.vel * 0.5, WORTH, WORTH)
		if g.online.net.is_in():
			g.online.net.post({"t": "fell", "i": i, "w": who})


func _pop(s: Shard) -> void:
	s.health = 0.0
	for k in 3:
		g._spark(s.pos + Vector3(randf_range(-0.4, 0.4), randf_range(-0.3, 0.4), randf_range(-0.4, 0.4)), 0.7)
	g.sounds.play("shard", -4.0 - clampf(s.pos.distance_to(g.cam.position) * 0.3, 0.0, 30.0), randf_range(0.9, 1.1))


# ================================================================ from other phones: trust nothing
func hear(id: int, m: Dictionary) -> void:
	match m.t:
		"herd":
			if id != _leader() or leading() or not m.get("s") is Array or m.s.size() != all.size():
				return
			for i in all.size():
				var v: Variant = m.s[i]
				if not v is Array or v.size() != 5 or not v.all(func(n: Variant) -> bool: return n is float and is_finite(n) and absf(n) < 3000.0):
					return
				var s := all[i]
				s.goal = Vector3(v[0], v[1], v[2])
				s.turn = v[3]
				if s.health <= 0.0 and v[4] > 0.0:
					s.pos = s.goal
				s.health = clampf(v[4], 0.0, s.most)
				s.rest = 3.0 # in case we have to take over
				s.home = s.goal + Vector3.DOWN * 1.6
			_heard = 0.0
		"nick":
			var i: Variant = m.get("i")
			var d: Variant = m.get("d")
			var left: float = _allow.get(id, 170.0)
			if not leading() or not i is float or not d is float or i < 0 or i >= all.size() or not is_finite(d) or d <= 0.0 or d > 100.0 or d > left or not g.online.everyone[id].field:
				return
			_allow[id] = left - d
			_lose(int(i), d, id)
		"fell":
			var i: Variant = m.get("i")
			if id != _leader() or leading() or not i is float or i < 0 or i >= all.size():
				return
			var s := all[int(i)]
			if s.health > 0.0:
				_pop(s)
			if m.get("w") == float(g.online.net.id):
				combat.fight.landed(s.pos, 0.0, true)
		"zap":
			var a: Variant = g.online._vector(m.get("a"))
			var b: Variant = g.online._vector(m.get("b"))
			var d: Variant = m.get("d")
			if id != _leader() or leading() or a == null or b == null or not d is float or not m.get("w") is float:
				return
			var bite := clampf(d, 0.0, minf(13.0, _bite)) if is_finite(d) else 0.0
			if int(m.w) == g.online.net.id:
				_bite -= bite
			combat.shot_at(a, b, int(m.w), bite)
