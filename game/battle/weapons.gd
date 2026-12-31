class_name Weapons
extends Node3D
## The four weapons a cube can unfold into: what they do, and how they look in the hand.
## BattleView says where the player aims and whether Fire is held. This decides what is
## hit and tells Shards or Duel, who own the things that can be hurt.

## damage: of one pellet. rate: shots a second. spread: in degrees. full: metres with full
## damage, falling to `least` of it at `far`. hold, turn: where it sits in the player's view.
## sights: how high above the hand the player looks along it.
const SPECS := {
	"snap": {"damage": 11.0, "rate": 7.5, "pellets": 1, "spread": 1.1, "sighted": 0.25, "full": 45.0, "far": 120.0, "least": 0.55, "kick": 0.6,
		"hold": Vector3(0.190, -0.185, -0.41), "turn": Vector3(0.02, 0.07, 0.0), "muzzle": Vector3(0, 0.074, 0.355), "sights": 0.131},
	"scatter": {"damage": 9.0, "rate": 1.25, "pellets": 9, "spread": 4.6, "sighted": 3.2, "full": 9.0, "far": 34.0, "least": 0.12, "kick": 1.7,
		"hold": Vector3(0.190, -0.185, -0.44), "turn": Vector3(0.02, 0.07, 0.0), "muzzle": Vector3(0, 0.082, 0.415), "sights": 0.112},
	"needle": {"damage": 78.0, "rate": 0.72, "pellets": 1, "spread": 1.7, "sighted": 0.0, "full": 400.0, "far": 400.0, "least": 1.0, "kick": 2.0,
		"hold": Vector3(0.190, -0.185, -0.42), "turn": Vector3(0.02, 0.06, 0.0), "muzzle": Vector3(0, 0.072, 0.860), "sights": 0.130},
	"breaker": {"damage": 62.0, "rate": 1.15, "pellets": 0, "spread": 0.0, "sighted": 0.0, "full": 3.6, "far": 3.6, "least": 1.0, "kick": 0.0,
		"hold": Vector3(0.290, -0.350, -0.52), "turn": Vector3(1.02, 0.32, 0.16), "muzzle": Vector3(0, 0, 0.5)},
}
const SWING := 0.17 # seconds until the hammer lands
const MODELS := {
	"snap": preload("res://assets/weapons/snap.glb"),
	"scatter": preload("res://assets/weapons/scatter.glb"),
	"needle": preload("res://assets/weapons/needle.glb"),
	"breaker": preload("res://assets/weapons/breaker.glb"),
}

## Which arm of tools/make_arms.py holds it, and where.
const HOLDS := {
	"snap": {"right": ["trigger", Vector3(0, 0.024, 0.022)], "left": ["grip", Vector3(0, 0.034, 0.145)]},
	"scatter": {"right": ["trigger", Vector3(0, 0.012, -0.072)], "left": ["cradle", Vector3(0, -0.010, 0.225)]},
	"needle": {"right": ["trigger", Vector3(0, 0.020, -0.008)], "left": ["cradle", Vector3(0, 0.026, 0.215)]},
	"breaker": {"right": ["fist_r", Vector3(0, 0, -0.01)], "left": ["fist_l", Vector3(0, 0, -0.46)]},
}

static var _skin: ShaderMaterial

var g: Node
var view: BattleView
var fight: Fight
var combat: Combat
var _mine := {} # id -> the model in the player's own view
var _arms := {} # pose -> model
var _flash := MeshInstance3D.new()
var _core := MeshInstance3D.new() # the cube a weapon unfolds from
var _held := ""
var _open := 1.0 # how far it is unfolded
var _wait := 0.0
var _swing := -1.0 # seconds since the hammer started
var _flash_t := 0.0


static func skin() -> ShaderMaterial:
	if _skin == null:
		_skin = ShaderMaterial.new()
		_skin.shader = preload("gun.gdshader")
		_skin.set_shader_parameter("surfaces", load("res://assets/real/surfaces.webp"))
		_skin.set_shader_parameter("relief", load("res://assets/real/relief.webp"))
	return _skin


## near: every screw, for the one who holds it. Otherwise a lighter copy, for all the others.
static func model(id: String, near := false) -> MeshInstance3D:
	var scene: Node = (MODELS[id] as PackedScene).instantiate()
	var m := MeshInstance3D.new()
	m.mesh = (scene.find_child("near" if near else "far", true, false) as MeshInstance3D).mesh
	m.material_override = skin()
	scene.free()
	return m


