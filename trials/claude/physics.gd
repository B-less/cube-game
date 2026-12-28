extends RefCounted
## Claude's physics entry: one rigid body on four sprung wheels, no engine physics needed.
## Everything runs in fixed half steps, so results do not depend on the phone's frame rate.

const MASS := 1200.0
const GRAVITY := 14.0
const INERTIA := Vector3(2100.0, 2400.0, 750.0) # pitch, yaw, roll
const RADIUS := 0.37
const REST := 0.30
const SPRING := 42000.0
const DAMPER := 4300.0
const GRIP := 1.5
const SIDE_STIFF := 9500.0
const WHEELBASE := 2.82
const WHEELS: Array[Vector3] = [
	Vector3(0.86, 0.0, 1.44), Vector3(-0.86, 0.0, 1.44),
	Vector3(0.88, 0.0, -1.38), Vector3(-0.88, 0.0, -1.38)]
const HULL := Vector3(0.95, 0.42, 2.25) # half size used against the ground
const BUMPERS: Array[Vector3] = [Vector3(0, 0.1, 1.35), Vector3(0, 0.1, 0), Vector3(0, 0.1, -1.35)]

var world: Object
var pos := Vector3.ZERO # centre of mass, about 0.57 m above the road at rest
var rot := Basis.IDENTITY
var vel := Vector3.ZERO
var spin := Vector3.ZERO
var steer := 0.0
var grounded := 0
var tumbling := false
var travel := PackedFloat32Array([0, 0, 0, 0])


func setup(p_world: Object) -> void:
	world = p_world


func place(at: Vector3, yaw: float) -> void:
	pos = at + Vector3.UP * 0.57
	rot = Basis(Vector3.UP, yaw)
	vel = Vector3.ZERO
	spin = Vector3.ZERO
	steer = 0.0
	tumbling = false


## power 0..1. Above 0.93 the throw is too hard and the car tumbles.
func throw_from(from: Vector3, yaw: float, power: float, runner: Vector3) -> void:
	place(from - Vector3.UP * 0.57, yaw)
	var ahead := rot.z
	vel = ahead * (3.6 + power * 8.5 + maxf(0.0, runner.dot(ahead)) * 0.8) + Vector3.UP * (5.1 + power * 2.7)
	tumbling = power > 0.93
	if tumbling:
		spin = ahead * 7.4


func step(dt: float, input: Dictionary) -> void:
	for i in 2:
		_half(dt * 0.5, input)


func _half(dt: float, input: Dictionary) -> void:
	var throttle: float = clampf(input.get("throttle", 0.0), -1.0, 1.0)
	var brake: float = clampf(input.get("brake", 0.0), 0.0, 1.0)
	var up := rot.y
	var speed := vel.dot(rot.z)
	# steer only as far as the tyres can hold: this is what keeps it drivable by thumb
	var limit := minf(0.55, atan(WHEELBASE * GRIP * GRAVITY * 0.92 / maxf(speed * speed, 1.0)) * 1.12)
	steer = move_toward(steer, clampf(input.get("steer", 0.0), -1.0, 1.0) * limit, 3.6 * dt)
	var force := Vector3.DOWN * MASS * GRAVITY - vel * vel.length() * 0.42
	var torque := Vector3.ZERO
	grounded = 0
	for i in 4:
		var arm := rot * WHEELS[i]
		var foot := pos + arm - up * (REST + RADIUS)
		var n: Vector3 = world.normal(foot.x, foot.z)
		var press: float = (world.height(foot.x, foot.z) - foot.y) * n.y
		travel[i] = clampf(press, 0.0, REST)
		if press <= 0.0 or press > 1.2 or up.dot(n) < 0.35:
			continue
		grounded += 1
		var at := foot + n * press - pos
		var v := vel + spin.cross(at)
		var load := SPRING * press - DAMPER * v.dot(n)
		if press > 0.24:
			load += (press - 0.24) * 190000.0
		load = clampf(load, 0.0, MASS * GRAVITY * 3.0)
		var ahead := rot.z
		if i < 2:
			ahead = ahead.rotated(up, -steer)
		ahead = (ahead - n * ahead.dot(n)).normalized()
		var side := n.cross(ahead)
		var roll := v.dot(ahead)
		var push := -roll * 14.0
		if i >= 2 and throttle != 0.0:
			var target := 4900.0 if throttle > 0.0 else 2600.0
			var top := 1.0 if throttle > 0.0 or speed > -9.0 else 0.0
			push += throttle * minf(target, 122000.0 / maxf(absf(speed), 1.0)) * top
		if brake > 0.0:
			push -= clampf(roll * 2600.0, -1.0, 1.0) * minf(absf(roll) * MASS * 0.25 / dt, 4600.0) * brake
		elif throttle == 0.0 and absf(speed) < 0.6:
			push -= roll * 1800.0
		var tyre := ahead * push - side * v.dot(side) * SIDE_STIFF
		tyre = tyre.limit_length(load * GRIP)
		force += n * load + tyre
		torque += at.cross(n * load) + (at + up * 0.38).cross(tyre)
	if grounded == 0 and not tumbling:
		# in the air the car levels itself, so a fair throw always lands on its wheels
		torque += up.cross(Vector3.UP) * 9000.0 - spin * 2600.0
	elif grounded >= 2:
		tumbling = false
		torque -= spin * Vector3(500, 900, 500)
	vel += force / MASS * dt
	spin += rot * ((rot.transposed() * torque) / INERTIA) * dt
	spin = spin.limit_length(12.0)
	_hull(dt)
	_walls()
	pos += vel * dt
	var turn := spin.length()
	if turn > 0.00001:
		rot = (Basis(spin / turn, turn * dt) * rot).orthonormalized()


