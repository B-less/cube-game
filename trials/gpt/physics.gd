extends RefCounted
## Arcade bicycle model. Keep the road contact point separate from the visual
## roll so a failed throw can skid on its roof without burying the car.

const GRAVITY := 11.5
const WHEELBASE := 2.82
const HALF_LENGTH := 2.35
const HALF_WIDTH := 1.06
const ROOF := 1.27
const TRAVEL := 0.22
const TYRES := [Vector3(-0.88, 0, 1.44), Vector3(0.88, 0, 1.44),
		Vector3(-0.88, 0, -1.38), Vector3(0.88, 0, -1.38)]

var _world
var _p := Vector3.ZERO
var _v := Vector3.ZERO
var _yaw := 0.0
var _steering := 0.0
var _up := Vector3.UP
var _grounded := false
var _wheels := 0
var _overthrown := false
var _roll := 0.0
var _flight := 0.0
var _roll_time := 1.0
var _leaving: Array[AABB] = []


func setup(world) -> void:
	_world = world


func place(at: Vector3, yaw: float) -> void:
	_p = at
	_leaving.clear()
	_v = Vector3.ZERO
	_yaw = yaw
	_steering = 0.0
	_overthrown = false
	_roll = 0.0
	_flight = 0.0
	_up = Vector3.UP
	_grounded = false
	_wheels = 0
	_contact(_world.walls_near(_p), _p, 0.0)


func throw_from(from: Vector3, yaw: float, power: float, runner_velocity: Vector3) -> void:
	place(from, yaw)
	var charge := clampf(power, 0.0, 1.0)
	# Retain a sidestep as well as a sprint. Aim across an alley by strafing.
	_v = _forward() * (3.6 + 8.5 * charge) + runner_velocity.slide(Vector3.UP) * 0.8
	_v.y = 5.1 + 2.7 * charge
	_grounded = false
	_wheels = 0
	_overthrown = charge > 0.93
	# Finish the half-roll before impact even for a throw from street level.
	_roll_time = 1.6 * _v.y / GRAVITY


func _forward() -> Vector3:
	return Vector3(sin(_yaw), 0.0, cos(_yaw))


func _orientation() -> Basis:
	var right := _up.cross(_forward()).normalized()
	return Basis(right, _up, right.cross(_up))


func state() -> Dictionary:
	var basis := _orientation()
	# Rotate about the middle of the shell, not about its tyre contact patch.
	var offset := _up * (ROOF * 0.5)
	if _roll != 0.0:
		basis = basis * Basis(Vector3.BACK, _roll)
	return {"pos": _p + offset - basis.y * (ROOF * 0.5), "basis": basis,
		"velocity": _v, "wheels_on_ground": _wheels, "upside_down": basis.y.y < 0.0}


func step(dt: float, input: Dictionary) -> void:
	if dt <= 0.0 or not is_finite(dt):
		return
	var throttle := clampf(input.get("throttle", 0.0), -1.0, 1.0)
	var steer := clampf(input.get("steer", 0.0), -1.0, 1.0)
	var brake := clampf(input.get("brake", 0.0), 0.0, 1.0)
	# Never skip a wall on a long phone frame or a fast throw.
	var count := maxi(1, ceili(dt * maxf(60.0, _v.length() / 0.8)))
	var h := dt / count
	for i in count:
		if _grounded:
			_drive(h, throttle, steer, brake)
		else:
			_flight += h
			if _overthrown:
				_roll = PI * smoothstep(0.0, _roll_time, _flight)
			else:
				# A little air control can line up a catch, without adding speed.
				_yaw -= steer * 0.85 * h
				_up = _up.lerp(Vector3.UP, 1.0 - exp(-4.0 * h)).normalized()
		var old := _p
		_p += _v * h
		if not _grounded:
			_p.y -= 0.5 * GRAVITY * h * h
			_v.y -= GRAVITY * h
		var walls: Array = _world.walls_near(_p)
		_resolve_sides(walls, old)
		_contact(walls, old, h)


