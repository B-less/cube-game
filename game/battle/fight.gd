class_name Fight
extends RefCounted
## One player's fight in the Breakfield: health, shield, power-ups, skills and what is
## coming at them. This is where the rules and the screens meet.
##
##   Claude: weapons, hits, enemies and other players call damage(), incoming(), landed().
##   GPT:    the place, the views and the bars listen to the signals and read the values.
##
## Nothing here draws, and nothing here knows about the city. All times are real seconds.
## To try a screen before the weapons exist, call demo() every frame.

signal hurt(amount: float, from: Vector3, shield_broke: bool) # `from` is where it came from, in the world
signal burst(by: String) # health ran out: the player breaks into bits
signal back # standing again
signal shot(from: Vector3, to: Vector3, weapon: String, by: String) # any shot worth drawing
signal close_call(from: Vector3, to: Vector3, gap: float) # it missed the player's head by `gap` metres
signal landed_hit(at: Vector3, amount: float, last: bool) # the player hit someone; last: that broke them
signal powered(id: String, seconds: float)
signal used(id: String) # a skill

const HEALTH := 100.0
const SHIELD := 50.0
const SHIELD_WAIT := 5.0 # seconds without being hit before the shield returns
const SHIELD_RATE := 18.0 # per second
const AWAY := 5.0 # seconds until a broken player is back
const CLOSE := 2.5 # metres

## Lies in the field, works at once. `heal` and `shield` are added; `damage`, `speed` and
## `rate` (how fast a weapon fires) multiply for `seconds`.
var powers := {
	"patch": {"name": "Patch", "heal": 40.0},
}
## Pressed by the player, then it needs `wait` seconds. `heal`, `shield` and the multipliers
## work as above. Anything else a skill does is up to whoever hears `used`.
var skills := {
	"surge": {"name": "Surge", "wait": 14.0, "seconds": 3.0, "speed": 1.6},
}

var on := false # inside the Breakfield, where weapons work
var health := HEALTH
var shield := SHIELD
var out := 0.0 # seconds until the player is back, 0 while standing
var safe := 0.0 # seconds nobody can hurt the player, after coming back
var active := {} # id of a power-up or skill -> seconds left
var waiting := {} # id of a skill -> seconds until it can be used again
var weapon := "snap" # snap, scatter, needle or breaker
var charge := 1.0 # 0 to 1: how ready the weapon is to fire again
var broken := 0 # how many this player has broken
var _calm := 0.0
var _demo_t := 0.0


func enter() -> void:
	on = true
	_whole()


func leave() -> void:
	on = false
	_whole()


func _whole() -> void:
	health = HEALTH
	shield = SHIELD
	out = 0.0
	_calm = SHIELD_WAIT
	active.clear()
	waiting.clear()


func standing() -> bool:
	return on and out <= 0.0


## Returns what was really taken away.
func damage(amount: float, from: Vector3, by := "") -> float:
	if not standing() or safe > 0.0 or not is_finite(amount) or amount <= 0.0 or not from.is_finite():
		return 0.0
	_calm = 0.0
	var had := shield
	var by_shield := minf(shield, amount)
	shield -= by_shield
	var by_health := minf(health, amount - by_shield)
	health -= by_health
	hurt.emit(by_shield + by_health, from, had > 0.0 and shield <= 0.0)
	if health <= 0.0:
		out = AWAY
		active.clear()
		burst.emit(by)
	return by_shield + by_health


## A shot flew from `from` to `to`. `head` is where the player looks from.
func incoming(from: Vector3, to: Vector3, with: String, by: String, head: Vector3) -> void:
	shot.emit(from, to, with, by)
	if standing() and from.distance_to(to) > 0.01:
		var gap := Geometry3D.get_closest_point_to_segment(head, from, to).distance_to(head)
		if gap < CLOSE and from.distance_to(head) > CLOSE:
			close_call.emit(from, to, gap)


func landed(at: Vector3, amount: float, last: bool) -> void:
	broken += int(last)
	landed_hit.emit(at, amount, last)


func take(id: String) -> bool:
	if not standing() or not powers.has(id):
		return false
	_apply(id, powers[id])
	powered.emit(id, powers[id].get("seconds", 0.0))
	return true


func use(id: String) -> bool:
	if not standing() or not skills.has(id) or waiting.has(id):
		return false
	waiting[id] = skills[id].wait
	_apply(id, skills[id])
	used.emit(id)
	return true


func _apply(id: String, what: Dictionary) -> void:
	health = minf(HEALTH, health + what.get("heal", 0.0))
	shield = minf(SHIELD, shield + what.get("shield", 0.0))
	if what.has("seconds"):
		active[id] = what.seconds


## damage, speed or rate: everything that is active, multiplied together.
func boost(kind: String) -> float:
	var all := 1.0
	for id: String in active:
		var what: Dictionary = powers.get(id, skills.get(id, {}))
		all *= what.get(kind, 1.0)
	return all


func frame(dt: float) -> void:
	if not on:
		return
	if out > 0.0:
		out -= dt
		if out <= 0.0:
			_whole()
			safe = 2.0
			back.emit()
		return
	safe = maxf(0.0, safe - dt)
	for list: Dictionary in [active, waiting]:
		for id: String in list.keys():
			list[id] -= dt
			if list[id] <= 0.0:
				list.erase(id)
	_calm += dt
	if _calm > SHIELD_WAIT:
		shield = minf(SHIELD, shield + SHIELD_RATE * dt)


## A pretend battle round the player, to build and test screens with.
func demo(dt: float, head: Vector3) -> void:
	if not on:
		enter()
	frame(dt)
	_demo_t += dt
	if _demo_t < 0.7:
		return
	_demo_t = 0.0
	var a := randf() * TAU
	var from := head + Vector3(sin(a), randf_range(-0.05, 0.4), cos(a)) * randf_range(12.0, 60.0)
	var hits := randf() < 0.45
	var miss := Vector3.ZERO if hits else Vector3(randf_range(-2, 2), randf_range(-0.5, 1.5), randf_range(-2, 2))
	incoming(from, head + miss + (head - from).normalized() * (0.0 if hits else 20.0), ["snap", "scatter", "needle"].pick_random(), "shard", head)
	if hits:
		damage(randf_range(6.0, 22.0), from, "shard")
	if randf() < 0.3:
		landed(from, 25.0, randf() < 0.3)
