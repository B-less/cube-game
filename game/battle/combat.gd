class_name Combat
extends Node3D
## Joins the parts of a fight: Weapons, Shards and Duel. It knows what a shot can hit and
## what happens to the player and their vehicle. GPT's BattleView shows all of it.

const HULL := {"car": 130.0, "bike": 80.0, "glider": 80.0, "robot": 260.0}

var g: Node
var fight: Fight
var weapons := Weapons.new()
var shards := Shards.new()
var duel := Duel.new()
var hull := 130.0 # what the thrown vehicle can still take
var _ram := {} # shard -> seconds until it can be rammed again


func setup(game: Node) -> void:
	g = game
	fight = g.battle.fight
	for n: Node in [weapons, shards, duel]:
		add_child(n)
	weapons.setup(self)
	shards.setup(self)
	duel.setup(self)
	fight.burst.connect(_burst)
	visible = false


## Every frame, right after BattleView.
func frame(dt: float) -> void:
	duel.frame(dt)
	g.runner.hold(fight.weapon if fight.on and g.me == g.Me.FOOT and g.it == g.It.POCKET and fight.standing() else "")
	for id: int in g.online.everyone:
		var f: Friend = g.online.everyone[id]
		f.runner.hold(f.weapon if f.field and f.me == 0 and f.it == Friend.IT.POCKET else "")
	if not fight.on:
		if visible:
			visible = false
			weapons.reset()
			shards.reset()
		return
	visible = true
	if g.it == g.It.POCKET:
		hull = HULL.get(g.kind, 100.0)
	shards.frame(dt)
	weapons.frame(dt)
	_ram_step(dt)
	_contacts()


# ================================================================ what a shot meets
## Distance from `from` along `way` to a ball, or -1.
static func ball(from: Vector3, way: Vector3, at: Vector3, r: float) -> float:
	var to := at - from
	var along := to.dot(way)
	var off := to.length_squared() - along * along
	if off > r * r or along < 0.0:
		return -1.0
	return maxf(0.0, along - sqrt(r * r - off))


## The first wall or ground on the way, as a distance. `far` if there is none.
func wall(from: Vector3, way: Vector3, far: float) -> float:
	var map: WorldMap = g.world.map
	var best := far
	var seen := {}
	var t := 0.0
	while t <= best + 8.0: # walls are listed for squares of 16 m, 7 m over the edge
		var p := from + way * minf(t, far)
		var key := map._cell(p.x, p.z)
		if not seen.has(key):
			seen[key] = true
			for w in map.walls_near(p):
				var hit: Variant = w.intersects_segment(from, from + way * far)
				if hit != null:
					best = minf(best, from.distance_to(hit))
		t += 6.0
	# above the highest hill there is nothing left to hit
	t = 0.0
	var step := 0.7
	while t < best:
		t = minf(t + step, best)
		var p := from + way * t
		if p.y > 18.0 and way.y >= 0.0:
			break
		var high := p.y - Breakfield.ground(p.x, p.z)
		if high < 0.0:
			for i in 5: # closer to where it went in
				step *= 0.5
				p = from + way * t
				t += -step if p.y < Breakfield.ground(p.x, p.z) else step
			return clampf(t, 0.0, best)
		step = clampf(high * 0.5, 0.7, 6.0)
	return best


func blocked(from: Vector3, to: Vector3) -> bool:
	var far := from.distance_to(to)
	return far > 0.1 and wall(from, from.direction_to(to), far) < far - 0.3


## {at, solid, what, id}. what is "shard", "friend" or "".
func trace(from: Vector3, way: Vector3, far: float, living: bool) -> Dictionary:
	var end := wall(from, way, far)
	var out := {"at": from + way * end, "solid": end < far, "what": "", "id": -1}
	if living:
		var a := shards.ray(from, way, end)
		var b := duel.ray(from, way, a[0])
		if b[1] >= 0:
			out = {"at": from + way * b[0], "solid": false, "what": "friend", "id": b[1]}
		elif a[1] >= 0:
			out = {"at": from + way * a[0], "solid": false, "what": "shard", "id": a[1]}
	return out


func targets() -> Array[Dictionary]:
	return shards.alive() + duel.alive()


func strike(what: String, id: int, d: float, at: Vector3, weapon: String) -> void:
	g._spark(at, 0.3)
	if what == "shard":
		shards.strike(id, d)
	elif g.online.everyone.has(id):
		duel.strike(id, d, weapon)


