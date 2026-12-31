class_name Online
extends Node
## Playing together. Every phone runs its own player; this shows the friends in the
## room and handles what they do to each other: catch a cube, ride along, share a bridge.
##
## Messages between players, all sent with `net.tell()`:
##   look {fit, n}       the parts they wear. n, their name, only goes to the own room
##   lay {a, b}, unlay   their bridge
##   take {k}            "may I have the vehicle you threw?", to its owner
##   give {k, p, r, v, f, air}   the owner's yes. Without it nothing happens.
##   say {x}             a typed line, see game/ui/chat.gd
##   burst, want, got    bits in the street, see game/bits.gd
##   herd, nick, fell, zap    Shards, see game/battle/shards.gd
##   vit, pew, hit, down, rule    fighting, see game/battle/duel.gd
##   sign {i}           index into Hud.SIGNS
##   chorus             a throw towards the centre of the Core deck
##   link, sky          crossing seen by a partner, never an instruction to grant a part
## New kinds of message are welcome: handle them in `_told()`, and never trust the values.

const BEAT := 0.1 # seconds between positions

var g: Node
var chat: Chat
var net := Net.new()
var together := preload("res://game/online/together.gd").new()
var friends := {} # id -> Friend: the player's own room
var everyone := {} # id -> Friend: also the players of other rooms on a shared map
var ride := -1 # whose vehicle the player sits in
var offer := {} # what the big button would do now: act, id, text
var _beat := 0.0
var _still := 0.0
var _last := PackedByteArray()
var _asked := 0.0
var _bridge_sent := false


func setup(game: Node) -> void:
	g = game
	together.setup(g)
	process_mode = PROCESS_MODE_ALWAYS
	add_child(net)
	net.joined.connect(_joined)
	net.came.connect(func(id: int) -> void:
		_add(id)
		_introduce(id)
		(everyone[id] as Friend).greet = friends.has(id))
	net.left.connect(func(id: int) -> void:
		var who := name_of(id)
		var mate := friends.has(id)
		_remove(id)
		if mate:
			g.hud.say(who + " left", "", 2.0))
	net.moved.connect(func(id: int, b: PackedByteArray) -> void:
		if everyone.has(id):
			(everyone[id] as Friend).hear(b))
	net.told.connect(_told)
	net.ended.connect(func() -> void:
		_clear()
		g.hud.say("Lost the room", "Check your internet, then join again", 4.0))
	g.parts.changed.connect(_introduce.bind(-1))


func names() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(friends.keys())
	ids.sort()
	return ids


func name_of(id: int) -> String:
	if id == net.id and g.parts.player != "":
		return g.parts.player
	return (everyone[id] as Friend).called() if everyone.has(id) else Friend.NAMES[id % Net.SEATS]


func leave() -> void:
	hop_off()
	net.leave()
	_clear()


func _clear() -> void:
	hop_off()
	for id: int in everyone.keys():
		_remove(id)


func _joined() -> void:
	_clear()
	for id in net.here:
		_add(id)
	_introduce(-1)
	_beat = 0.0
	_last.clear()


func _add(id: int) -> void:
	if everyone.has(id):
		return
	var mate := Net.together(id, net.id)
	var f := Friend.new(id, mate)
	everyone[id] = f
	if mate:
		friends[id] = f
		together.room_changed()
	g.add_child(f)


func _remove(id: int) -> void:
	if not everyone.has(id):
		return
	if ride == id:
		hop_off()
	(everyone[id] as Friend).queue_free()
	everyone.erase(id)
	if friends.has(id):
		friends.erase(id)
		together.room_changed()
	_decks()


## Tells what cannot be seen from positions alone: worn parts and a bridge that is out.
func _introduce(to: int) -> void:
	if not net.is_in():
		return
	var fit := {}
	for slot: String in Parts.SLOTS:
		fit[slot] = g.parts.fitted(slot)
	net.tell({"t": "look", "fit": fit}, to)
	if to < 0:
		net.tell_team({"t": "look", "n": g.parts.player})
	elif friends.has(to):
		net.tell({"t": "look", "n": g.parts.player}, to)
	if _bridge_sent and not g.world.map.bridge.is_empty():
		_tell_bridge(to)


func _tell_bridge(to: int) -> void:
	var b: Dictionary = g.world.map.bridge
	net.tell({"t": "lay", "a": [b.a.x, b.a.y, b.a.z], "b": [b.b.x, b.b.y, b.b.z]}, to)


