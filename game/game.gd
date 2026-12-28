extends Node3D
## The cube game: run, throw, catch the car while it builds itself, drive, fold.

enum Me { FOOT, LEAP, DRIVE }
enum It { POCKET, WIND, AIR, READY, ROOF, DRIVE, FOLD }

const GRAVITY := 17.0
const RUN := 8.2

var look := Look.new()
var world := World.new()
var car := Car.new()
var body := CarPhysics.new()
var runner := Runner.new()
var sounds := Sounds.new()
var hud := Hud.new()
var cam := Camera3D.new()

# runner
var me := Me.FOOT
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var flip := 0.0
var me_t := 0.0
var step_t := 0.0
var side := 1.0
var leap_from := Vector3.ZERO
var mid_air := false
# cube and car
var it := It.POCKET
var it_t := 0.0
var aim := Vector2.ZERO
var clicks := 0
var landed := false
var fold_from := Transform3D.IDENTITY
var fold_vel := Vector3.ZERO
var threw := 0.0
var best := INF
var time := 0.0
var slow := 1.0
# camera
var cam_yaw := 0.0
var cam_pitch := 0.2
var cam_at := Vector3.ZERO
var cam_far := 5.0
var cam_side := 0.45
var cam_low := 0.0
var cam_idle := 9.0
var shake := 0.0
var punch := 0.0

var _cube := Node3D.new()
var _arc: MultiMeshInstance3D
var _mark := MeshInstance3D.new()
var _sparks: Array[CPUParticles3D] = []
var _spark_i := 0
var _keys_t := 0.0
var _ready_to_play := false


func _ready() -> void:
	add_child(look)
	add_child(world)
	world.setup(look, 1)
	body.setup(world.map)
	add_child(car)
	add_child(runner)
	add_child(sounds)
	add_child(cam)
	cam.far = 900.0
	cam.near = 0.12
	_make_cube()
	_make_aim()
	_make_sparks()
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.map = world.map
	hud.thrown.connect(_throw)
	hud.tapped.connect(fold)
	hud.jumped.connect(_jump)
	hud.reset_pressed.connect(restart)
	hud.quality_pressed.connect(func() -> void:
		look.set_quality((look.quality + 1) % 3)
		hud.say(Look.NAMES[look.quality] + " graphics", "", 1.4))
	look.quality_changed.connect(func(q: int) -> void: hud.quality = Look.NAMES[q])
	look.load_quality()
	hud.quality = Look.NAMES[look.quality]
	restart()
	hud.say("Pull up from the cube to throw it", "Then run to the car. You jump in by yourself.", 9.0)


func restart() -> void:
	me = Me.FOOT
	it = It.POCKET
	pos = world.map.spawn
	pos.y = world.map.height(pos.x, pos.z)
	vel = Vector3.ZERO
	yaw = world.map.spawn_yaw
	cam_yaw = yaw
	cam_at = pos + Vector3.UP * 1.4
	car.show_at(0.0)
	hud.clock = ""


# ================================================================ actions
func _shot(power: float, turn: float) -> Dictionary:
	return {"yaw": cam_yaw - turn, "from": _hand() + Vector3.UP * 0.35, "power": power, "run": Vector3(vel.x, 0, vel.z)}


func _throw(power: float, turn: float) -> void:
	if it != It.POCKET or me != Me.FOOT:
		return
	it = It.WIND
	it_t = 0.0
	aim = Vector2(power, turn)
	yaw = cam_yaw - turn
	runner.play("throw")
	sounds.play("throw", -4.0)


func _launch() -> void:
	var s := _shot(aim.x, aim.y)
	body.throw_from(s.from, s.yaw, s.power, s.run)
	it = It.AIR
	it_t = 0.0
	clicks = 0
	landed = false
	car.formed = 0.0
	car.door = Vector2.ZERO
	threw = time


func _jump() -> void:
	if me == Me.FOOT and _on_ground():
		vel.y = 6.2
		sounds.play("step", 0.0, 0.8)


func fold() -> void:
	fold_vel = Vector3.ZERO
	if me == Me.DRIVE:
		var f := _flat(body.rot.z)
		var left := _flat(body.rot.x)
		me = Me.FOOT
		me_t = 0.0
		pos = body.pos + left * 1.75 - f * 1.0
		vel = f * clampf(body.vel.dot(f) * 0.55, -3.0, 11.0) + left * 1.8 + Vector3.UP * 4.9
		yaw = atan2(f.x, f.z)
		flip = 0.001 if body.vel.length() > 6.0 else 0.0
		fold_vel = body.vel * 0.95
		car.door.x = 1.0
	elif it != It.READY and it != It.ROOF:
		return
	it = It.FOLD
	it_t = 0.0
	clicks = 24
	fold_from = car.transform
	sounds.play("fold", -3.0)
	Input.vibrate_handheld(20)


