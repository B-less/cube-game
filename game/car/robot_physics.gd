class_name RobotPhysics
extends RefCounted
## Eight metres of robot on foot. It turns to face where the stick points, steps over
## parked cars and fences, jumps, and cannot push through houses.

const GRAVITY := 20.0
const WALK := 11.5
const GIRTH := 1.75
const STEP := 2.6 # anything lower than this is stepped over

var world: Object
var pos := Vector3.ZERO
var rot := Basis.IDENTITY
var vel := Vector3.ZERO
var steer := 0.0
var grounded := 0
var tumbling := false
var travel := PackedFloat32Array([0, 0, 0, 0])
var lift := 0.05
var yaw := 0.0
var walk := 0.0 # distance walked, drives the legs
var landed_hard := 0.0


func setup(p_world: Object) -> void:
	world = p_world


func place(at: Vector3, p_yaw: float) -> void:
	pos = at + Vector3.UP * lift
	yaw = p_yaw
	rot = Basis(Vector3.UP, yaw)
	vel = Vector3.ZERO
	walk = 0.0


func throw_from(from: Vector3, p_yaw: float, power: float, runner: Vector3) -> void:
	place(from, p_yaw)
	vel = rot.z * (4.5 + power * 9.0) + runner.slide(Vector3.UP) * 0.5 + Vector3.UP * (4.5 + power * 2.0)


func step(dt: float, input: Dictionary) -> void:
	var way: Vector3 = input.get("way", Vector3.ZERO)
	var ground: float = world.floor_at(pos.x, pos.z, pos.y + 1.4)
	var on := pos.y <= ground + 0.06
	var flat := Vector3(vel.x, 0, vel.z)
	if way.length() > 0.1:
		yaw = lerp_angle(yaw, atan2(way.x, way.z), 1.0 - exp(-3.4 * dt))
		var facing := maxf(0.0, Vector3(sin(yaw), 0, cos(yaw)).dot(way.normalized()))
		flat = flat.lerp(Vector3(sin(yaw), 0, cos(yaw)) * WALK * way.limit_length(1.0).length() * facing, 1.0 - exp(-(3.0 if on else 0.6) * dt))
	elif on:
		flat *= exp(-4.5 * dt)
	rot = Basis(Vector3.UP, yaw)
	if on and input.get("jump", false):
		vel.y = 14.5
		on = false
	vel = Vector3(flat.x, vel.y - GRAVITY * dt, flat.z)
	pos += vel * dt
	landed_hard = 0.0
	if on:
		walk += flat.length() * dt
	for w: AABB in world.walls_near(pos):
		if w.end.y <= pos.y + STEP or w.position.y > pos.y + 7.5 or minf(w.size.x, w.size.z) < 1.0:
			continue
		var near := Vector3(clampf(pos.x, w.position.x, w.end.x), 0, clampf(pos.z, w.position.z, w.end.z))
		var away := Vector3(pos.x - near.x, 0, pos.z - near.z)
		var gap := away.length()
		if gap < GIRTH and gap > 0.001:
			pos += away / gap * (GIRTH - gap)
			var into := vel.dot(away / gap)
			if into < 0.0:
				vel -= away / gap * into
	ground = world.floor_at(pos.x, pos.z, pos.y - minf(vel.y * dt, 0.0) + 1.4)
	grounded = 0
	if pos.y <= ground:
		if vel.y < -6.0:
			landed_hard = -vel.y
		pos.y = lerpf(pos.y, ground, 1.0 - exp(-14.0 * dt)) if ground - pos.y < 1.4 and vel.y > -4.0 else ground
		vel.y = maxf(vel.y, 0.0)
		grounded = 4


func state() -> Dictionary:
	return {"pos": pos, "basis": rot, "velocity": vel, "wheels_on_ground": grounded,
		"upside_down": false, "steer": 0.0, "travel": travel, "walk": walk}