func _hull(dt: float) -> void: # roof and corners against the ground
	for x: float in [-1.0, 1.0]:
		for y: float in [-0.62, 1.6]:
			for z: float in [-1.0, 1.0]:
				var arm := rot * (HULL * Vector3(x, y, z))
				var p := pos + arm
				var deep: float = world.height(p.x, p.z) - p.y
				if deep <= 0.0 or deep > 1.2:
					continue
				var n: Vector3 = world.normal(p.x, p.z)
				var v := vel + spin.cross(arm)
				var hit := v.dot(n)
				var j := maxf(0.0, -hit * 1.1 + minf(deep * 6.0, 2.0)) / _give(arm, n)
				var slide := v - n * hit
				var rub := minf(slide.length() / _give(arm, slide.normalized()), j * 0.6) if slide.length() > 0.01 else 0.0
				_kick(arm, n * j - slide.normalized() * rub)


func _walls() -> void:
	for wall: AABB in world.walls_near(pos):
		for b in BUMPERS:
			var arm := rot * b
			var c := pos + arm
			var near := c.clamp(wall.position, wall.end)
			var away := c - near
			var gap := away.length()
			if gap >= 1.0:
				continue
			var n: Vector3
			var deep: float
			if gap > 0.0001:
				n = away / gap
				deep = 1.0 - gap
			else: # centre is inside: leave by the closest side face
				var l := c.x - wall.position.x
				var r := wall.end.x - c.x
				var f := c.z - wall.position.z
				var k := wall.end.z - c.z
				var m := minf(minf(l, r), minf(f, k))
				n = Vector3.LEFT if m == l else Vector3.RIGHT if m == r else Vector3.FORWARD if m == f else Vector3.BACK
				deep = 1.0 + m
			pos += n * deep
			var v := vel + spin.cross(arm)
			var hit := v.dot(n)
			if hit < 0.0:
				_kick(arm, n * (-hit * 1.18 / _give(arm, n)))


func _give(arm: Vector3, n: Vector3) -> float:
	var t := rot.transposed() * arm.cross(n)
	return 1.0 / MASS + n.dot((rot * (t / INERTIA)).cross(arm))


func _kick(arm: Vector3, impulse: Vector3) -> void:
	vel += impulse / MASS
	spin += rot * ((rot.transposed() * arm.cross(impulse)) / INERTIA)


func state() -> Dictionary:
	return {
		"pos": pos - rot.y * 0.57, "basis": rot, "velocity": vel,
		"wheels_on_ground": grounded, "upside_down": rot.y.y < 0.0, "steer": steer, "travel": travel,
	}