func _drive(dt: float, throttle: float, steer: float, brake: float) -> void:
	if _overthrown:
		_v = _v.move_toward(Vector3.ZERO, 14.0 * dt)
		return
	var axis := _forward()
	var side := Vector3(axis.z, 0, -axis.x)
	var speed := _v.dot(axis)
	var slip := _v.dot(side)
	_steering = lerpf(_steering, steer, 1.0 - exp(-10.0 * dt))
	# Bicycle steering at walking pace, grip-limited yaw at high speed.
	var yaw_rate := speed * tan(0.34 * _steering) / WHEELBASE
	var limit := 16.0 / maxf(1.0, absf(speed))
	_yaw -= clampf(yaw_rate, -limit, limit) * dt
	var acceleration := 9.0 if throttle > 0.0 else 6.0
	if throttle * speed < 0.0:
		acceleration = 13.0
	var slope := GRAVITY * _up.dot(axis)
	speed += (throttle * acceleration * (1.0 - brake) + slope) * dt
	var drag := 0.85 + 0.0039 * speed * speed
	speed = move_toward(speed, 0.0, (drag + 11.8 * brake) * dt)
	speed = clampf(speed, -12.0, 46.0)
	# Keep some lateral momentum through a turn. Braking shortens the slide.
	var flat := axis * speed + side * slip
	var f := _forward()
	var lateral := flat - f * flat.dot(f)
	_v = flat - lateral * (1.0 - exp(-(8.0 + 4.0 * brake) * dt))
	_v.y = -_v.dot(_up) / maxf(0.25, _up.y)


func _resolve_sides(walls: Array, old: Vector3) -> void:
	# Clear the tail past a roof edge without a sideways pop as the car falls.
	for i in range(_leaving.size() - 1, -1, -1):
		if not _leaving[i].grow(3.0).has_point(_p):
			_leaving.remove_at(i)
	if walls.is_empty():
		return
	var f := _forward().abs()
	var ext := Vector2(f.x * HALF_LENGTH + f.z * HALF_WIDTH, f.z * HALF_LENGTH + f.x * HALF_WIDTH)
	for box: AABB in walls:
		if _leaving.has(box):
			continue
		if old.y >= box.end.y - 0.002 and _p.y < box.end.y and not box.has_point(_p):
			_leaving.append(box)
			continue
		if old.y >= box.end.y - 0.002 or _p.y >= box.end.y or _p.y + ROOF <= box.position.y:
			continue
		var center := box.get_center()
		var dx := _p.x - center.x
		var dz := _p.z - center.z
		var x_depth := ext.x + box.size.x * 0.5 - absf(dx)
		var z_depth := ext.y + box.size.z * 0.5 - absf(dz)
		if minf(x_depth, z_depth) <= 0.0:
			continue
		# The nose is above a roof before the rear tyres leave its ramp.
		var edge := Vector3(clampf(_p.x, box.position.x, box.end.x), 0.0,
				clampf(_p.z, box.position.z, box.end.z))
		var inside := edge.lerp(_p, 0.01)
		if _grounded and _p.y > 0.0 and _world.height(inside.x, inside.z) >= box.end.y - 0.05:
			continue
		var n := Vector3.RIGHT if x_depth < z_depth else Vector3.BACK
		if (_p - center).dot(n) < 0.0:
			n = -n
		_p += n * (minf(x_depth, z_depth) + 0.001)
		var inward := _v.dot(n)
		if inward < 0.0:
			_v -= n * inward * 1.12


# The viewer exposes roofs as wall tops, not through height(). A descending
# car may land on one, while a car at street level cannot climb its face.
func _floor_at(point: Vector3, walls: Array, ceiling: float) -> float:
	var ground: float = _world.height(point.x, point.z)
	for b: AABB in walls:
		if b.end.y <= ceiling and b.end.y > ground and point.x >= b.position.x and point.x <= b.end.x \
				and point.z >= b.position.z and point.z <= b.end.z:
			ground = b.end.y
	return ground


func _contact(walls: Array, old: Vector3, dt: float) -> void:
	var ceiling := maxf(old.y, _p.y) + 0.025
	var surface := _floor_at(_p, walls, ceiling)
	# Follow small road ripples but preserve the launch velocity over a lip.
	var tolerance := TRAVEL if _grounded else 0.001
	var crest := _grounded and _v.y > 2.0 and surface >= old.y - 0.01 and _p.y > surface + 0.005
	if crest or _p.y > surface + tolerance or (not _grounded and _v.y > 0.0):
		_grounded = false
		_wheels = 0
		return
	_p.y = surface
	var n: Vector3 = _world.normal(_p.x, _p.z)
	if surface > _world.height(_p.x, _p.z) + 0.01:
		n = Vector3.UP
	if not _grounded:
		_up = n
		if _overthrown:
			_roll = PI
	else:
		_up = _up.lerp(n, 1.0 - exp(-22.0 * dt)).normalized()
	_grounded = true
	_v.y = -_v.slide(Vector3.UP).dot(n) / maxf(0.25, n.y)
	_wheels = 0
	if not _overthrown:
		var chassis := _orientation()
		for tyre: Vector3 in TYRES:
			var point := _p + chassis * tyre
			if absf(point.y - _floor_at(point, walls, ceiling)) <= TRAVEL:
				_wheels += 1
