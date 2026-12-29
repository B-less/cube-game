extends RefCounted
## Optional walk-up crossings. Progress is measured along the gap, never by a timer.
## Tap the map to point to a start. Leaving a lane returns to free roam.

signal part_earned(id: String)

const Routes := preload("res://game/crossings/routes.gd")
const Markers := preload("res://game/crossings/markers.gd")
const Fittings := preload("res://game/crossings/parts.gd")
enum Phase { FREE, APPROACH, OVER, MISSED, WON }

var routes: Array
var active: Routes
var phase := Phase.FREE
var earned := {}
var leg := 0
var _notice := 0.0
var _pin := -1
var _method := ""
var _saved := true


func setup(g: Node) -> void:
	routes = Routes.build(g.world.map)
	for route: Routes in routes:
		g.add_child(Markers.new().build(route, g.world.map))
		if g.parts.has(route.part):
			_fit(g, route)
	wear(g)
	g.hud.map_tapped.connect(_next_pin.bind(g))


func _next_pin(g: Node) -> void:
	if phase != Phase.FREE:
		return
	if _pin < 0 and g.online.together.next_pin():
		return
	_pin = -1 if _pin == routes.size() - 1 else _pin + 1


func reset() -> void:
	active = null
	phase = Phase.FREE
	leg = 0
	_method = ""
	_pin = -1


func retry(g: Node) -> void:
	var route := active
	g.restart()
	if route != null:
		g.pos = route.start - route.way * (1.5 if route.part == "pulse" else 3.0)
		g.yaw = atan2(route.way.x, route.way.z)
		g.cam_yaw = g.yaw
		g.cam_at = g.pos + Vector3.UP * 1.4
		_begin(route)


func _begin(route: Routes) -> void:
	reset()
	active = route
	phase = Phase.APPROACH


func update(g: Node, dt: float) -> void:
	var p: Vector3 = g.world.focus
	var hud: Hud = g.hud
	hud.route_colour = Color("45f9e3")
	if phase == Phase.WON:
		_notice -= dt
		if _notice <= 0:
			reset()
	elif active != null:
		var offset := p - active.start
		var ahead := offset.dot(active.way)
		if absf(offset.dot(active.way.cross(Vector3.UP))) > 16 or ahead < -12 or ahead > (active.legs.back().b - active.start).dot(active.way) + 55:
			reset()
		elif phase != Phase.MISSED:
			_advance(g, p)
	if active == null:
		_find(g, p)
	if active != null:
		_hint(g, p)


func _find(g: Node, p: Vector3) -> void:
	var hud: Hud = g.hud
	var near: Routes
	for route: Routes in routes:
		var offset := p - route.start
		if g.me == g.Me.FOOT and absf(offset.y) < 0.55 and absf(offset.dot(route.way)) < 1.65 and absf(offset.dot(route.way.cross(Vector3.UP))) < 3.35:
			_begin(route)
			g.sounds.play("catch", -8)
			return
		if offset.length() < 16:
			near = route
	if hud.dock_retry and _pin < 0:
		return
	if _pin >= 0:
		near = routes[_pin]
		if hud.dock_won:
			return
	if near == null:
		return
	var target := near.start
	var tip := "Walk through the coloured gate"
	if near.part == "forge":
		tip = "Take Robot to the orange gate"
	elif near.part == "swift":
		tip = "Take Glider to the violet gate"
	elif near.part == "tide":
		tip = "Take Bridge to the green gate"
	if near.part == "pulse" and p.y < 39:
		target = near.approach
		tip = "Ride the lift to the open deck"
	elif near.part == "bloom" and p.y < 6:
		target = near.approach
		tip = "Walk up the ramp, then turn left"
	elif near.part == "pulse":
		tip = "Face west and throw Car off the edge"
	elif near.part == "jet":
		tip = "Run and throw Car at the yellow gate"
	if g.me == g.Me.DRIVE and p.distance_to(target) < 22:
		tip = "Fold and walk to the gate"
	elif p.distance_to(target) > 50:
		tip = "Follow the line on the map"
	hud.route_colour = near.colour
	hud.dock_target = target
	hud.dock_title = "%s   ·   %d m" % [near.title.to_upper(), p.distance_to(target)]
	hud.dock_hint = tip


