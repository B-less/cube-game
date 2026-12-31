class_name GliderPhysics
extends RefCounted
## Flight made simple for two thumbs. Push the stick up to dive and gain speed, pull it
## down to climb and lose it, sideways to bank. Hands off, it glides gently down.

const GRAVITY := 17.0
const CRUISE := 19.0
const STALL := 9.0

var world: Object
var pos := Vector3.ZERO
var rot := Basis.IDENTITY
var vel := Vector3.ZERO
var steer := 0.0
var grounded := 0
var tumbling := false
var travel := PackedFloat32Array([0, 0, 0, 0])
var lift := 0.62
var yaw := 0.0
var pitch := 0.0
var bank := 0.0
var flying := false
var crashed := false


func setup(p_world: Object) -> void:
	world = p_world


func place(at: Vector3, p_yaw: float) -> void:
	pos = at + Vector3.UP * lift
	yaw = p_yaw
	pitch = 0.0
	bank = 0.0
	vel = Vector3.ZERO
	flying = false
	crashed = false
	grounded = 0
	_turn()


## It falls beside the runner at the same pace, so it can be caught in mid-air.
func throw_from(from: Vector3, p_yaw: float, power: float, runner: Vector3) -> void:
	place(from - Vector3.UP * lift, p_yaw)
	vel = Vector3(runner.x, minf(runner.y, 0.0), runner.z) + rot.z * (2.0 + power * 3.0) + Vector3.UP * 2.2


## The pilot is in: catapult off the ground, or level out of a fall.
func launch(from_ground: bool) -> void:
	flying = true
	var ahead := maxf(Vector2(vel.x, vel.z).length(), 21.0)
	pitch = 0.42 if from_ground else 0.0
	_turn()
	vel = rot.z * ahead + Vector3.UP * (3.0 if from_ground else 0.0)


func _turn() -> void:
	rot = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -pitch) * Basis(Vector3.BACK, bank)


func step(dt: float, input: Dictionary) -> void:
	var ground: float = world.floor_at(pos.x, pos.z, pos.y + 0.4) + lift
	if not flying:
		vel.y -= GRAVITY * dt
		pos += vel * dt
		grounded = 0
		if pos.y <= ground:
			pos.y = ground
			vel = vel.lerp(Vector3.ZERO, 1.0 - exp(-7.0 * dt))
			vel.y = 0.0
			grounded = 4
		_walls()
		return
	var stick_x: float = input.get("steer", 0.0)
	var stick_y: float = input.get("stick", 0.0)
	var speed := vel.length()
	steer = stick_x
	bank = lerpf(bank, stick_x * 0.95, 1.0 - exp(-3.6 * dt))
	yaw -= sin(bank) * 1.35 * clampf(speed / CRUISE, 0.5, 1.4) * dt
	var want := -0.055 - stick_y * (0.62 if stick_y > 0.0 else 0.50)
	if speed < STALL + 3.0: # too slow to climb: the nose drops by itself
		want = minf(want, lerpf(-0.75, 0.1, clampf((speed - STALL) / 3.0, 0.0, 1.0)))
	pitch = lerpf(pitch, want, 1.0 - exp(-2.6 * dt))
	_turn()
	# height turns into speed and back, the fans add a little
	speed += (-sin(pitch) * GRAVITY * 0.78 + (CRUISE - speed) * 0.16) * dt
	speed = clampf(speed, 6.0, 46.0)
	vel = vel.lerp(rot.z * speed, 1.0 - exp(-5.5 * dt))
	pos += vel * dt
	grounded = 0
	if _walls():
		crashed = true
	if pos.y <= ground:
		pos.y = ground
		grounded = 4
		vel.y = maxf(vel.y, 0.0)
		speed = vel.length()
		vel *= exp(-0.9 * dt)
		if speed < 11.0 or pitch < -0.35:
			flying = false


func _walls() -> bool:
	var hit := false
	for w: AABB in world.walls_near(pos):
		if pos.y - 0.3 > w.end.y or pos.y + 1.2 < w.position.y:
			continue
		var near := Vector3(clampf(pos.x, w.position.x, w.end.x), pos.y, clampf(pos.z, w.position.z, w.end.z))
		var away := pos - near
		var gap := away.length()
		if gap >= 1.1:
			continue
		var n := away / gap if gap > 0.001 else -rot.z
		pos += n * (1.1 - gap)
		var into := vel.dot(n)
		if into < 0.0:
			vel -= n * into * 1.3
			hit = hit or into < -7.0
	return hit


func state() -> Dictionary:
	return {"pos": pos - rot.y * lift, "basis": rot, "velocity": vel, "wheels_on_ground": grounded,
		"upside_down": false, "steer": steer, "travel": travel, "walk": 0.0}