## Sends the player's position. Runs in menus too, so friends see them standing there.
func _process(dt: float) -> void:
	if not net.is_in():
		return
	_beat += dt
	_still += dt
	if _beat < _pace() or everyone.is_empty():
		if _still > 5.0: # alone in the room: only show the server that we are still here
			_still = 0.0
			net.send(PackedByteArray([0]))
		return
	_beat = fmod(_beat, _pace())
	var laid: bool = not g.world.map.bridge.is_empty()
	if laid != _bridge_sent:
		_bridge_sent = laid
		if laid:
			_tell_bridge(-1)
		else:
			net.tell({"t": "unlay"})
	var b := Friend.pack(g, ride)
	var same := b.slice(8) == _last
	# Even a stationary throw must be visible. The WIND flag is before byte 8.
	if same and _still < 0.5 and g.it != g.It.WIND:
		return
	_last = b.slice(8)
	_still = 0.0
	net.send(b)


## On a shared map: often only while somebody is near enough to see it.
func _pace() -> float:
	if not net.open:
		return BEAT
	var me: Vector3 = g.world.focus
	var closest := INF
	for id: int in everyone:
		closest = minf(closest, me.distance_to(everyone[id].pos if everyone[id].me == 2 else everyone[id].feet))
	return BEAT if closest < 90.0 else BEAT * 2.0 if closest < 280.0 else BEAT * 4.0


## Every frame, before the player moves.
func frame(dt: float) -> void:
	_asked = maxf(0.0, _asked - dt)
	for id: int in everyone:
		var f: Friend = everyone[id]
		var in_car: Vehicle = null
		var in_kind := ""
		if f.host == net.id and g.me == g.Me.DRIVE:
			in_car = g.car
			in_kind = g.kind
		elif everyone.has(f.host) and f.host != id:
			in_car = everyone[f.host].car
			in_kind = everyone[f.host].kind
		f.pinned = f.field and g.combat.fight.on # the battle screen writes the name itself
		f.advance(dt, g.cam.position, in_car, in_kind)
	if ride >= 0 and not _can_stay():
		hop_off()
	_look_around()
	var dots: Array[Dictionary] = []
	for id: int in everyone:
		var f: Friend = everyone[id]
		if f.mate or f.visible:
			dots.append({"at": f.pos if f.me == 2 else f.feet, "color": f.color(), "mate": f.mate, "id": id, "name": f.called()})
	g.hud.friends = dots
	g.hud.room = "" if net.state == Net.State.OFF else "Finding the room again..." if net.state == Net.State.AGAIN else "Room %s   %d of 4%s" % [net.code, friends.size() + 1, "   %d on the map" % (everyone.size() + 1) if net.open else ""]
	g.hud.offer = offer.get("text", "")


func _can_stay() -> bool:
	return friends.has(ride) and friends[ride].me == 2 and friends[ride].kind in ["car", "robot"] and g.me == g.Me.RIDE


## Finds the nearest thing to do with a friend.
func _look_around() -> void:
	offer = {}
	if g.me != g.Me.FOOT or g.it != g.It.POCKET or _asked > 0.0:
		return
	var closest := INF
	for id: int in friends:
		var f: Friend = friends[id]
		if f.kind == "bridge" or f.formed < (1.0 if f.kind == "robot" else 0.6) or f.heard > 1.5:
			continue
		var gap := Vector2(f.pos.x - g.pos.x, f.pos.z - g.pos.z).length()
		var level := absf(f.pos.y - f.lift - g.pos.y)
		if gap > closest:
			continue
		var flies: bool = f.it == Friend.IT.AIR
		if f.me == 0 and (flies or f.it == Friend.IT.READY):
			if gap < f.car.info.near + (4.0 if flies else 2.0) and level < (5.0 if flies else 2.0):
				closest = gap
				offer = {"act": "take", "id": id, "text": "Catch!" if flies else "Take the " + f.kind}
		elif f.me == 2 and f.kind in ["car", "robot"] and gap < f.car.info.near + 2.0 and level < 2.5 and _seat_free(id):
			closest = gap
			offer = {"act": "ride", "id": id, "text": "Ride with " + name_of(id)}


func _seat_free(id: int) -> bool:
	for other: int in friends:
		if friends[other].me == 3 and friends[other].host == id:
			return false
	return true


## The big button.
func accept() -> void:
	if offer.is_empty():
		return
	var id: int = offer.id
	if offer.act == "take":
		net.tell({"t": "take", "k": friends[id].kind}, id)
		_asked = 0.8
	else:
		ride = id
		g.me = g.Me.RIDE
		g.me_t = 0.0
		g.flip = 0.0
		g.sounds.play("door", -2.0)
	offer = {}


## Step out, or get thrown out because the driver folded.
func hop_off() -> void:
	if ride < 0:
		return
	var f: Friend = friends.get(ride)
	ride = -1
	if g.me != g.Me.RIDE:
		return
	g.me = g.Me.FOOT
	g.me_t = 0.0
	if f == null:
		return
	var ahead := Vector3(f.rot.z.x, 0, f.rot.z.z).normalized()
	var right := -Vector3(f.rot.x.x, 0, f.rot.x.z).normalized()
	if f.kind == "robot":
		g.pos = f.pos + f.rot * Seats.SHOULDER + right * 0.6
		g.vel = right * 3.0 + Vector3.UP * 3.0
	else:
		g.pos = f.pos + right * 1.8
		g.vel = ahead * clampf(f.vel.dot(ahead) * 0.55, -3.0, 11.0) + right * 1.8 + Vector3.UP * 4.9
	g.yaw = atan2(ahead.x, ahead.z)