func _get_in() -> void:
	me = Me.LEAP
	me_t = 0.0
	var local := body.rot.transposed() * (pos - body.pos)
	side = -1.0 if local.x < -0.25 else 1.0
	leap_from = pos
	mid_air = not landed or car.formed < 1.0


func _seated() -> void:
	me = Me.DRIVE
	me_t = 0.0
	it = It.DRIVE
	car.formed = 1.0
	var f := body.rot.z
	var go := 26.0 if mid_air else 12.0
	body.vel += f * maxf(0.0, go - body.vel.dot(f))
	shake = 0.35
	var took := time - threw
	if mid_air:
		hud.say("Caught in mid-air", "%.2f seconds from throw to wheel" % took)
	elif took < best:
		hud.say("New best", "%.2f seconds from throw to wheel" % took)
	best = minf(best, took)
	hud.clock = "Best catch %.2f s" % best


# ================================================================ every frame
func _process(real: float) -> void:
	real = minf(real, 0.05)
	if not _ready_to_play:
		world.focus = pos
		_ready_to_play = not world.loading()
	_keys(real)
	var want := 1.0
	if hud.aiming:
		want = 0.45
	elif it == It.AIR and it_t > 0.2 and it_t < 0.62:
		want = 0.40
	slow = lerpf(slow, want, 1.0 - exp(-12.0 * real))
	var dt := real * slow
	time += dt
	me_t += dt
	it_t += dt
	_move_me(dt)
	_move_it(dt)
	_draw_cube(dt)
	_draw_aim()
	_camera(real)
	_places()
	world.focus = body.pos if me == Me.DRIVE else pos
	hud.at = world.focus
	hud.yaw = cam_yaw
	hud.driving = me == Me.DRIVE
	hud.can_throw = it == It.POCKET
	hud.speed = body.vel.length()
	sounds.motor(me == Me.DRIVE, body.vel.length(), maxf(0.0, hud.stick.y), real)


func _keys(dt: float) -> void: # for playing on a computer
	var k := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_down", "ui_up"))
	k += Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S)))
	if k != Vector2.ZERO:
		hud.stick = k.limit_length(1.0)
		_keys_t = 0.1
	elif _keys_t > 0.0:
		_keys_t -= dt
		hud.stick = Vector2.ZERO


func _unhandled_key_input(e: InputEvent) -> void:
	if not (e is InputEventKey) or e.echo:
		return
	match e.keycode:
		KEY_E when e.pressed:
			if it == It.POCKET:
				_throw(0.45, 0.0)
			else:
				fold()
		KEY_F when e.pressed: fold()
		KEY_SPACE when e.pressed: _jump()
		KEY_R when e.pressed: restart()
		KEY_G when e.pressed: hud.quality_pressed.emit()


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z).normalized()


func _hand() -> Vector3:
	return pos + Basis(Vector3.UP, yaw) * Vector3(-0.35, 1.25, 0.35)


func _on_ground() -> bool:
	return pos.y <= world.map.floor_at(pos.x, pos.z, pos.y + 0.6) + 0.03


func _bump(p: Vector3, r: float) -> Vector3: # keep the runner out of walls
	for w in world.map.walls_near(p):
		if p.y > w.end.y - 0.35 or p.y + 1.7 < w.position.y:
			continue
		var near := Vector3(clampf(p.x, w.position.x, w.end.x), 0, clampf(p.z, w.position.z, w.end.z))
		var d := Vector3(p.x - near.x, 0, p.z - near.z)
		var gap := d.length()
		if gap >= r:
			continue
		if gap > 0.001:
			p += d / gap * (r - gap)
		else:
			var a := [p.x - w.position.x, w.end.x - p.x, p.z - w.position.z, w.end.z - p.z]
			match a.find(a.min()):
				0: p.x = w.position.x - r
				1: p.x = w.end.x + r
				2: p.z = w.position.z - r
				3: p.z = w.end.z + r
	return p


