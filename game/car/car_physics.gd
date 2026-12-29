class_name CarPhysics
extends RefCounted
## One rigid body on four sprung wheels, no engine physics needed.
## From Claude's trial entry, with the roof grip and sidestep throw from GPT's review.
## Everything runs in fixed half steps, so results do not depend on the phone's frame rate.

const MASS := 1200.0
const GRAVITY := 14.0
const REST := 0.30
const SPRING := 42000.0
const DAMPER := 4300.0
const GRIP := 1.5
const SIDE_STIFF := 9500.0

var inertia := Vector3(2100.0, 2400.0, 750.0) # pitch, yaw, roll
var radius := 0.37
var wheelbase := 2.82
var lock := 0.55 # how far the front wheels turn at walking pace
var push := 4900.0
var strength := 122000.0
var boost := 1.0 # a better engine from Cube Works
var balance := 0.0 # holds a bike upright
var wheels: Array[Vector3] = [
	Vector3(0.86, 0.0, 1.44), Vector3(-0.86, 0.0, 1.44),
	Vector3(0.88, 0.0, -1.38), Vector3(-0.88, 0.0, -1.38)]
var hull := Vector3(0.95, 0.42, 2.25) # half size used against the ground
var bumpers: Array[Vector3] = [Vector3(0, 0.1, 1.35), Vector3(0, 0.1, 0), Vector3(0, 0.1, -1.35)]
var reach := 1.0 # size of each bumper
var lift := 0.57 # how high `pos` sits above the road
var world: Object
var pos := Vector3.ZERO # centre of mass, about 0.57 m above the road at rest
var rot := Basis.IDENTITY
var vel := Vector3.ZERO
var spin := Vector3.ZERO
var steer := 0.0
var grounded := 0
var tumbling := false
var hit_hard := 0.0 # the hardest knock against a wall in the last step, m/s
var travel := PackedFloat32Array([0, 0, 0, 0])


func setup(p_world: Object) -> void:
	world = p_world


## Same physics, bike sizes: narrow, quick to turn, stronger for its weight.
func make_bike() -> void:
	inertia = Vector3(900.0, 1000.0, 620.0)
	radius = 0.34
	wheelbase = 1.46
	lock = 0.34
	push = 5900.0
	strength = 158000.0
	balance = 16000.0
	wheels = [Vector3(0.34, -0.03, 0.74), Vector3(-0.34, -0.03, 0.74), Vector3(0.34, -0.03, -0.72), Vector3(-0.34, -0.03, -0.72)]
	hull = Vector3(0.30, 0.42, 1.0)
	bumpers = [Vector3(0, 0.1, 0.55), Vector3(0, 0.1, -0.55)]
	reach = 0.55


func place(at: Vector3, yaw: float) -> void:
	pos = at + Vector3.UP * lift
	rot = Basis(Vector3.UP, yaw)
	vel = Vector3.ZERO
	spin = Vector3.ZERO
	steer = 0.0
	tumbling = false
	grounded = 0
	travel.fill(0.0)


## power 0..1. Above 0.93 the throw is too hard and the car tumbles.
func throw_from(from: Vector3, yaw: float, power: float, runner: Vector3) -> void:
	place(from - Vector3.UP * lift, yaw)
	var ahead := rot.z
	vel = ahead * (3.6 + power * 8.5 + maxf(0.0, runner.dot(ahead)) * 0.8) + (runner - ahead * runner.dot(ahead)).slide(Vector3.UP) * 0.8 + Vector3.UP * (5.1 + power * 2.7)
	tumbling = power > 0.93
	if tumbling:
		spin = ahead * 7.4


func step(dt: float, input: Dictionary) -> void:
	hit_hard = 0.0
	# A slow phone takes more of the same small steps, never bigger ones. With big
	# steps a car thrown off the Core moved so far at once that it missed the road.
	var n := maxi(2, ceili(dt * 120.0 - 0.01))
	for i in n:
		_half(dt / n, input)