func _told(id: int, m: Dictionary) -> void:
	if not everyone.has(id):
		return
	var f: Friend = everyone[id]
	if not f.mate and m.get("t") in ["say", "take", "give", "rule"]: # only between friends
		return
	match m.get("t"):
		"lot": # many small ones in one message
			if m.get("m") is Array and m.m.size() <= 60:
				for one: Variant in m.m:
					if one is Dictionary and one.get("t") != "lot":
						_told(id, one)
		"sign", "chorus", "link", "sky":
			together.receive(id, m)
		"say":
			if chat != null:
				chat.hear(id, m)
		"herd", "nick", "fell", "zap":
			g.combat.shards.hear(id, m)
		"vit", "pew", "hit", "down", "rule":
			g.combat.duel.hear(id, m)
		"burst", "want", "got":
			if g.bits.hear(id, m):
				_broke(f, m)
		"look":
			f.wear(m.get("fit"))
			if f.mate and m.has("n"):
				f.nick = Friend.clean_name(m.n)
			if f.greet and m.has("n"):
				f.greet = false
				g.hud.say(f.called() + " joined", "", 2.0)
		"lay":
			var a: Variant = _vector(m.get("a"))
			var b: Variant = _vector(m.get("b"))
			if a != null and b != null:
				f.lay(a, b)
				_decks()
		"unlay":
			f.unlay()
			_decks()
		"take":
			_give(id, str(m.get("k", "")))
		"give":
			_receive(id, m)


## Something broke on a friend's phone. Their word is only taken for what is near them.
func _broke(f: Friend, m: Dictionary) -> void:
	var at: Vector3 = _vector(m.p)
	var loud := -clampf(at.distance_to(g.cam.position) * 0.35, 0.0, 40.0)
	if m.get("wreck") == 1.0:
		f.wreck(_vector(m.v))
		g.sounds.play("crash", loud)
	var car: Variant = m.get("car")
	if car is float and car >= 0 and car < g.world.map.parked.size() and floorf(car) == car and g.world.map.parked[int(car)].origin.distance_to(at) < 4.0:
		if not g.world.map.smashed.has(int(car)):
			g.break_parked(int(car), _vector(m.v))
			g.sounds.play("crash", loud - 3.0)


## The owner decides: whoever really is first gets it, on every phone.
func _give(id: int, kind: String) -> void:
	if g.kind != kind or kind == "bridge" or g.me != g.Me.FOOT or not g.it in [g.It.AIR, g.It.READY] or g.car.formed < 0.55:
		return
	var q: Quaternion = g.body.rot.orthonormalized().get_rotation_quaternion()
	net.tell({"t": "give", "k": kind, "p": [g.body.pos.x, g.body.pos.y, g.body.pos.z], "r": [q.x, q.y, q.z, q.w],
		"v": [g.body.vel.x, g.body.vel.y, g.body.vel.z], "f": g.car.formed, "air": g.it == g.It.AIR}, id)
	g.it = g.It.POCKET
	g.car.show_at(0.0)
	g.sounds.play("catch", -4.0)
	g.hud.say("%s caught it" % name_of(id), "You still have your cube", 2.2)


func _receive(id: int, m: Dictionary) -> void:
	var at: Variant = _vector(m.get("p"))
	var v: Variant = _vector(m.get("v"))
	var r: Variant = m.get("r")
	if at == null or v == null or not r is Array or r.size() != 4 or not r.all(func(n: Variant) -> bool: return n is float) or not m.get("k") in Vehicle.KINDS or not m.get("f") is float:
		return
	var q := Quaternion(r[0], r[1], r[2], r[3])
	if q.length_squared() < 0.5 or at.distance_to(g.pos) > 30.0 or v.length() > 90.0:
		return
	g.adopt(m.k, at, Basis(q.normalized()), v, clampf(m.f, 0.0, 1.0), m.get("air") == true, name_of(id))


func _vector(v: Variant) -> Variant:
	if v is Array and v.size() == 3 and v.all(func(n: Variant) -> bool: return n is float and absf(n) < 3000.0):
		return Vector3(v[0], v[1], v[2])
	return null


func _decks() -> void:
	var all: Array[Dictionary] = []
	for id: int in everyone:
		if not everyone[id].deck.is_empty():
			all.append(everyone[id].deck)
	g.world.map.friend_bridges = all


## True while a friend stands on the player's own bridge.
func someone_on_bridge() -> bool:
	for id: int in everyone:
		var p: Vector3 = everyone[id].feet
		if everyone[id].me == 0 and absf(g.world.map.bridge_top(p.x, p.z) - p.y) < 1.2:
			return true
	return false
