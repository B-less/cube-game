extends RefCounted
## One optional crossing. Observe where the player goes, never push a vehicle
## or take over the camera. All distances use the same edges as the bridge.

const Art := preload("res://game/dock_art.gd")
const SOCKET := Vector3(0, 1.275, -2.13)
const FIT_TIME := 0.85
enum Phase { IDLE, APPROACH, DECK, CROSSING, MISSED, WON }

var path: Dictionary
var phase := Phase.IDLE
var method := ""
var save_path := "user://docks.cfg"
var earned := false
var wing: MeshInstance3D
var _lane: MeshInstance3D
var _car: Vehicle
var _fit := 0.0
var _notice := 0.0
var _saved := true
var _new_part := false


func setup(game: Node) -> void:
	path = game.world.map.docks
	_lane = Art.new().lane(path)
	game.add_child(_lane)
	_car = game.garage["car"][0]
	wing = Art.new().wing()
	wing.visible = false
	_car.add_child(wing)
	var config := ConfigFile.new()
	if config.load(save_path) == OK:
		earned = config.get_value("parts", "dock_wing", false) == true
	if earned: # won before Cube Works kept the parts
		game.parts.win("dock_wing")
	elif game.parts.has("dock_wing"):
		earned = true


func reset() -> void:
	phase = Phase.IDLE
	method = ""
	_notice = 0.0
	_fit = 0.0
	wing.visible = false


func update(g: Node, dt: float) -> void:
	var p: Vector3 = g.world.focus
	var dx := absf(p.x - path.start.x)
	_lane.visible = dx < 165.0 and absf(p.z - path.ramp.z) < 190.0
	_notice = maxf(0.0, _notice - dt)
	if phase == Phase.WON and _notice <= 0.0:
		phase = Phase.IDLE
	if phase != Phase.WON:
		if dx > 15.0 or p.z < path.start.z - 12.0 or p.z > path.end.z + 12.0:
			phase = Phase.IDLE
		elif g.me == g.Me.FOOT and dx <= 3.65 and absf(p.z - path.start.z) < 1.5 and p.y < 0.5:
			if phase != Phase.APPROACH:
				phase = Phase.APPROACH
				method = ""
				g.sounds.play("catch", -8.0)
		elif phase in [Phase.APPROACH, Phase.DECK, Phase.CROSSING]:
			_advance(g, p, dx)
	_show_hint(g, p, dx)
	wear(g, dt)


func _advance(g: Node, p: Vector3, dx: float) -> void:
	var riding: bool = g.me == g.Me.DRIVE
	var lip: Vector3 = path.lip
	var land: Vector3 = path.land
	if phase == Phase.APPROACH:
		if p.z >= path.crest.z and p.z < lip.z and dx <= 6.0 and p.y >= lip.y - 0.5:
			phase = Phase.DECK
		elif p.z >= lip.z:
			phase = Phase.MISSED
		return
	if p.z < path.crest.z - 2.0:
		phase = Phase.APPROACH
		return
	if dx > 10.0 or p.y < land.y - 0.5 or p.z > path.end.z:
		phase = Phase.MISSED
		return
	if phase == Phase.DECK:
		# Require a real traverse in the middle of the gap. Neither running
		# underneath nor arriving from a neighbouring roof can win the part.
		if p.z >= land.z:
			phase = Phase.MISSED
		elif p.z >= lerpf(lip.z, land.z, 0.35) and dx <= 6.0:
			if riding and g.body.grounded == 0 and g.body.rot.y.y > 0.3:
				method = g.kind
			elif g.kind == "bridge" and g.it == g.It.READY and g._on_bridge() and g._on_ground():
				method = "bridge"
			else:
				return
			phase = Phase.CROSSING
		return
	if p.z < lip.z:
		phase = Phase.DECK
		method = ""
		return
	if g.kind != method or (method == "bridge" and g.it != g.It.READY) or (method != "bridge" and not riding):
		phase = Phase.MISSED
		return
	if p.z < land.z + 1.5:
		return
	if method == "bridge":
		if g._on_bridge() or not g._on_ground():
			return
		g.fold() # both feet have left the final tile
	elif method == "glider":
		if not g.body.flying or g.body.crashed or p.y > land.y + 20.0:
			return
	elif g.body.grounded < 2 or g.body.rot.y.y < 0.6:
		return
	phase = Phase.WON
	_notice = 6.0
	g.sounds.play("found", -4.0)
	_new_part = not earned
	g.parts.win("dock_wing")
	if _new_part or not _saved:
		earned = true
		var config := ConfigFile.new()
		config.set_value("parts", "dock_wing", true)
		_saved = config.save(save_path) == OK
		if not _saved:
			push_warning("Couldn't save Dock Wing. Cross again to retry saving.")


