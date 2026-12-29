class_name Friend
extends Node3D
## Another player, drawn from the messages their phone sends about ten times a second.
## They are shown a moment in the past, so there is always a next position to move to.

const NAMES := ["Coral", "Aqua", "Lime", "Violet"]
const COLORS := [Color(1.0, 0.42, 0.30), Color(0.30, 0.90, 1.0), Color(0.75, 1.0, 0.25), Color(0.72, 0.52, 1.0)]
## Rooms that share the map. Strangers are shown by their room's colour and a number, never
## by the name they typed.
const TEAMS := ["Red", "Blue", "Gold", "White"]
const TEAM_COLORS := [Color(1.0, 0.24, 0.20), Color(0.36, 0.52, 1.0), Color(1.0, 0.76, 0.16), Color(0.94, 0.95, 1.0)]
const KINDS := ["car", "bike", "glider", "robot", "bridge"]
const SIZE := 60 # bytes in one position message
const IT := {"POCKET": 0, "WIND": 1, "AIR": 2, "READY": 3, "ROOF": 4, "DRIVE": 5, "FOLD": 6}

const LONGEST := 12 # letters in a name

var mate := true # in the player's own room
var nick := "" # what they call themselves
var quiet := false # muted: then their name is not shown either
var greet := false # say that they joined, as soon as we know their name
var sign := ""
var wind_at := -3000 # local time of the last throw seen in position updates
var id := 0
var me := 0 # as in game.gd: FOOT, LEAP, DRIVE, RIDE
var it := 0
var host := -1 # whose vehicle they ride in
var kind := "car"
var feet := Vector3.ZERO
var yaw := 0.0
# the vehicle, with the same names as the physics, so the camera can follow it
var car: Vehicle
var pos := Vector3.ZERO
var rot := Basis.IDENTITY
var vel := Vector3.ZERO
var lift := 0.5
var grounded := 0
var formed := 0.0
var deck := {} # the bridge they have laid, like WorldMap.bridge
var parts := Parts.new()
# in the Breakfield, see game/battle/duel.gd
var field := false
var pinned := false # the battle screen shows the name, so we need not
var out := false
var health := 100.0
var weapon := "snap"
var heard := 0.0 # seconds since the last message
var runner := Runner.new()

var _cars := {}
var _bridge := Bridge.new()
var _unlay := false
var _cube := MeshInstance3D.new()
var _cube_mat := StandardMaterial3D.new()
var _name := Label3D.new()
var _snaps: Array[Dictionary] = []
var _clock := INF # smallest (our time - their time) seen: the quickest message
var _delay := 0.16
var _me_t := 0.0
var _it_t := 0.0
var _now := 0.0
var _still := false
var _wreck_t := -1.0 # seconds since their crash
var _wreck_v := Vector3.ZERO
var _wreck_wait := 0.0


func _init(p_id := 0, p_mate := true) -> void:
	id = p_id
	mate = p_mate


## Whatever a player or another phone gives as a name, made safe to show.
static func clean_name(from: Variant) -> String:
	return Chat.clean(from.left(200)).left(LONGEST).strip_edges() if from is String else ""


## What to call them on screen.
func called() -> String:
	if not mate:
		return "%s %d" % [TEAMS[id / Net.SEATS], id % Net.SEATS + 1]
	return NAMES[id % Net.SEATS] if nick == "" or quiet else nick


func color() -> Color:
	return COLORS[id % Net.SEATS] if mate else TEAM_COLORS[id / Net.SEATS]


func _ready() -> void:
	add_child(runner)
	runner.tint(color())
	add_child(_bridge)
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.2
	_cube.mesh = box
	_cube_mat.emission_enabled = true
	_cube_mat.emission_energy_multiplier = 1.2
	_cube.material_override = _cube_mat
	add_child(_cube)
	_name.text = called()
	_name.font = Hud.FONT
	_name.font_size = 40
	_name.outline_size = 10
	_name.modulate = color()
	_name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name.fixed_size = true
	_name.no_depth_test = true
	_name.pixel_size = 0.0011
	_name.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(_name)
	_use("car")
	visible = false # until the first message