func setup(p_combat: Combat) -> void:
	combat = p_combat
	g = combat.g
	view = g.battle
	fight = view.fight
	skin().set_shader_parameter("noise", g.look._fine)
	for id: String in SPECS:
		var m := model(id, true)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		view.rig.add_child(m)
		_mine[id] = m
	var cloth := ShaderMaterial.new()
	cloth.shader = preload("hand.gdshader")
	cloth.set_shader_parameter("surfaces", load("res://assets/real/surfaces.webp"))
	cloth.set_shader_parameter("relief", load("res://assets/real/relief.webp"))
	cloth.set_shader_parameter("noise", g.look._fine)
	var scene: Node = (load("res://assets/battle/arms.glb") as PackedScene).instantiate()
	for from: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var arm := MeshInstance3D.new()
		arm.mesh = from.mesh
		arm.material_override = cloth
		arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.rig.add_child(arm)
		_arms[String(from.name)] = arm
	scene.free()
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.95, 0.7)
	_core.mesh = BoxMesh.new()
	(_core.mesh as BoxMesh).size = Vector3.ONE * 0.11
	_core.material_override = glow
	_flash.mesh = QuadMesh.new()
	var powder := ShaderMaterial.new()
	powder.shader = preload("flash.gdshader")
	_flash.material_override = powder
	for m: MeshInstance3D in [_flash, _core]:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		view.rig.add_child(m)
	(_core.material_override as StandardMaterial3D).albedo_color = Color(0.75, 1.0, 0.25)


func reset() -> void:
	_wait = 0.0
	_swing = -1.0
	_held = ""


func frame(dt: float) -> void:
	var id := fight.weapon
	var spec: Dictionary = SPECS[id]
	if id != _held: # the cube folds and opens as something else
		_held = id
		_open = 0.0
		_swing = -1.0
		_wait = maxf(_wait, 0.32)
		g.sounds.play("draw", -7.0)
	_open = move_toward(_open, 1.0, dt / 0.3)
	_wait = maxf(0.0, _wait - dt * fight.boost("rate"))
	var gap: float = 1.0 / spec.rate
	fight.charge = 1.0 - clampf(_wait / gap, 0.0, 1.0)
	if _swing >= 0.0:
		var was := _swing
		_swing += dt
		if was < SWING and _swing >= SWING and fight.standing():
			_slam(spec)
		if _swing > 0.55:
			_swing = -1.0
	if view.trigger and _wait <= 0.0 and _open >= 1.0 and view.foot and g.it == g.It.POCKET:
		_wait = gap
		if id == "breaker":
			_swing = 0.0
			g.runner.play("swing")
			g.sounds.play("swing", -5.0, randf_range(0.95, 1.05))
		else:
			_fire(id, spec)
	_draw_mine(id, spec, dt)


func _fire(id: String, spec: Dictionary) -> void:
	var eye: Vector3 = view.eye
	var ahead: Vector3 = view.direction
	var muzzle := _muzzle(id, spec)
	var spread := deg_to_rad(spec.sighted if view.sighted else spec.spread)
	if not view.sighted:
		spread *= 1.0 + minf(Vector2(g.vel.x, g.vel.z).length() / 10.0, 1.0) * 0.6
	var sum := {} # what was hit -> {damage, at}
	for i: int in spec.pellets:
		var way := scatter(ahead, spread)
		var hit := combat.trace(eye, way, spec.far, true)
		if hit.what != "":
			var far: float = eye.distance_to(hit.at)
			var d: float = spec.damage * fight.boost("damage") * lerpf(1.0, spec.least, clampf((far - spec.full) / maxf(spec.far - spec.full, 0.01), 0.0, 1.0))
			var key := "%s %d" % [hit.what, hit.id]
			if not sum.has(key):
				sum[key] = {"what": hit.what, "id": hit.id, "at": hit.at, "damage": 0.0}
			sum[key].damage += d
		elif hit.solid and i % 3 == 0:
			g._spark(hit.at - way * 0.06, 0.12)
			if i == 0:
				g.sounds.play("impact", -9.0 - minf(eye.distance_to(hit.at) * 0.3, 24.0), randf_range(0.9, 1.1))
		if i < 3 or i % 3 == 0:
			fight.shot.emit(muzzle, hit.at, id, "me")
		if i == 0:
			combat.duel.shot(muzzle, hit.at, id)
	for key: String in sum:
		combat.strike(sum[key].what, sum[key].id, sum[key].damage, sum[key].at, id)
	view.spent = 0.14
	view.recoil = spec.kick
	_flash_t = 0.045
	(_flash.material_override as ShaderMaterial).set_shader_parameter("roll", randf() * TAU)
	g.runner.play("fire")
	g.sounds.play("shot_" + id, -6.0, randf_range(0.96, 1.05))
	if id != "snap":
		Input.vibrate_handheld(22)


