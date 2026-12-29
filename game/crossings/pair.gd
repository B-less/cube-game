extends RefCounted
## Both ends must see the same pair enter, cross and land. A receipt can arrive
## before a delayed position, but can never replace a missing observation.

const Routes := preload("res://game/crossings/routes.gd")
const Markers := preload("res://game/crossings/markers.gd")
const ACK_MS := 6000

var route: Routes
var marker: MeshInstance3D
var _trips := {} # partner seat -> crossing attempt


func _init(g: Node, bridge: bool) -> void:
	var edges: Dictionary = g.world.map.crossing_edges
	if bridge:
		route = Routes.new("Docks Link", "link_glow", "Link glow", Color("22ffac"),
			Vector3(-31, 0, -100), [edges.link], "")
	else:
		route = Routes.new("Spire Lift", "sky_rims", "Sky rims", Color("ff62bf"),
			Vector3(99, 0, -31), [edges.sky], "")
	marker = Markers.new().build(route, g.world.map)
	g.add_child(marker)


func clear() -> void:
	_trips.clear()


func receipt(id: int, now: int) -> void:
	if _trips.has(id):
		_trips[id].seen = now


func _matches(deck: Dictionary) -> bool:
	if deck.is_empty():
		return false
	var span := route.legs[0]
	# The snapping code overlaps each roof by 1.2 metres.
	var a: Vector3 = span.a - route.way * 1.2 + Vector3.UP * 0.1
	var b: Vector3 = span.b + route.way * 1.2 + Vector3.UP * 0.1
	return (deck.a.distance_to(a) < 0.25 and deck.b.distance_to(b) < 0.25) or (
		deck.a.distance_to(b) < 0.25 and deck.b.distance_to(a) < 0.25)


func _partner(g: Node, f: Friend, driving: bool) -> bool:
	if not f.visible or f.heard > 2.0:
		return false
	if route.part == "link_glow":
		if driving:
			return g.kind in ["car", "bike"] and f.kind == "bridge" and f.it == Friend.IT.READY and _matches(f.deck)
		return f.me == g.Me.DRIVE and f.kind in ["car", "bike"] and g.kind == "bridge" and g.it == g.It.READY and _matches(g.world.map.bridge)
	if driving:
		if g.kind != "robot" or f.me != g.Me.RIDE or f.host != g.online.net.id:
			return false
		# A passenger sees a delayed robot, then sends that position back.
		# Compare with the shoulder, allowing two seconds of travel and a jump.
		var shoulder: Vector3 = g.body.pos + g.body.rot * Seats.SHOULDER
		var offset := f.feet - shoulder
		return absf(offset.y) < 9 and Vector2(offset.x, offset.z).length() <= 2.0 * RobotPhysics.WALK
	return g.me == g.Me.RIDE and g.online.ride == f.id and f.me == g.Me.DRIVE and f.kind == "robot"


func update(g: Node, now: int) -> void:
	var driving: bool = g.me == g.Me.DRIVE
	for f: Friend in g.online.friends.values():
		var id := f.id
		var trip: Dictionary = _trips.get(id, {})
		if trip.get("finish", 0) > 0:
			# Allow either player to fold as soon as the vehicle lands.
			if now - trip.finish > ACK_MS:
				_trips.erase(id)
			elif trip.seen > 0 and now - trip.seen < ACK_MS:
				_trips.erase(id)
				g.parts.win(route.part)
				g.sounds.play("found")
				g.hud.say(route.prize, "You both made it!", 4.0)
			continue
		if not _partner(g, f, driving):
			_trips.erase(id)
			continue
		var body: Variant = g.body if driving else f
		var p: Vector3 = body.pos
		var span := route.legs[0]
		var d: Vector3 = p - span.a
		var x := d.dot(route.way)
		var width := absf(d.dot(route.way.cross(Vector3.UP)))
		var length: float = span.a.distance_to(span.b)
		var bridge := route.part == "link_glow"
		var high := d.y - float(body.lift)
		if width > (1.55 if bridge else 5.0) or x < -16 or x > length + 19 or high < -0.55 or body.rot.y.y < 0.6:
			_trips.erase(id)
			continue
		if trip.is_empty():
			if x < -0.5 and high < 1.2:
				_trips[id] = {"driver": driving, "last": p, "over": false, "finish": 0, "seen": 0}
			continue
		if trip.driver != driving or trip.last.distance_to(p) > 6.0:
			_trips.erase(id)
			continue
		trip.last = p
		if x < 0:
			trip.over = false
		elif x < length:
			# A fast car leaves the ramp briefly. Count its wheels touching
			# the bridge, even if they land halfway across. The builder sees
			# interpolated height between less frequent wheel samples.
			if bridge and x >= 1.0 and x < length - 0.4 and high < 0.45:
				if body.grounded >= 2 or (not driving and high < 0.25):
					trip.over = true
			elif not bridge and x >= 1.0 and high > 1.5 and body.grounded == 0:
				trip.over = true
		elif not trip.over:
			_trips.erase(id)
		elif x >= length + 1.5 and body.grounded >= 2 and high < 0.6:
			trip.finish = now
			g.online.net.tell({"t": "link" if bridge else "sky"}, id)


func hint(g: Node, p: Vector3) -> String:
	var left: float = (route.legs[0].a - p).dot(route.way)
	if route.part == "link_glow":
		if g.kind == "bridge":
			if _matches(g.world.map.bridge):
				return "Keep it out until your friend lands"
			return "Throw Bridge at the green stripe" if left <= 10 else "Walk up to the roof edge"
		for f: Friend in g.online.friends.values():
			if _matches(f.deck):
				return "Drive Car or Bike down the middle"
		return "One lays Bridge, one drives across"
	if g.me == g.Me.RIDE:
		return "Stay on Robot through the jump"
	if g.me == g.Me.DRIVE and g.kind == "robot":
		for f: Friend in g.online.friends.values():
			if f.host == g.online.net.id and f.me == g.Me.RIDE:
				return "Jump now!" if left < 6 else "Jump at pink  ·  %d m" % int(left)
		return "Stop so your friend can ride"
	return "Pilot Robot or tap Ride beside it"
