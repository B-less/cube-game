class_name Duel
extends Node
## Fighting friends in the same room. The phone that shoots decides what was hit, because
## only it knows what its player saw. The phone that is hit checks that it was possible,
## and is the only one that ever takes health away from its own player.
##
## Players of other rooms on a shared map are always enemies here. The rule is only for friends.
##
## Messages:  vit {h, s, o, w, f}  health, shield, out, weapon, in the field
##            pew {w, a, b}        a shot, for eyes and ears only
##            hit {w, d}           to the one who was hit
##            down {w}             "I burst", and who did it (-1: a Shard)
##            rule {on}            friends can hurt each other: on or off, for the whole room

var g: Node
var combat: Combat
var on := true # may friends hurt each other? Starts as no in an open room
var _t := 0.0
var _said := []
var _quiet := 9.0
var _pew := 0.0
var _allow := {} # friend -> damage they may still do to us
var _by := -1 # who hit us last


func setup(p_combat: Combat) -> void:
	combat = p_combat
	g = combat.g
	g.online.net.joined.connect(func() -> void:
		on = not g.online.net.open # on a shared map the rooms fight each other, not themselves
		_said = []
		_allow.clear())
	g.online.net.came.connect(func(_id: int) -> void:
		_said = [] # they need to hear it all
		if g.online.friends.has(_id) and g.online.names().all(func(id: int) -> bool: return id > g.online.net.id or id == _id):
			g.online.net.tell({"t": "rule", "on": on}, _id))


## Runs everywhere, so that friends in the city know who is in the field.
func frame(dt: float) -> void:
	_pew = maxf(0.0, _pew - dt)
	_quiet += dt
	_t += dt
	for id: int in _allow:
		_allow[id] = minf(170.0, _allow[id] + 110.0 * dt)
	if _t < 0.25 or not g.online.net.is_in() or g.online.everyone.is_empty():
		return
	_t = 0.0
	var f := combat.fight
	var now := [roundi(f.health), roundi(f.shield), f.out > 0.0, f.weapon, f.on]
	if now != _said or (f.on and _quiet > 4.0):
		_said = now
		_quiet = 0.0
		g.online.net.post({"t": "vit", "h": now[0], "s": now[1], "o": now[2], "w": now[3], "f": now[4]})


func set_rule(value: bool) -> void:
	on = value
	if g.online.net.is_in():
		g.online.net.tell_team({"t": "rule", "on": on})


func shot(a: Vector3, b: Vector3, id: String) -> void:
	if _pew > 0.0 or not g.online.net.is_in() or g.online.everyone.is_empty():
		return
	_pew = 0.1
	g.online.net.post({"t": "pew", "w": id, "a": [snappedf(a.x, 0.01), snappedf(a.y, 0.01), snappedf(a.z, 0.01)], "b": [snappedf(b.x, 0.01), snappedf(b.y, 0.01), snappedf(b.z, 0.01)]})


func _can(f: Friend) -> bool:
	return (on or not f.mate) and f.field and not f.out and f.heard < 2.0


func alive() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: int in g.online.everyone:
		var f: Friend = g.online.everyone[id]
		if _can(f) and f.me != 3:
			out.append({"what": "friend", "id": id, "at": _middle(f), "size": _size(f)})
	return out


func _middle(f: Friend) -> Vector3:
	if f.me == 2:
		return f.pos + Vector3.UP * (3.2 if f.kind == "robot" else 0.2)
	return f.feet + Vector3.UP * 1.0


func _size(f: Friend) -> float:
	return (2.6 if f.kind == "robot" else 1.9) if f.me == 2 else 0.55


func ray(from: Vector3, way: Vector3, far: float) -> Array:
	var best := [far, -1]
	for t in alive():
		var f: Friend = g.online.everyone[t.id]
		var spots := [t.at] if f.me == 2 else [f.feet + Vector3.UP * 0.5, f.feet + Vector3.UP * 1.05, f.feet + Vector3.UP * 1.6]
		for at: Vector3 in spots:
			var d := Combat.ball(from, way, at, t.size if f.me == 2 else 0.42)
			if d >= 0.0 and d < best[0]:
				best = [d, t.id]
	return best


func strike(id: int, d: float, weapon: String) -> void:
	g.online.net.post({"t": "hit", "w": weapon, "d": snappedf(d, 0.1)}, id)
	combat.fight.landed(_middle(g.online.everyone[id]), d, false)


## Our own player burst.
func fell() -> void:
	if g.online.net.is_in():
		g.online.net.post({"t": "down", "w": _by})
	_by = -1


func by(id: int) -> void:
	_by = id


# ================================================================ from other phones: trust nothing
func hear(id: int, m: Dictionary) -> void:
	var f: Friend = g.online.everyone[id]
	match m.t:
		"vit":
			if not m.get("h") is float or not m.get("s") is float or not m.get("o") is bool or not m.get("f") is bool or not Weapons.SPECS.has(m.get("w")):
				return
			if m.o and not f.out and f.field:
				for i in 3:
					g._spark(f.feet + Vector3.UP * (0.4 + 0.5 * i), 0.7)
				g.sounds.play("burst", -4.0 - clampf(f.feet.distance_to(g.cam.position) * 0.3, 0.0, 30.0))
			f.health = clampf(m.h, 0.0, Fight.HEALTH)
			f.out = m.o
			f.field = m.f
			f.weapon = m.w
		"pew":
			var a: Variant = g.online._vector(m.get("a"))
			var b: Variant = g.online._vector(m.get("b"))
			if a == null or b == null or not Weapons.SPECS.has(m.get("w")) or not combat.fight.on or a.distance_to(b) > 500.0:
				return
			combat.fight.incoming(a, b, m.w, "friend", g.battle.eye)
			var loud := -9.0 - clampf(a.distance_to(g.cam.position) * 0.22, 0.0, 30.0)
			g.sounds.play("slam" if m.w == "breaker" else "shot_" + m.w, loud)
			f.runner.play("swing" if m.w == "breaker" else "fire")
		"hit":
			var d: Variant = m.get("d")
			if not _can(f) or not combat.fight.on or not Weapons.SPECS.has(m.get("w")) or not d is float or not is_finite(d) or d <= 0.0:
				return
			var spec: Dictionary = Weapons.SPECS[m.w]
			var most: float = spec.damage * maxi(1, spec.pellets) * 1.3
			var left: float = _allow.get(id, 170.0)
			var from: Vector3 = f.pos if f.me == 2 else f.feet + Vector3.UP * 1.5
			if d > most or d > left or from.distance_to(g.battle.eye) > spec.far + 14.0:
				return
			_allow[id] = left - d
			_by = id
			combat.hurt(d, from, "friend")
		"down":
			var w: Variant = m.get("w")
			if not w is float or not f.field:
				return
			if int(w) == g.online.net.id:
				combat.fight.landed(f.feet, 0.0, true)
				g.hud.say("You broke " + f.called(), "", 1.8)
				g.battle.screen.note("You broke " + f.called())
			elif combat.fight.on:
				g.battle.screen.note("%s is out" % f.called())
		"rule":
			if m.get("on") is bool and m.on != on:
				on = m.on
				var text := "Friends can hurt each other" if on else "Friends are a team"
				g.hud.say(text, "In the Breakfield", 2.4)
				g.battle.screen.note(text)