func _slam(spec: Dictionary) -> void:
	var eye: Vector3 = view.eye
	var at := eye + view.direction * 2.0
	var any := false
	for t: Dictionary in combat.targets():
		var to: Vector3 = t.at - eye
		if to.length() - t.size < spec.far and (to.length() < 1.2 or to.normalized().dot(view.direction) > 0.45) and not combat.blocked(eye, t.at):
			combat.strike(t.what, t.id, spec.damage * fight.boost("damage"), t.at, "breaker")
			any = true
	combat.duel.shot(at, at + Vector3.UP * 0.1, "breaker")
	g._spark(at + Vector3.DOWN * 0.7, 0.8 if any else 0.35)
	g.sounds.play("slam", -3.0 if any else -8.0)
	view.spent = 0.14
	view.recoil = 1.4
	Input.vibrate_handheld(50 if any else 20)


static func scatter(ahead: Vector3, angle: float) -> Vector3:
	if angle <= 0.0:
		return ahead
	var side := ahead.cross(Vector3.UP if absf(ahead.y) < 0.95 else Vector3.RIGHT).normalized()
	var r := sqrt(randf()) * tan(angle)
	var a := randf() * TAU
	return (ahead + side * cos(a) * r + side.cross(ahead) * sin(a) * r).normalized()


func _muzzle(id: String, spec: Dictionary) -> Vector3:
	if view.first:
		return (_mine[id] as MeshInstance3D).global_transform * (spec.muzzle as Vector3)
	return g.runner.weapon_at(spec.muzzle)


func _draw_mine(id: String, spec: Dictionary, dt: float) -> void:
	_flash_t = maxf(0.0, _flash_t - dt)
	for k: String in _mine:
		_mine[k].visible = k == id and _open > 0.3
	var m: MeshInstance3D = _mine[id]
	var turn: Vector3 = spec.turn
	var at: Vector3 = spec.hold
	if view.sighted and id != "breaker": # bring it to the middle
		at = Vector3(0.0, -spec.sights - 0.072, at.z + 0.02) # the eye looks through the sight. BattleView lifts the rig by 0.072
		turn = Vector3.ZERO
	if _swing >= 0.0:
		var k := smoothstep(0.0, SWING, _swing) if _swing < SWING else 1.0 - smoothstep(SWING + 0.08, 0.55, _swing)
		turn.x -= 1.75 * k
		at += Vector3(-0.12, 0.10, -0.14) * k
	m.transform = Transform3D(Basis(Vector3.UP, PI) * Basis.from_euler(Vector3(-turn.x, turn.y, turn.z)), at)
	var holds: Dictionary = HOLDS[id]
	for pose: String in _arms:
		_arms[pose].visible = pose == holds.right[0] or pose == holds.left[0]
	for hand: Array in holds.values():
		(_arms[hand[0]] as Node3D).transform = m.transform.translated_local(hand[1])
	var size := smoothstep(0.3, 1.0, _open)
	m.scale = Vector3(0.4 + 0.6 * size, 0.4 + 0.6 * size, maxf(0.05, size))
	_core.visible = _open < 0.75
	_core.position = at + Vector3(0, 0.05, 0)
	_core.rotation = Vector3(_open * 5.0, _open * 7.0, 0)
	_core.scale = Vector3.ONE * (1.1 - _open)
	_flash.visible = _flash_t > 0.0
	_flash.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (0.30 + randf() * 0.10) * (1.6 if id != "snap" else 1.0)), m.transform * (spec.muzzle + Vector3(0, 0, 0.03)))