func _advance(g: Node, p: Vector3) -> void:
	var span := active.legs[leg]
	var delta: Vector3 = p - span.a
	var along := delta.dot(active.way)
	var width := absf(delta.dot(active.way.cross(Vector3.UP)))
	var length: float = (span.b - span.a).dot(active.way)
	if along < 0:
		if (leg > 0 or active.part in ["pulse", "bloom"]) and p.y < span.a.y - 1.0:
			phase = Phase.MISSED
			return
		phase = Phase.APPROACH
		return
	var half_lane := 3.6 if active.part == "tide" else 6.0
	if width > half_lane or p.y < span.b.y - 0.7 or along > length + 45:
		phase = Phase.MISSED
		return
	var riding: bool = g.me == g.Me.DRIVE and g.body.rot.y.y > 0.4
	var bridge: bool = g.kind == "bridge" and g.it == g.It.READY
	if phase == Phase.APPROACH:
		if along >= length:
			phase = Phase.MISSED
			return
		if along < length * 0.32:
			return
		# The crossing has to be witnessed in the gap, on the matching cube.
		match active.part:
			"tide", "bloom":
				if not bridge or not g._on_bridge() or not g._on_ground():
					return
			"forge":
				if not riding or g.kind != "robot" or p.y < span.a.y + 1.5:
					return
			"swift":
				if not riding or g.kind != "glider" or not g.body.flying:
					return
			"pulse", "jet":
				if not riding or g.kind not in ["bike", "car"] or g.body.grounded != 0:
					return
		_method = g.kind
		phase = Phase.OVER
		return
	if g.kind != _method or not (bridge or riding):
		phase = Phase.MISSED
		return
	if along < length + 1.5:
		return
	if bridge:
		if g._on_bridge() or not g._on_ground():
			return
		g.fold()
	elif active.part == "swift":
		if not g.body.flying or g.body.crashed or p.y > span.b.y + 12:
			return
	elif active.part != "pulse":
		if g.body.grounded < 2 or g.body.rot.y.y < 0.65 or p.y < span.b.y:
			return
	if leg + 1 < active.legs.size():
		leg += 1
		phase = Phase.APPROACH
		g.sounds.play("lock")
		return
	phase = Phase.WON
	_notice = 8
	if not earned.has(active.part):
		_fit(g, active)
		part_earned.emit(active.part)
	g.parts.win(active.part)
	_saved = g.parts.save()
	wear(g)
	if active.part == "pulse":
		g.world.core.burst()
	g.sounds.play("found")
	g._spark(p + Vector3.UP * 1.5, 0.6)


func _fit(g: Node, route: Routes) -> void:
	Fittings.new().fit(g.garage, route.part, route.colour)
	earned[route.part] = true


## Show only the parts that are chosen in Cube Works.
func wear(g: Node) -> void:
	for id: String in earned:
		var on: bool = g.parts.fitted(Parts.CATALOG[id].slot) == id
		for kind: String in ["car", "glider", "robot"]:
			for joint: Node3D in g.garage[kind][0]._groups.values():
				var node := joint.get_node_or_null(id) as Node3D
				if node != null:
					node.visible = on


func _hint(g: Node, p: Vector3) -> void:
	var hud: Hud = g.hud
	var span := active.legs[leg]
	var left: float = (span.a - p).dot(active.way)
	hud.dock_retry = true
	hud.dock_won = phase == Phase.WON
	hud.route_colour = active.colour
	hud.dock_title = active.title.to_upper()
	hud.dock_target = span.a if left > 10 else span.b
	if phase == Phase.WON:
		hud.dock_title = active.prize.to_upper() if _saved else "SAVE FAILED"
		hud.dock_hint = "Fitted  ·  Tap Retry to go again" if _saved else "Cross again to retry saving"
		if _notice <= 6 and _saved:
			hud.dock_title = "NIA   /   %s" % active.title.to_upper()
			hud.dock_hint = active.radio if _notice > 3 else active.reply
		return
	if phase == Phase.MISSED:
		hud.dock_hint = "Missed the crossing  ·  Tap Retry"
		return
	if phase == Phase.OVER:
		hud.dock_hint = "Keep going across" if g.kind == "bridge" else "Through the gold gate"
		return
	match active.part:
		"bloom", "tide":
			hud.dock_hint = "Walk up to the stripe with Bridge"
			if g.kind == "bridge" and g.it != g.It.POCKET:
				hud.dock_hint = "Walk across" if g.it == g.It.READY else "Wait for the bridge"
			elif left <= 10:
				hud.dock_hint = "Face the gap and throw Bridge"
			elif leg == 1:
				hud.dock_hint = "Bridge the next stack too"
		"forge":
			if g.kind == "robot" and g.me == g.Me.DRIVE:
				hud.dock_hint = "Jump now" if left < 6 else "Jump Robot at the orange stripe"
			elif g.kind != "robot" or g.it == g.It.POCKET:
				hud.dock_hint = "Stop and throw Robot"
			else:
				hud.dock_hint = "Wait for Robot" if g.car.formed < 1 else "Run to Robot"
		"swift":
			hud.dock_hint = "Throw Glider on the ramp" if g.me == g.Me.FOOT else "Release the stick and glide"
		"pulse":
			hud.dock_hint = "Throw Car and run off the edge" if g.it == g.It.POCKET else "Follow your cube down"
		"jet":
			hud.dock_hint = "Run and throw Car or Bike" if g.it == g.It.POCKET else "Hold forward for the long jump"
