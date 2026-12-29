class_name Portal
extends Node3D
## Two gates of floating cubes: one in the city near the start, one on the Breakfield.
## Walk or drive into one to come out at the other.

const CITY := Vector3(-88.0, 0.0, -132.0)
const FIELD := Vector2(-124.0, 98.0) # from the middle of the island
const HIGH := 2.7 # of the centre
const RING := 2.6

var g: Node
var gates: Array[Dictionary] = []
var _rest := 0.0 # seconds before a gate works again
var _flash := ColorRect.new()
var _time := 0.0


func setup(game: Node) -> void:
	g = game
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1.0, 0.82, 0.6, 0.0)
	layer.add_child(_flash)
	_gate(CITY, PI / 2.0, "THE BREAKFIELD", Color(1.0, 0.45, 0.12), Color(0.45, 0.05, 0.30))
	_gate(Breakfield.at(FIELD), PI / 2.0, "CITY", Color(0.25, 0.95, 1.0), Color(0.10, 0.12, 0.55))


func _gate(at: Vector3, turn: float, words: String, near: Color, far: Color) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = turn
	add_child(n)
	var cubes := MultiMesh.new()
	cubes.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.44
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.07, 0.07, 0.11)
	mat.metallic = 0.3
	mat.roughness = 0.4
	mat.emission_enabled = true
	mat.emission = near
	mat.emission_energy_multiplier = 0.35
	box.material = mat
	cubes.mesh = box
	cubes.instance_count = 26
	var ring := MultiMeshInstance3D.new()
	ring.multimesh = cubes
	ring.custom_aabb = AABB(Vector3(-4, -1, -2), Vector3(8, 8, 4))
	ring.visibility_range_end = 260.0
	n.add_child(ring)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * RING * 2.0
	var light := ShaderMaterial.new()
	light.shader = preload("res://game/battle/portal.gdshader")
	light.set_shader_parameter("near_color", near)
	light.set_shader_parameter("far_color", far)
	quad.material = light
	var sheet := MeshInstance3D.new()
	sheet.mesh = quad
	sheet.position.y = HIGH
	sheet.visibility_range_end = 260.0
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(sheet)
	var sign_ := Label3D.new()
	sign_.text = words
	sign_.font = Hud.FONT
	sign_.font_size = 96
	sign_.pixel_size = 0.0075
	sign_.outline_size = 18
	sign_.modulate = near.lightened(0.45)
	sign_.position.y = HIGH + RING + 0.75
	sign_.double_sided = true
	sign_.visibility_range_end = 120.0
	n.add_child(sign_)
	gates.append({"at": at, "turn": turn, "cubes": cubes})


func frame(dt: float) -> void:
	_time += dt
	_rest = maxf(0.0, _rest - dt)
	_flash.color.a = move_toward(_flash.color.a, 0.0, dt * 1.7)
	for gate in gates:
		if gate.at.distance_to(g.cam.position) < 260.0:
			_turn(gate.cubes)
	if _rest > 0.0 or not g.me in [g.Me.FOOT, g.Me.DRIVE] or g.battle.fight.out > 0.0:
		return
	var p: Vector3 = g.body.pos if g.me == g.Me.DRIVE else g.pos + Vector3.UP
	for i in 2:
		var to: Vector3 = Basis(Vector3.UP, -gates[i].turn) * (p - gates[i].at - Vector3.UP * HIGH)
		if absf(to.z) < (2.6 if g.me == g.Me.DRIVE else 0.75) and Vector2(to.x, to.y).length() < RING + 0.2:
			travel(i == 0)
			return


func _turn(cubes: MultiMesh) -> void:
	for i in cubes.instance_count:
		var a := TAU * i / cubes.instance_count + _time * 0.22
		var r := RING + 0.18 + 0.12 * sin(_time * 1.6 + i * 1.9)
		var size := 0.75 + 0.45 * absf(sin(i * 2.7))
		cubes.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(_time * 0.5 + i, a, _time * 0.3 + i * 0.7)).scaled(Vector3.ONE * size), Vector3(cos(a) * r, HIGH + sin(a) * r, 0)))


## Out at the other gate, on foot and with the cube in hand.
func travel(to_field: bool) -> void:
	var gate: Dictionary = gates[1 if to_field else 0]
	var out: Vector3 = Basis(Vector3.UP, gate.turn) * Vector3.BACK # the side it faces
	g.restart()
	_rest = 1.5
	g.pos = gate.at + out * 2.6
	g.pos.y = g.world.map.floor_at(g.pos.x, g.pos.z, g.pos.y + 2.0)
	g.vel = out * 3.0
	g.yaw = atan2(out.x, out.z)
	g.cam_yaw = g.yaw
	g.cam_at = g.pos + Vector3.UP * 1.6
	g.world.focus = g.pos
	_flash.color.a = 0.5 if g.battle.reduced() else 1.0
	g.sounds.play("portal", -3.0)
	Input.vibrate_handheld(40)
	if to_field:
		g.battle.screen.note("Weapons on")
	else:
		g.hud.say("Safe in the city", "", 1.8)
