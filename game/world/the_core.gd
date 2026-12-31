class_name TheCore
extends Node3D
## The giant cube above the crossroads and the four lifts to the open deck.
## The cube comes apart and locks together again, and bursts open when the
## player throws one nearby.

const Downtown := preload("res://game/world/downtown.gd")
const BLOCK := 4.6
const HIGH := 63.0
const LOOP := 14.0
const SPEED := 13.0

var lifts: Array[Dictionary] = [] # at, y, going (-1, 0, 1), wait, held
var _map: WorldMap
var _many := MultiMesh.new()
var _cube := Node3D.new()
var _t := 0.0
var _burst := 0.0
var calm := 0.0
var _told := false


func setup(map: WorldMap, look: Look, block: Mesh) -> void:
	_map = map
	add_child(_cube)
	_cube.position.y = HIGH
	_many.transform_format = MultiMesh.TRANSFORM_3D
	_many.mesh = block
	_many.instance_count = 27
	_many.custom_aabb = AABB(Vector3.ONE * -22.0, Vector3.ONE * 44.0)
	var node := MultiMeshInstance3D.new()
	node.multimesh = _many
	_cube.add_child(node)
	# a thread of light to steer by from anywhere on the island
	var beam := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.25
	tube.bottom_radius = 0.55
	tube.height = 260.0
	tube.radial_segments = 8
	tube.cap_top = false
	tube.cap_bottom = false
	beam.mesh = tube
	beam.position.y = HIGH + 130.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.disable_fog = true
	m.albedo_color = Color(0.30, 0.75, 0.05, 0.45)
	beam.material_override = m
	add_child(beam)
	for q in 4:
		var pad := MeshInstance3D.new()
		var plate := BoxMesh.new()
		plate.size = Vector3(4.0, 0.3, 4.0)
		pad.mesh = plate
		pad.material_override = look.mats["steel"]
		var rim := MeshInstance3D.new()
		var glow := BoxMesh.new()
		glow.size = Vector3(4.2, 0.12, 4.2)
		rim.mesh = glow
		rim.material_override = look.mats["neon_lime"]
		pad.add_child(rim)
		add_child(pad)
		lifts.append({"at": Downtown.turn(q, Downtown.LIFT.x, Downtown.LIFT.y), "y": 0.3, "going": 0, "wait": 0.0, "held": false, "pad": pad})
	map.lifts = lifts
	_pose()


func use(block: Mesh) -> void:
	_many.mesh = block


func burst() -> void:
	_burst = 1.0


func _process(dt: float) -> void:
	calm = maxf(0, calm - dt)
	_t += dt * (0.12 if calm > 0 else 1.0)
	_burst = maxf(0.0, _burst - dt / 2.6)
	_pose()


func _pose() -> void:
	_cube.rotation = Vector3(0.0, _t * 0.13, 0.0)
	_cube.position.y = HIGH + sin(_t * 0.7) * 0.5
	var now := fposmod(_t, LOOP) / LOOP
	for i in 27:
		@warning_ignore("integer_division")
		var cell := Vector3(i % 3 - 1, (i / 3) % 3 - 1, i / 9 - 1)
		var late := fposmod(i * 0.618, 1.0) * 0.16
		# closed, then open one by one, then snap home one by one
		var out := smoothstep(0.30 + late, 0.46 + late, now) - smoothstep(0.62 + late, 0.70 + late, now)
		out = maxf(out, smoothstep(0.0, 0.25, _burst) * smoothstep(1.0, 0.75, _burst) * 1.5)
		if calm > 0:
			out *= smoothstep(17.0, 18.0, calm)
		var way := cell.normalized() if i != 13 else Vector3.ZERO
		var spin := Basis(Vector3(cell.z, 1.0, cell.x).normalized(), out * PI / 2.0 * (1.0 if i % 2 == 0 else -1.0))
		_many.set_instance_transform(i, Transform3D(spin, cell * BLOCK + way * out * 5.6))


## Moves the lifts, and carries the player who stands on one.
func update(g: Node, dt: float) -> void:
	var on_foot: bool = g.me == g.Me.FOOT
	for l in lifts:
		var gap := Vector2(g.pos.x - l.at.x, g.pos.z - l.at.z)
		var over := maxf(absf(gap.x), absf(gap.y)) < 2.0
		var rides: bool = on_foot and over and absf(g.pos.y - l.y) < 0.35 and g.vel.y <= 0.01
		var top := Downtown.DECK + 0.02
		if rides and not l.held:
			l.held = true
			l.wait = 0.45
			if not _told:
				_told = true
				g.hud.say("Core lift", "Stay on to ride to the top", 2.4)
		elif not over:
			l.held = false
		if l.going == 0:
			var high: bool = l.y > 20.0
			if rides and l.held and l.wait > 0.0:
				l.wait -= dt
				if l.wait <= 0.0:
					l.going = -1 if high else 1
					g.sounds.play("catch", -10.0)
			elif not rides and on_foot and gap.length() < 7.0 and absf(g.pos.y - l.y) > 20.0:
				l.going = -1 if high else 1 # called from the other end
		else:
			var left: float = (top - l.y) if l.going > 0 else (l.y - 0.3)
			var step := minf(left, clampf(left * 3.0, 1.2, SPEED) * dt)
			l.y += step * l.going
			if rides:
				g.pos.y = l.y
				g.vel.y = 0.0
			if left - step < 0.01:
				if rides and l.going > 0:
					g.hud.say("Throw a cube off the edge", "Then jump after it", 3.6)
				l.going = 0
		(l.pad as Node3D).position = Vector3(l.at.x, l.y - 0.15, l.at.z)