## Shows the wing when it is the one fitted in Cube Works.
func wear(g: Node, dt: float) -> void:
	if earned and g.parts.fitted("wing") == "dock_wing":
		_fit_wing(g, dt)
	else:
		wing.visible = false
		_fit = 0.0


func _fit_wing(g: Node, dt: float) -> void:
	# If another cube won the wing, it flies in on the next car build.
	# Animate in car space so steering at speed cannot leave it behind.
	if not _car.visible or _car.formed < 1.0:
		wing.visible = false
		_fit = 0.0
		return
	if _fit >= 1.0:
		return
	_fit = minf(1.0, _fit + dt / FIT_TIME)
	wing.visible = true
	var arc := sin(_fit * PI)
	var reach := 1.0 - smoothstep(0.0, 1.0, _fit)
	wing.position = SOCKET + Vector3(-2.6 * reach, reach * 1.2 + arc * 0.8, reach * 1.8)
	wing.rotation = Vector3(-arc * 0.45, -reach * 1.3, reach * 0.65)
	wing.scale = Vector3.ONE * lerpf(0.18, 1.0, smoothstep(0, 0.58, _fit))
	if _fit == 1.0:
		wing.transform = Transform3D(Basis.IDENTITY, SOCKET)
		g.sounds.play("lock", -2.0, 1.25)
		g._spark(wing.global_position, 0.35)
		Input.vibrate_handheld(20)


func _show_hint(g: Node, p: Vector3, dx: float) -> void:
	var hud: Hud = g.hud
	hud.dock_retry = phase != Phase.IDLE
	hud.dock_won = phase == Phase.WON
	hud.dock_target = path.land if phase in [Phase.DECK, Phase.CROSSING] else path.ramp
	hud.dock_title = "DOCKS CROSSING"
	hud.dock_hint = ""
	match phase:
		Phase.IDLE:
			if p.distance_to(path.start) < 16.0 and g.me == g.Me.FOOT:
				hud.dock_target = path.start
				hud.dock_hint = "Run and throw at the cyan gate" if g.kind in ["car", "bike"] else "Run through the cyan gate"
		Phase.WON:
			hud.dock_title = "DOCK WING" if _saved else "DOCK WING  /  SAVE FAILED"
			hud.dock_hint = "Crossing complete  ·  Tap Retry"
			if _new_part:
				if _fit >= 1.0:
					hud.dock_hint = "Wing fitted  ·  Tap Retry to go again"
				elif _fit > 0.0 or method == "car":
					hud.dock_hint = "New part unlocked"
				elif g.me == g.Me.DRIVE:
					hud.dock_hint = "Fold and throw Car to fit your wing"
				else:
					hud.dock_hint = "Throw Car to fit your new wing"
		Phase.MISSED:
			hud.dock_hint = "Missed the roof  ·  Tap Retry"
		Phase.CROSSING:
			hud.dock_hint = "Keep moving to the gold gate"
		_:
			if dx > 5.0:
				hud.dock_hint = "Line up with the cyan arrows"
			elif g.kind == "bridge":
				if g.it != g.It.POCKET:
					hud.dock_hint = "Walk across" if g.it == g.It.READY else "Let the bridge unfold"
				elif phase == Phase.DECK:
					hud.dock_hint = "Stop, face the gold gate and throw"
				else:
					hud.dock_hint = "Walk up the ramp to the cyan stripe"
			elif g.kind == "robot":
				if g.me == g.Me.DRIVE:
					hud.dock_hint = "Jump now and hold forward" if p.z >= path.lip.z - 7.0 else "Jump near the cyan stripe"
				elif g.it == g.It.POCKET:
					hud.dock_hint = "Stop and tap Throw"
				else:
					hud.dock_hint = "Wait for the robot" if g.car.formed < 1.0 else "Run to the robot"
			elif g.kind == "glider":
				if g.me != g.Me.FOOT:
					hud.dock_hint = "Release the stick to glide"
				elif g.it == g.It.POCKET:
					hud.dock_hint = "Throw Glider on the ramp" if p.z < path.ramp.z else "Tap Throw and keep running"
				else:
					hud.dock_hint = "Run to the glider"
			elif g.it == g.It.POCKET:
				hud.dock_hint = "Tap Throw and keep running" if p.z < path.start.z + 9.0 else "Use Bridge at the cyan stripe"
			else:
				hud.dock_hint = "Hold forward to jump the gap"