func _move_me(dt: float) -> void:
	var s := hud.stick
	if me == Me.FOOT:
		var push := Basis(Vector3.UP, cam_yaw) * Vector3(-s.x, 0, s.y)
		var ground := world.map.floor_at(pos.x, pos.z, pos.y + 0.6)
		var air := pos.y > ground + 0.05
		var flat := Vector3(vel.x, 0, vel.z)
		if push.length() > 0.08:
			flat = flat.lerp(push.limit_length(1.0) * RUN, 1.0 - exp(-(1.8 if air else 9.0) * dt))
			if not hud.aiming:
				yaw = lerp_angle(yaw, atan2(push.x, push.z), 1.0 - exp(-11.0 * dt))
		else:
			flat *= exp(-(0.5 if air else 8.0) * dt)
		vel = Vector3(flat.x, vel.y - GRAVITY * dt, flat.z)
		pos += vel * dt
		pos = _bump(pos, 0.38)
		ground = world.map.floor_at(pos.x, pos.z, pos.y - minf(vel.y * dt, 0.0) + 0.6)
		if pos.y <= ground or (not air and vel.y <= 0.0 and pos.y - ground < 0.45):
			if vel.y < -5.5:
				runner.play("roll" if vel.y < -11.0 else "land")
				sounds.play("land", -8.0, 1.5)
				shake = maxf(shake, 0.12)
			pos.y = ground
			vel.y = 0.0
			flip = 0.0
		if hud.aiming and it == It.POCKET:
			yaw = lerp_angle(yaw, cam_yaw - hud.side, 1.0 - exp(-16.0 * dt))
		if flip > 0.0:
			flip = minf(1.0, flip + dt / 0.62)
		step_t += flat.length() * dt
		if step_t > 1.9 and not air:
			step_t = 0.0
			sounds.play("step", -12.0, randf_range(0.85, 1.15))
		var gap := Vector2(body.pos.x - pos.x, body.pos.z - pos.z).length()
		var level := absf(body.pos.y - 0.57 - pos.y)
		if (it == It.AIR and not body.tumbling and car.formed > 0.66 and level < 1.8 and gap < 3.7) or (it == It.READY and gap < 3.0 and level < 1.4):
			_get_in()
	elif me == Me.LEAP:
		var k := minf(1.0, me_t / 0.46)
		var e := 2.0 * k * k if k < 0.5 else 1.0 - 2.0 * (1.0 - k) * (1.0 - k)
		var seat := body.pos + body.rot * Vector3(0.40, -0.42, -0.36)
		var over := body.pos + body.rot * Vector3(side * 2.0, 0.55, -0.1)
		pos = leap_from.lerp(over, e).lerp(over.lerp(seat, e), e) + Vector3.UP * sin(e * PI) * 0.35
		yaw = lerp_angle(yaw, atan2(body.rot.z.x, body.rot.z.z), 1.0 - exp(-13.0 * dt))
		if k >= 1.0:
			_seated()
	if me == Me.DRIVE:
		runner.transform = car.transform * Transform3D(Basis.IDENTITY, Vector3(0.40, -0.10, -0.34))
		runner.scale = Vector3.ONE * 0.86
		runner.visible = car.door.x > 0.0 or car.door.y > 0.0 # nobody can see in once the door is shut
		runner.move(0.0, false, true, dt)
	else:
		runner.visible = true
		var tilt := Basis.IDENTITY
		if flip > 0.0 and flip < 1.0:
			tilt = Basis(Vector3.RIGHT, smoothstep(0.0, 1.0, flip) * TAU)
		var b := Basis(Vector3.UP, yaw) * tilt
		runner.transform = Transform3D(b, pos + Vector3.UP * 0.95 - b * Vector3(0, 0.95, 0))
		runner.move(Vector2(vel.x, vel.z).length() if me == Me.FOOT else 0.0, me == Me.LEAP or pos.y > world.map.floor_at(pos.x, pos.z, pos.y + 0.6) + 0.35, me == Me.LEAP and me_t > 0.2, dt)