func _half(dt: float, input: Dictionary) -> void:
	var throttle: float = clampf(input.get("throttle", 0.0), -1.0, 1.0)
	var brake: float = clampf(input.get("brake", 0.0), 0.0, 1.0)
	var up := rot.y
	var speed := vel.dot(rot.z)
	# steer only as far as the tyres can hold: this is what keeps it drivable by thumb
	var limit := minf(lock, atan(wheelbase * GRIP * GRAVITY * 0.92 / maxf(speed * speed, 1.0)) * 1.12)
	steer = move_toward(steer, clampf(input.get("steer", 0.0), -1.0, 1.0) * limit, 3.6 * dt)
	var force := Vector3.DOWN * MASS * GRAVITY - vel * vel.length() * 0.42
	var torque := Vector3.ZERO
	grounded = 0
	for i in 4:
		var arm := rot * wheels[i]
		var foot := pos + arm - up * (REST + radius)
		var n := Vector3.UP
		var ground := _ground(foot)
		if absf(ground - world.height(foot.x, foot.z)) < 0.01:
			n = world.normal(foot.x, foot.z)
		var press: float = (ground - foot.y) * n.y
		travel[i] = clampf(press, 0.0, REST)
		if press <= 0.0 or press > 0.7 or up.dot(n) < 0.35:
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
		var drive := -roll * 14.0
		if i >= 2 and throttle != 0.0:
			var target := push if throttle > 0.0 else 2600.0
			var top := 1.0 if throttle > 0.0 or speed > -9.0 else 0.0
			drive += throttle * minf(target, strength / maxf(absf(speed), 1.0)) * top * (boost if throttle > 0.0 else 1.0)
		if brake > 0.0:
			drive -= clampf(roll * 2600.0, -1.0, 1.0) * minf(absf(roll) * MASS * 0.25 / dt, 4600.0) * brake
		elif throttle == 0.0 and absf(speed) < 0.6:
			drive -= roll * 1800.0
		var tyre := ahead * drive - side * v.dot(side) * SIDE_STIFF
		tyre = tyre.limit_length(load * GRIP)
		force += n * load + tyre
		torque += at.cross(n * load) + (at + up * 0.38).cross(tyre)
	if grounded == 0 and not tumbling:
		# in the air the car levels itself, so a fair throw always lands on its wheels
		torque += up.cross(Vector3.UP) * 9000.0 - spin * 2600.0
	elif grounded >= 2:
		if balance > 0.0:
			torque += up.cross(Vector3.UP) * balance
		tumbling = false
		torque -= spin * Vector3(500, 900, 500)
	vel += force / MASS * dt
	spin += rot * ((rot.transposed() * torque) / inertia) * dt
	spin = spin.limit_length(12.0)
	_hull(dt)
	_walls()
	var was := pos.y
	pos += vel * dt
	_stay_above(was)
	var turn := spin.length()
	if turn > 0.00001:
		rot = (Basis(spin / turn, turn * dt) * rot).orthonormalized()


## Whatever happens, the middle of the car never goes through a floor it was above.
func _stay_above(was: float) -> void:
	var top := maxf(was, pos.y)
	var ground: float = world.floor_at(pos.x, pos.z, top) if world.has_method("floor_at") else world.height(pos.x, pos.z)
	if pos.y < ground + 0.15:
		pos.y = ground + 0.15
		vel.y = maxf(vel.y, 0.0)


## Ground, ramp or roof, whichever the wheel can really be standing on.
func _ground(p: Vector3) -> float:
	return world.floor_at(p.x, p.z, p.y + 0.7) if world.has_method("floor_at") else world.height(p.x, p.z)


func _hull(_dt: float) -> void: # roof and corners against the ground
	# Work every corner out first and apply them together: one after the other
	# would push the car sideways when both front corners touch a ramp at once.
	var arms: Array[Vector3] = []
	var kicks: Array[Vector3] = []
	for x: float in [-1.0, 1.0]:
		for y: float in [-0.45, 1.6]:
			for z: float in [-1.0, 1.0]:
				var arm := rot * (hull * Vector3(x, y, z))
				var p := pos + arm
				var deep: float = _ground(p) - p.y
				if deep <= 0.0 or deep > 0.7:
					continue
				var n: Vector3 = world.normal(p.x, p.z)
				var v := vel + spin.cross(arm)
				var hit := v.dot(n)
				var j := maxf(0.0, -hit * 1.1 + minf(deep * 6.0, 2.0)) / _give(arm, n)
				var slide := v - n * hit
				var rough := 0.6 if y > 0.0 else 0.08 # the roof scrapes, the smooth floor glides
				var rub := minf(slide.length() / _give(arm, slide.normalized()), j * rough) if slide.length() > 0.01 else 0.0
				arms.append(arm)
				kicks.append(n * j - slide.normalized() * rub)
	for i in arms.size():
		_kick(arms[i], kicks[i] / maxf(1.0, arms.size() * 0.5))


func _walls() -> void:
	for wall: AABB in world.walls_near(pos):
		for b in bumpers:
			var arm := rot * b
			var c := pos + arm
			if c.y > wall.end.y + 0.3 or c.y + 0.6 < wall.position.y: # driving on the roof, or under it
				continue
			var near := c.clamp(wall.position, wall.end)
			var away := c - near
			var gap := away.length()
			if gap >= reach:
				continue
			var n: Vector3
			var deep: float
			if gap > 0.0001:
				n = away / gap
				deep = reach - gap
			else: # centre is inside: leave by the closest side face
				var l := c.x - wall.position.x
				var r := wall.end.x - c.x
				var f := c.z - wall.position.z
				var k := wall.end.z - c.z
				var m := minf(minf(l, r), minf(f, k))
				n = Vector3.LEFT if m == l else Vector3.RIGHT if m == r else Vector3.FORWARD if m == f else Vector3.BACK
				deep = reach + m
			pos += n * deep
			var v := vel + spin.cross(arm)
			var hit := v.dot(n)
			if hit < 0.0:
				hit_hard = maxf(hit_hard, -hit)
				_kick(arm, n * (-hit * 1.18 / _give(arm, n)))


func _give(arm: Vector3, n: Vector3) -> float:
	var t := rot.transposed() * arm.cross(n)
	return 1.0 / MASS + n.dot((rot * (t / inertia)).cross(arm))


func _kick(arm: Vector3, impulse: Vector3) -> void:
	vel += impulse / MASS
	spin += rot * ((rot.transposed() * arm.cross(impulse)) / inertia)


func state() -> Dictionary:
	return {
		"pos": pos - rot.y * lift, "basis": rot, "velocity": vel,
		"wheels_on_ground": grounded, "upside_down": rot.y.y < 0.0, "steer": steer, "travel": travel,
	}