# ================================================================ the player
## Everyone a Shard can go for: {id, head, size}.
func players() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if fight.standing() and g.me != g.Me.RIDE and fight.safe <= 0.0:
		var driving: bool = g.me == g.Me.DRIVE
		out.append({"id": g.online.net.id if g.online.net.is_in() else -1, "size": 1.7 if driving else 0.5,
			"head": g.body.pos + Vector3.UP * (3.0 if g.kind == "robot" else 0.8) if driving else g.pos + Vector3.UP * 1.62})
	for id: int in g.online.everyone:
		var f: Friend = g.online.everyone[id]
		if f.field and not f.out and f.me != 3 and f.heard < 2.0:
			out.append({"id": id, "size": 1.7 if f.me == 2 else 0.5,
				"head": f.pos + Vector3.UP * (3.0 if f.kind == "robot" else 0.8) if f.me == 2 else f.feet + Vector3.UP * 1.62})
	return out


## A Shard fired. Everyone sees it, only the one it was meant for is hurt.
func shot_at(from: Vector3, to: Vector3, who: int, d: float) -> void:
	if not fight.on:
		return
	var me: bool = who == (g.online.net.id if g.online.net.is_in() else -1)
	fight.incoming(from, to, "snap", "shard", g.battle.eye)
	g.sounds.play("shot_shard", -10.0 - clampf(from.distance_to(g.cam.position) * 0.25, 0.0, 30.0), randf_range(0.92, 1.08))
	if me and d > 0.0:
		duel.by(-1)
		hurt(d, from, "shard")


func hurt(d: float, from: Vector3, by: String) -> void:
	if not fight.standing() or fight.safe > 0.0:
		return
	if g.me == g.Me.DRIVE and g.it == g.It.DRIVE:
		hull -= d
		g.battle.screen.hurt(d, from, false)
		g.shake = maxf(g.shake, 0.0 if g.battle.reduced() else 0.18)
		g.sounds.play("hurt", -8.0, 0.7)
		if hull <= 0.0:
			if g.kind == "robot": # too heavy to fly apart
				g.hud.say("The robot is broken", "It folded itself", 2.0)
				g.fold()
			else:
				g._crash(g.body.vel)
		return
	if g.me != g.Me.FOOT:
		return
	if fight.damage(d, from, by) > 0.0:
		g.sounds.play("hurt", -7.0, randf_range(0.95, 1.05))
		Input.vibrate_handheld(18)


func _burst(_by: String) -> void:
	var spill: int = g.parts.carried / 2
	g.parts.carried -= spill
	g._unsaved = maxf(g._unsaved, 0.01)
	var at: Vector3 = g.pos + Vector3.UP
	if spill > 0:
		g.bits.burst(at, Vector3.ZERO, mini(spill, Bits.MOST), spill, {"wreck": 0})
	for i in 4:
		g._spark(at + Vector3.UP * (0.4 * i - 0.6), 0.8)
	g.sounds.play("burst")
	Input.vibrate_handheld(110)
	duel.fell()


## Back at the start that is furthest from trouble.
func safest() -> Vector3:
	var best := Vector3.ZERO
	var most := -1.0
	var near := targets()
	for spot in Breakfield.starts():
		var gap := 60.0
		for t in near:
			gap = minf(gap, spot.distance_to(t.at))
		gap += randf() * 8.0
		if gap > most:
			most = gap
			best = spot
	return best


## Driving into a Shard hurts it more than the car. The robot simply walks through them.
func _ram_step(dt: float) -> void:
	for i: int in _ram.keys():
		_ram[i] -= dt
		if _ram[i] <= 0.0:
			_ram.erase(i)
	if g.me != g.Me.DRIVE or g.it != g.It.DRIVE:
		return
	var big: bool = g.kind == "robot"
	if g.body.vel.length() < (1.0 if big else 8.0):
		return
	for t in shards.alive():
		var to: Vector3 = t.at - g.body.pos
		if not _ram.has(t.id) and absf(to.y) < (6.0 if big else 2.4) and Vector2(to.x, to.z).length() < (3.6 if big else 2.9):
			_ram[t.id] = 0.8
			strike("shard", t.id, 100.0, t.at, "")
			g.sounds.play("crash", -5.0, 1.2)
			if not big:
				g.body.vel *= 0.9


## What GPT's radar and health bars show.
func _contacts() -> void:
	var list: Array[Dictionary] = []
	for i in shards.all.size():
		var s := shards.all[i]
		if s.health > 0.0:
			list.append({"at": s.pos + Vector3.DOWN * 1.4, "health": s.health, "max": s.most, "seen": s.foe != -2 or s.pos.distance_to(g.battle.eye) < 26.0})
	for t in duel.alive():
		var f: Friend = g.online.everyone[t.id]
		list.append({"at": f.feet if f.me != 2 else f.pos, "health": f.health, "max": Fight.HEALTH, "seen": f.feet.distance_to(g.battle.eye) < 40.0, "name": f.called(), "id": t.id})
	g.battle.contacts = list