func _move_it(dt: float) -> void:
	match it:
		It.WIND:
			if it_t > 0.13:
				_launch()
			return
		It.FOLD:
			_fold_up(dt)
			return
		It.POCKET:
			return
	var control := {}
	if me == Me.DRIVE:
		var ahead := body.vel.dot(body.rot.z)
		var s := hud.stick
		var gas := s.y
		if s.y > -0.25 and s.length() > 0.2:
			gas = maxf(0.6, s.y)
		control = {"throttle": gas if gas > 0.0 or ahead < 1.0 else 0.0, "brake": -gas if gas < -0.2 and ahead > 1.0 else 0.0, "steer": s.x}
	elif it != It.AIR:
		control = {"brake": 0.35}
	var fall := body.vel.y
	body.step(dt, control)
	if it == It.AIR or car.formed < 1.0:
		if it_t > 0.24 or it != It.AIR:
			if car.formed == 0.0:
				_spark(body.pos, 1.0)
				sounds.play("burst")
				Input.vibrate_handheld(18)
				shake = 0.25
			car.formed = minf(1.0, car.formed + dt / Car.FORM_TIME)
			var c := int(car.formed * 24.0)
			if c > clicks:
				clicks = c
				sounds.play("click", -7.0, 0.8 + c * 0.035)
				if c % 4 == 0:
					_spark(body.pos + body.rot * Vector3(randf_range(-1, 1), 0.2, randf_range(-2, 2)), 0.35)
				if car.formed >= 1.0:
					sounds.play("lock", -2.0)
					body.vel.y -= 0.4
	if it == It.AIR and body.grounded >= 2:
		landed = true
		it = It.READY
		shake = 0.45
		punch = 1.0
		sounds.play("land", 0.0)
		_spark(body.pos - Vector3.UP * 0.5, 0.7)
		Input.vibrate_handheld(30)
	elif it == It.AIR and it_t > 0.9 and body.vel.length() < 2.5 and body.rot.y.y < 0.2:
		it = It.ROOF
		hud.say("Too hard, it’s on its roof", "Fold it and throw a little softer")
	elif it == It.AIR and it_t > 6.0:
		it = It.ROOF if body.rot.y.y < 0.3 else It.READY
	if it == It.DRIVE and fall < -7.0 and body.vel.y > fall + 5.0:
		sounds.play("land", -2.0)
		shake = 0.4
		punch = 1.0
	if body.pos.y < WorldMap.SEA - 1.5: # in the sea
		_out_of_water()
	_doors(dt)
	car.pose(body.state(), dt)


func _out_of_water() -> void:
	if me != Me.FOOT:
		me = Me.FOOT
		pos = body.pos
	it = It.POCKET
	car.show_at(0.0)
	var home := Vector2(pos.x, pos.z).limit_length(420.0)
	pos = Vector3(home.x, world.map.floor_at(home.x, home.y, 90.0) + 0.5, home.y)
	vel = Vector3.ZERO
	hud.say("Back on dry land", "The cube came back to you")


func _doors(dt: float) -> void:
	var gap := body.pos.distance_to(pos)
	var local := (body.rot.transposed() * (pos - body.pos)).x
	var near := -1.0 if local < -0.25 else 1.0
	for i in 2:
		var s := 1.0 if i == 0 else -1.0
		var open := (me == Me.FOOT and (it == It.READY or it == It.AIR) and not body.tumbling and car.formed > 0.8 and gap < 8.5 and near == s) or (me == Me.LEAP and side == s)
		var was := car.door[i]
		car.door[i] = lerpf(was, 1.0, 1.0 - exp(-11.0 * dt)) if open else maxf(0.0, was - dt * 4.4)
		if was > 0.0 and car.door[i] == 0.0 and me == Me.DRIVE:
			sounds.play("door", -2.0)
			shake = maxf(shake, 0.16)


func _fold_up(dt: float) -> void:
	var k := minf(1.0, it_t / 1.05)
	fold_from.origin += fold_vel * dt
	fold_vel *= exp(-2.6 * dt)
	fold_from.origin.y = lerpf(fold_from.origin.y, maxf(world.map.floor_at(fold_from.origin.x, fold_from.origin.z, fold_from.origin.y + 0.6), -1.0), 1.0 - exp(-5.0 * dt))
	car.door.x = maxf(0.0, car.door.x - dt * (0.0 if k < 0.12 else 5.0))
	car.formed = clampf(1.0 - (k - 0.10) / 0.55, 0.0, 1.0)
	var c := int(car.formed * 24.0)
	if c < clicks:
		clicks = c
		sounds.play("click", -9.0, 1.4 - (24 - c) * 0.02)
	car.transform = fold_from
	car.show_at(car.formed)
	if k >= 1.0:
		it = It.POCKET
		car.show_at(0.0)
		sounds.play("catch", -4.0)
		_spark(runner.hand(), 0.3)
		Input.vibrate_handheld(14)