## Everything another phone needs to draw this player. Friend.hear() reads it back.
static func pack(g: Node, ride: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(SIZE)
	b[0] = 1
	b[1] = KINDS.find(g.kind)
	b[2] = int(g.me) | int(g.it) << 4
	b[3] = int(g.pos.y > g.world.map.floor_at(g.pos.x, g.pos.z, g.pos.y + 0.6) + 0.35) | (ride + 1) << 1
	b.encode_u32(4, Time.get_ticks_msec() & 0xffffffff)
	for i in 3:
		b.encode_float(8 + i * 4, g.pos[i])
		b.encode_half(22 + i * 2, g.vel[i])
	b.encode_half(20, wrapf(g.yaw, -PI, PI))
	var s: Dictionary = g.body.state()
	var at: Vector3 = s.pos
	var turn: Basis = s.basis
	if g.it == IT.FOLD:
		at = g.fold_from.origin
		turn = g.fold_from.basis
	var q := turn.orthonormalized().get_rotation_quaternion()
	for i in 3:
		b.encode_float(28 + i * 4, at[i])
		b.encode_half(48 + i * 2, s.velocity[i])
	var turned := [q.x, q.y, q.z, q.w]
	for i in 4:
		b.encode_s16(40 + i * 2, roundi(turned[i] * 32767.0))
	b[54] = roundi(g.car.formed * 255.0)
	b.encode_s8(55, roundi(clampf(s.steer, -1.0, 1.0) * 127.0))
	b.encode_half(56, fposmod(s.get("walk", 0.0), 660.0))
	b[58] = int(s.wheels_on_ground)
	return b


func hear(b: PackedByteArray) -> void:
	if b.size() != SIZE or b[0] != 1 or b[1] >= KINDS.size():
		return
	var s := {"t": b.decode_u32(4) / 1000.0, "kind": KINDS[b[1]], "me": b[2] & 15, "it": b[2] >> 4, "air": b[3] & 1 == 1, "host": (b[3] >> 1) - 1,
		"feet": Vector3(b.decode_float(8), b.decode_float(12), b.decode_float(16)), "yaw": b.decode_half(20),
		"run": Vector3(b.decode_half(22), b.decode_half(24), b.decode_half(26)),
		"pos": Vector3(b.decode_float(28), b.decode_float(32), b.decode_float(36)),
		"vel": Vector3(b.decode_half(48), b.decode_half(50), b.decode_half(52)),
		"formed": b[54] / 255.0, "steer": b.decode_s8(55) / 127.0, "walk": b.decode_half(56), "grounded": mini(b[58], 4)}
	var q := Quaternion(b.decode_s16(40), b.decode_s16(42), b.decode_s16(44), b.decode_s16(46))
	for v: Vector3 in [s.feet, s.run, s.pos, s.vel]:
		if not v.is_finite() or v.length() > 3000.0:
			return
	if not is_finite(s.yaw) or not is_finite(s.walk) or q.length_squared() < 1.0 or s.me > 3 or s.it > 6 or s.host > 15:
		return
	s.turn = q.normalized()
	if not _snaps.is_empty() and s.t <= _snaps.back().t:
		if s.t > _snaps.back().t - 5.0:
			return
		_snaps.clear() # their game was started again
		_clock = INF
	var late: float = _now - s.t - _clock if _clock != INF else 0.0
	if late < 0.0 or _clock == INF:
		_clock = _now - s.t
		late = 0.0
	# wait longer when messages arrive unevenly, and slowly less when the line is good
	_delay = clampf(maxf(late + 0.13, _delay - 0.004), 0.15, 0.6)
	if s.me == 0 and s.it == IT.WIND:
		wind_at = Time.get_ticks_msec()
	heard = 0.0
	_snaps.append(s)
	if _snaps.size() > 30:
		_snaps.pop_front()


func wear(fit: Variant) -> void:
	if fit is Dictionary:
		parts.copy_fit(fit)
		# builds from before there were characters all wear the suit
		runner.become(parts.fitted("runner") if fit.has("runner") else Runner.SUIT)
		for k: String in _cars:
			(_cars[k] as Vehicle).dress(parts)


func lay(a: Vector3, b: Vector3) -> void:
	var run := Vector2(b.x - a.x, b.z - a.z)
	if not a.is_finite() or not b.is_finite() or run.length() < 2.0 or run.length() > 45.0:
		return
	deck = {"a": a, "b": b, "width": Bridge.WIDTH, "run": run, "length2": run.length_squared()}
	_bridge.lay(a, b)
	_bridge.show_at(0.001, a)
	_unlay = false


func unlay() -> void:
	deck = {}
	_unlay = true


## They crashed. It is shown once the picture, which runs a little late, gets there.
func wreck(v: Vector3) -> void:
	_wreck_v = v
	_wreck_wait = 1.2


func _wreck_step(dt: float) -> void:
	if _wreck_wait > 0.0:
		_wreck_wait -= dt
		if it == IT.FOLD and kind != "bridge":
			_wreck_wait = 0.0
			_wreck_t = 0.0
			car.burst(_wreck_v, car.position.y)
	if _wreck_t >= 0.0:
		_wreck_t += dt
		if it != IT.FOLD and it != IT.POCKET or _wreck_t > Vehicle.WRECK or kind == "bridge":
			_wreck_t = -1.0
			if kind != "bridge" and formed <= 0.0:
				car.show_at(0.0)
		else:
			car.wreck_at(_wreck_t)


func _use(k: String) -> void:
	_wreck_t = -1.0
	kind = k
	_cube_mat.albedo_color = Hud.COLORS[k]
	_cube_mat.emission = Hud.COLORS[k]
	if car != null:
		car.show_at(0.0)
	if k == "bridge":
		return
	if not _cars.has(k):
		var v := Vehicle.new(k)
		add_child(v)
		v.own_paint()
		v.dress(parts)
		_cars[k] = v
	car = _cars[k]
	lift = {"car": 0.57, "bike": 0.57, "glider": 0.62, "robot": 0.05}[k]


func _process(dt: float) -> void:
	_now += dt # real seconds; the game's slow motion does not touch it


## Called by the game before it moves the player. `host_car` is what they ride in, if anything.
func advance(dt: float, eye: Vector3, host_car: Vehicle, host_kind: String) -> void:
	heard += dt
	_bridge_step(dt)
	if _snaps.is_empty():
		return
	_clock += dt * 0.002 # phone clocks drift apart
	var t := _now - _clock - _delay
	while _snaps.size() > 2 and _snaps[1].t <= t:
		_snaps.pop_front()
	var a := _snaps[0]
	var b: Dictionary = _snaps[1] if _snaps.size() > 1 else a
	var k := 0.0
	var ahead := 0.0
	if b.t > a.t:
		k = clampf((t - a.t) / (b.t - a.t), 0.0, 1.0)
	if t > b.t: # nothing newer yet: carry on the same way for a moment
		k = 1.0
		ahead = minf(t - b.t, 0.25)
	var s: Dictionary = b if k >= 1.0 else a
	if s.kind != kind:
		_use(s.kind)
	if s.me != me:
		me = s.me
		_me_t = 0.0
	if s.it != it:
		it = s.it
		_it_t = 0.0
		if it == IT.WIND:
			runner.play("throw")
	_me_t += dt
	_it_t += dt
	host = s.host
	var jump: bool = a.feet.distance_to(b.feet) > 25.0 # started again somewhere else
	feet = s.feet if jump else (a.feet as Vector3).lerp(b.feet, k) + b.run * ahead
	yaw = lerp_angle(a.yaw, b.yaw, k)
	vel = (a.vel as Vector3).lerp(b.vel, k)
	rot = Basis((a.turn as Quaternion).slerp(b.turn, k))
	var base: Vector3 = s.pos if (a.pos as Vector3).distance_to(b.pos) > 25.0 else (a.pos as Vector3).lerp(b.pos, k) + b.vel * ahead
	pos = base + rot.y * lift
	formed = lerpf(a.formed, b.formed, k) if a.kind == b.kind else s.formed
	grounded = s.grounded
	visible = true
	if kind != "bridge":
		car.formed = formed if it != IT.POCKET and it != IT.WIND else 0.0
		if car.formed > 0.0:
			car.door.x = move_toward(car.door.x, float(me == 1), dt * 4.0)
			var travel := PackedFloat32Array([0.1, 0.1, 0.1, 0.1])
			car.pose({"pos": base, "basis": rot, "velocity": vel, "steer": lerpf(a.steer, b.steer, k), "travel": travel, "walk": s.walk if b.walk < a.walk else lerpf(a.walk, b.walk, k), "wheels_on_ground": grounded}, dt)
		else:
			car.show_at(0.0)
	_wreck_step(dt)
	_body(s, host_car, host_kind, dt)
	_hand_cube(dt)
	_name.position = (pos + Vector3.UP * (8.6 if kind == "robot" else 2.0) if me == 2 else runner.position + Vector3.UP * 2.25)
	var away := _name.position.distance_to(eye)
	_name.text = sign if sign != "" else called() if away < 60.0 else "%s  %d m" % [called(), roundi(away)]
	_name.modulate.a = 0.45 if heard > 2.0 else 1.0
	_name.visible = (sign != "" or not pinned) and (mate or away < 45.0) # sixteen names at once would hide the city
	# far away nobody sees the arms swing, and a phone has better things to do
	var still := away > 95.0
	if still != _still:
		_still = still
		runner.process_mode = PROCESS_MODE_DISABLED if still else PROCESS_MODE_INHERIT
	if away > 330.0 and not mate:
		visible = false


func _body(s: Dictionary, host_car: Vehicle, host_kind: String, dt: float) -> void:
	if me == 2 and kind != "bridge" and car.formed > 0.0:
		Seats.drive(runner, car, kind, _me_t, dt)
	elif me == 3 and host_car != null:
		Seats.ride(runner, host_car, host_kind, dt)
	else:
		runner.grip(false, dt)
		runner.visible = not out
		runner.transform = Transform3D(Basis(Vector3.UP, yaw), feet)
		runner.move(Vector2(s.run.x, s.run.z).length() if me == 0 else 0.0, s.air or me == 1, false, dt)


func _hand_cube(dt: float) -> void:
	_cube.visible = false
	var hand := runner.hand()
	if kind == "bridge" and it != IT.POCKET and it != IT.WIND:
		return
	if it == IT.POCKET or it == IT.WIND:
		_cube.visible = me == 0 and not field
		_cube.position = hand
		_cube.scale = Vector3.ONE
	elif it == IT.AIR and formed < 0.22:
		_cube.visible = true
		_cube.position = pos.lerp(hand, clampf(1.0 - _it_t / 0.14, 0.0, 1.0))
		_cube.scale = Vector3.ONE * (1.0 + formed * 4.0)
	elif it == IT.FOLD and formed < 0.35:
		var e := smoothstep(0.58, 1.0, _it_t / 1.05)
		_cube.visible = true
		_cube.position = pos.lerp(hand, e) + Vector3.UP * sin(e * PI) * 1.9
		_cube.scale = Vector3.ONE * lerpf(1.8, 1.0, e)
	_cube.rotation += Vector3(3.0, 4.0, 0) * dt


func _bridge_step(dt: float) -> void:
	if not _bridge.visible:
		return
	if _unlay:
		_bridge.show_at(maxf(0.0, _bridge.formed - dt / 0.8), runner.hand())
	elif _bridge.formed < 1.0:
		_bridge.show_at(minf(1.0, _bridge.formed + dt / _bridge.time), runner.hand())