# ================================================================ cube, aim, sparks
func _make_cube() -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3.ONE * 0.19
	m.mesh = b
	m.material_override = look.mats["cube"]
	_cube.add_child(m)
	for a in 3:
		for s: float in [-1.0, 1.0]:
			var p := MeshInstance3D.new()
			var q := BoxMesh.new()
			q.size = Vector3.ONE * 0.13
			q.size[a] = 0.012
			p.mesh = q
			p.material_override = look.mats["glass"]
			p.position[a] = s * 0.097
			_cube.add_child(p)
	add_child(_cube)


func _draw_cube(dt: float) -> void:
	var hand := runner.hand()
	match it:
		It.POCKET, It.WIND:
			_cube.visible = me == Me.FOOT
			_cube.position = hand
			_cube.scale = Vector3.ONE
			_cube.rotation += Vector3(0.9, 1.3, 0.0) * dt
		It.AIR:
			_cube.visible = car.formed < 0.22
			_cube.position = (body.pos).lerp(hand, clampf(1.0 - it_t / 0.14, 0.0, 1.0))
			_cube.scale = Vector3.ONE * (1.0 if car.formed == 0.0 else 1.9 * (1.0 - car.formed / 0.22) + 0.01)
			_cube.rotation += Vector3(14, 11, 0) * dt
		It.FOLD:
			var e := clampf((it_t / 1.05 - 0.58) / 0.42, 0.0, 1.0)
			e = e * e * (3.0 - 2.0 * e)
			_cube.visible = car.formed < 0.35
			_cube.position = (fold_from.origin + Vector3.UP * 0.55).lerp(hand, e) + Vector3.UP * sin(e * PI) * 1.9
			_cube.scale = Vector3.ONE * lerpf(1.8, 1.0, e)
			_cube.rotation += Vector3(15, 12, 0) * dt
			if e > 0.55 and e < 0.62:
				runner.play("catch")
		_:
			_cube.visible = false


func _make_aim() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var b := BoxMesh.new()
	b.size = Vector3.ONE * 0.13
	mm.mesh = b
	mm.instance_count = 30
	_arc = MultiMeshInstance3D.new()
	_arc.multimesh = mm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc.material_override = m
	_arc.visible = false
	add_child(_arc)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.90
	ring.outer_radius = 1.0
	ring.rings = 4
	_mark.mesh = ring
	_mark.material_override = m
	_mark.visible = false
	add_child(_mark)


func _draw_aim() -> void:
	var on := hud.aiming and it == It.POCKET and me == Me.FOOT
	_arc.visible = on
	_mark.visible = on
	if not on:
		return
	var s := _shot(hud.power, hud.side)
	var ghost := CarPhysics.new()
	ghost.setup(world.map)
	ghost.throw_from(s.from, s.yaw, minf(s.power, 0.92), s.run)
	var p := ghost.pos
	var v := ghost.vel
	var n := 0
	for i in 90:
		v.y -= CarPhysics.GRAVITY * 0.022
		p += v * 0.022
		if p.y - 0.57 <= world.map.floor_at(p.x, p.z, p.y + 0.1):
			break
		if i % 3 == 2 and n < 30:
			_arc.multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * (1.1 - n * 0.018)), p))
			n += 1
	_arc.multimesh.visible_instance_count = n
	var color := Color(1.0, 0.34, 0.24) if s.power > 0.93 else Color(0.78, 1.0, 0.24)
	(_arc.material_override as StandardMaterial3D).albedo_color = color
	_mark.position = Vector3(p.x, world.map.floor_at(p.x, p.z, p.y + 0.1) + 0.2, p.z)
	_mark.rotation = Vector3(0, s.yaw + PI / 4.0, 0)
	_mark.scale = Vector3(2.0, 1.0, 2.0)


func _make_sparks() -> void:
	for i in 6:
		var p := CPUParticles3D.new()
		var b := BoxMesh.new()
		b.size = Vector3.ONE * 0.05
		p.mesh = b
		p.material_override = look.mats["cube"]
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = 40
		p.lifetime = 0.7
		p.spread = 180.0
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 9.0
		p.gravity = Vector3(0, -9, 0)
		p.scale_amount_min = 0.3
		add_child(p)
		_sparks.append(p)


func _spark(at: Vector3, big: float) -> void:
	var p := _sparks[_spark_i]
	_spark_i = (_spark_i + 1) % _sparks.size()
	p.position = at
	p.initial_velocity_max = 3.0 + 8.0 * big
	p.restart()
	p.emitting = true


# ================================================================ camera and places
func _camera(dt: float) -> void:
	var in_car := me != Me.FOOT
	var flying := it == It.AIR
	if hud.look != Vector2.ZERO:
		cam_yaw -= hud.look.x * 0.0045
		cam_pitch = clampf(cam_pitch + hud.look.y * 0.0032, -0.12, 1.0)
		hud.look = Vector2.ZERO
		cam_idle = 0.0
	cam_idle += dt
	if in_car and cam_idle > 1.0:
		var back := 0.0
		cam_yaw = lerp_angle(cam_yaw, atan2(body.rot.z.x, body.rot.z.z) + back, 1.0 - exp(-4.0 * dt))
		cam_pitch = lerpf(cam_pitch, 0.15, 1.0 - exp(-2.0 * dt))
	elif me == Me.FOOT and not hud.aiming and cam_idle > 1.4 and hud.stick.length() > 0.2:
		cam_yaw -= hud.stick.x * 1.2 * dt
	var speed := body.vel.length() if me == Me.DRIVE else 0.0
	var aim_at := (body.pos + Vector3.UP * 0.75) if in_car else pos + Vector3.UP * 1.45
	if not in_car and (flying or it == It.FOLD and it_t < 0.8 or it == It.READY):
		var other := body.pos if it != It.FOLD else fold_from.origin
		aim_at += (other - aim_at).limit_length(16.0) * (0.32 if flying else 0.22)
	cam_at = cam_at.lerp(aim_at, 1.0 - exp(-(16.0 if in_car else 9.0) * dt))
	if cam_at.distance_to(aim_at) > 16.0:
		cam_at = aim_at
	var far := 6.0 + speed * 0.035 if in_car else 5.6 if flying or it == It.FOLD else 3.6 if hud.aiming else 4.0
	cam_far = lerpf(cam_far, far, 1.0 - exp(-4.0 * dt))
	cam_side = lerpf(cam_side, 1.8 if flying else 0.0 if in_car else 0.5, 1.0 - exp(-3.4 * dt))
	cam_low = lerpf(cam_low, 0.7 if flying else 0.0, 1.0 - exp(-3.2 * dt))
	var f := Vector3(sin(cam_yaw), 0, cos(cam_yaw))
	var right := Vector3(-f.z, 0, f.x)
	var p := cam_at - f * cam_far * cos(cam_pitch) + right * cam_side
	p.y = cam_at.y + cam_far * sin(cam_pitch) - cam_low
	p = _bump_camera(p)
	p.y = maxf(p.y, world.map.floor_at(p.x, p.z, p.y + 0.4) + 0.4)
	cam.position = p
	cam.look_at(cam_at + f * 3.0 + Vector3.UP * 0.1)
	shake = maxf(0.0, shake - dt * 1.1)
	punch = maxf(0.0, punch - dt * 3.2)
	if shake > 0.0:
		cam.rotation += Vector3(randf() - 0.5, 0, randf() - 0.5) * shake * shake * 0.2
	cam.fov = lerpf(cam.fov, 62.0 + speed * 0.42 - (6.0 if flying else 0.0) - punch * 6.0, 1.0 - exp(-6.0 * dt))


func _bump_camera(p: Vector3) -> Vector3: # pull the camera in when a wall is in the way
	var best_t := 1.0
	for w in world.map.walls_near(cam_at) + world.map.walls_near(p):
		if w.size.x < 1.0 and w.size.z < 1.0 or w.has_point(cam_at):
			continue
		var hit: Variant = w.grow(0.25).intersects_segment(cam_at, p)
		if hit != null:
			best_t = minf(best_t, cam_at.distance_to(hit) / maxf(cam_at.distance_to(p), 0.01))
	return cam_at.lerp(p, maxf(best_t, 0.12))


func _places() -> void:
	var here := world.focus
	var name_ := "Farmland"
	if absf(here.x) < WorldMap.CITY and absf(here.z) < WorldMap.CITY:
		name_ = "Old city"
	elif here.x > WorldMap.CITY and absf(here.z) < 205.0:
		name_ = "Container port"
	elif here.x < -WorldMap.CITY and absf(here.z) < 155.0:
		name_ = "Suburbs"
	elif here.z < -270.0 and here.z > -440.0 and absf(here.x) < 280.0:
		name_ = "Airfield"
	elif world.map.terrain(here.x, here.z) > 9.0:
		name_ = "Forest hills"
	hud.place = name_
	for m in world.map.landmarks:
		if not hud.found.has(m.name) and Vector2(m.pos.x - here.x, m.pos.z - here.z).length() < 14.0:
			hud.found[m.name] = true
			hud.say(m.name, "Place found")
			sounds.play("found", -6.0)
