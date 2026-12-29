class_name Vehicle
extends Node3D
## Anything a cube can turn into, as the player sees it. While it forms, every part flies
## on its own. Once finished, parts that move together are merged into one mesh each.

## time: seconds to form. scale: how big it is next to a car, for the forming paths.
## seat and over: where the player sits, and the point the jump goes through.
const KINDS := {
	"car": {"model": "res://assets/car/car.glb", "time": 1.3, "scale": 1.0, "color": Color(0.80, 1.0, 0.28),
		"seat": Vector3(0.40, 0.15, -0.36), "over": Vector3(2.0, 1.1, -0.1), "near": 3.0, "catch": 3.7, "leap": 0.46, "cam": 6.0, "eye": 0.75},
	"bike": {"model": "res://assets/vehicles/bike.glb", "time": 0.95, "scale": 1.7, "color": Color(1.0, 0.48, 0.32),
		"seat": Vector3(0.0, 0.30, -0.30), "over": Vector3(0.25, 1.35, -1.0), "near": 2.4, "catch": 3.2, "leap": 0.38, "cam": 4.7, "eye": 0.85},
	"glider": {"model": "res://assets/vehicles/glider.glb", "time": 0.85, "scale": 0.62, "color": Color(0.40, 0.92, 1.0),
		"seat": Vector3(0.0, 0.66, -0.75), "over": Vector3(0.0, 1.0, -2.2), "near": 3.0, "catch": 5.5, "leap": 0.30, "cam": 8.6, "eye": 1.2},
	"robot": {"model": "res://assets/vehicles/robot.glb", "time": 6.0, "scale": 0.42, "color": Color(1.0, 0.80, 0.25),
		"seat": Vector3(0.0, 4.9, 0.1), "over": Vector3(0.0, 6.6, 3.2), "near": 4.6, "catch": 0.0, "leap": 0.95, "cam": 15.0, "eye": 5.6},
}

var kind := "car"
var info := {}
var formed := 0.0
var door := Vector2.ZERO # how far each car door is open: left, right
var spin := 0.0
var lean := 0.0
var bars := Transform3D.IDENTITY # how far the handlebar is turned

var _forming := Forming.new()
var _parts: Array[Dictionary] = []
var _nodes: Array[MeshInstance3D] = []
var _groups := {} # joint name -> merged mesh
var _pieces := Node3D.new()
var _whole := Node3D.new()
var _bob := 0.0
var _paint: Array[StandardMaterial3D] = []
var _rims: Array = [] # [node, surface, material name]
var _glow: MeshInstance3D
var _thrown: Array[Dictionary] = [] # how each part flies in a crash
var _street := 0.0


func _init(p_kind := "car") -> void:
	kind = p_kind
	info = KINDS[kind]


func _ready() -> void:
	add_child(_pieces)
	add_child(_whole)
	var scene: Node = (load(info.model) as PackedScene).instantiate()
	var tools := {}
	var scaled: Array[Dictionary] = []
	var k: float = info.scale
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var node := MeshInstance3D.new()
		node.mesh = mi.mesh
		_note(node, String(mi.name))
		_pieces.add_child(node)
		_nodes.append(node)
		var group := String(mi.name).get_slice("_", 0)
		var size := mi.get_aabb().size
		_parts.append({"id": _parts.size(), "group": group, "rest": mi.transform})
		scaled.append({"id": scaled.size(), "group": group, "rest": Transform3D(mi.transform.basis, mi.transform.origin * k), "size": size * k})
		var joint := _joint(String(mi.name))
		if not tools.has(joint):
			tools[joint] = {}
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if not tools[joint].has(mat.resource_name):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[joint][mat.resource_name] = [st, mat]
			tools[joint][mat.resource_name][0].append_from(mi.mesh, i, mi.transform)
	scene.free()
	for joint: String in tools:
		var mesh := ArrayMesh.new()
		for id: String in tools[joint]:
			tools[joint][id][0].commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, tools[joint][id][1])
		var node := MeshInstance3D.new()
		node.mesh = mesh
		_note(node, "wheel" if joint in ["FL", "FR", "BL", "BR"] else "")
		_whole.add_child(node)
		_groups[joint] = node
	_forming.setup(scaled, 1.0 if kind == "robot" else 0.0)
	show_at(0.0)


## Remember what can be repainted: the paint of everything, and the wheels of the car.
func _note(node: MeshInstance3D, part: String) -> void:
	for i in node.mesh.get_surface_count():
		var m: StandardMaterial3D = node.mesh.surface_get_material(i)
		if m.resource_name == "paint" and not _paint.has(m):
			_paint.append(m)
		if kind == "car" and part.begins_with("wheel") and m.resource_name in ["steel", "lime"]:
			_rims.append([node, i, m.resource_name])


## A friend's vehicle: paint of its own, so it does not change with the player's.
func own_paint() -> void:
	var mine := StandardMaterial3D.new()
	var nodes: Array = _nodes + _groups.values()
	for node: MeshInstance3D in nodes:
		for i in node.mesh.get_surface_count():
			var m := node.mesh.surface_get_material(i)
			if m.resource_name == "paint":
				if _paint[0] == m:
					mine = m.duplicate()
					_paint = [mine]
				node.set_surface_override_material(i, mine)


## Wear the parts that are fitted in Cube Works.
func dress(parts: Parts) -> void:
	for m in _paint:
		m.albedo_color = (parts.info("paint").color as Color).linear_to_srgb()
	if kind != "car":
		return
	var w := parts.info("wheels")
	var rim: StandardMaterial3D = null
	var light: StandardMaterial3D = null
	if w.has("rim"):
		rim = StandardMaterial3D.new()
		rim.albedo_color = (w.rim as Color).linear_to_srgb()
		rim.metallic = 0.8
		rim.roughness = 0.3
		light = StandardMaterial3D.new()
		light.albedo_color = w.light
		light.emission_enabled = true
		light.emission = w.light
		light.emission_energy_multiplier = 1.4
	for r: Array in _rims:
		(r[0] as MeshInstance3D).set_surface_override_material(r[1], rim if r[2] == "steel" else light)
	var g := parts.info("glow")
	if _glow == null:
		_glow = MeshInstance3D.new()
		var pool := PlaneMesh.new()
		pool.size = Vector2(4.4, 7.0)
		_glow.mesh = pool
		_glow.position.y = 0.10
		_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_whole.add_child(_glow)
	_glow.visible = g.has("light")
	if g.has("light"):
		var m := Look.light_pool(g.light)
		m.albedo_color = (g.light as Color) * 1.3
		_glow.material_override = m


## Which moving piece a part belongs to, from its name.
func _joint(part: String) -> String:
	var group := part.get_slice("_", 0)
	var id := part.get_slice("_", 1)
	match kind:
		"car":
			if group == "wheel":
				return id
			if id.begins_with("door") or id.begins_with("mirror") or id.begins_with("handle"):
				return "door" + id.right(1)
			return "base"
		"bike":
			if group == "wheel":
				return id
			return "steer" if id.begins_with("fork") or id == "bar" or id == "mudguard" else "base"
		"glider":
			return id if id.begins_with("blades") else "base"
	return id


const WRECK := 1.25 # seconds until the last part has shrunk away


## A crash: every part goes its own way. `v` is in world space, `street` the height it lands on.
func burst(v: Vector3, street: float) -> void:
	_street = street
	_thrown.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for p in _parts:
		var out: Vector3 = transform.basis * ((p.rest as Transform3D).origin - Vector3(0, 0.3, 0))
		_thrown.append({"v": v * rng.randf_range(0.35, 0.95) + out * rng.randf_range(1.6, 4.2) + Vector3.UP * rng.randf_range(1.5, 6.0),
			"axis": Vector3(rng.randf() - 0.5, rng.randf() - 0.5, rng.randf() - 0.5).normalized(), "rate": rng.randf_range(3.0, 13.0)})


## The crash, `t` seconds after burst(). The vehicle itself stays where it was.
func wreck_at(t: float) -> void:
	visible = t < WRECK and not _thrown.is_empty()
	_whole.visible = false
	_pieces.visible = true
	if not visible:
		return
	var back := transform.affine_inverse()
	var size := maxf(0.01, 1.0 - smoothstep(0.65, WRECK, t))
	for i in _nodes.size():
		var rest: Transform3D = transform * (_parts[i].rest as Transform3D)
		var f := _thrown[i]
		var at: Vector3 = rest.origin + f.v * t + Vector3.DOWN * 8.0 * t * t
		if at.y < _street + 0.1: # one flat bounce
			at.y = _street + 0.1 + minf((_street + 0.1 - at.y) * 0.22, 0.7)
		_nodes[i].transform = back * Transform3D((Basis(f.axis, f.rate * t) * rest.basis).scaled(Vector3.ONE * size), at)


func show_at(t: float) -> void:
	formed = t
	visible = t > 0.0
	_pieces.visible = t < 1.0
	_whole.visible = t >= 1.0
	if t <= 0.0 or t >= 1.0:
		return
	var k: float = info.scale
	for i in _nodes.size():
		var at := _forming.pose(i, t)
		at.origin /= k
		_nodes[i].transform = at


## Put it where the physics says, and move wheels, doors, blades or legs.
func pose(state: Dictionary, dt: float) -> void:
	transform = Transform3D(state.basis, state.pos)
	show_at(formed)
	if formed < 1.0:
		return
	var ahead: float = state.velocity.dot(state.basis.z)
	match kind:
		"car":
			spin += ahead / 0.37 * dt
			for id: String in ["FL", "FR", "BL", "BR"]:
				var hub := Vector3(0.855 if id.ends_with("L") else -0.855, 0.37, 1.44 if id.begins_with("F") else -1.38)
				var turn := Basis(Vector3.UP, -state.steer) if id.begins_with("F") else Basis.IDENTITY
				var corner := (0 if id.begins_with("F") else 2) + (0 if id.ends_with("L") else 1)
				_turn(id, hub, turn * Basis(Vector3.RIGHT, spin), Vector3.UP * clampf(state.travel[corner] - 0.10, -0.10, 0.08))
			for s: float in [1.0, -1.0]:
				var open := door.x if s > 0.0 else door.y
				_turn("doorL" if s > 0.0 else "doorR", Vector3(s * 0.93, 0.58, 0.84), Basis(Vector3.BACK, -s * open * 0.28) * Basis(Vector3.RIGHT, open * 1.1))
		"bike":
			spin += ahead / 0.34 * dt
			# lean into the bend, about the line where the tyres touch the road
			var pull: float = clampf(state.steer * ahead * ahead / 1.46 / 14.0, -1.0, 1.0)
			lean = lerpf(lean, pull * 0.80, 1.0 - exp(-7.0 * dt))
			transform.basis = transform.basis * Basis(Vector3.BACK, lean)
			var axis := (Vector3(0, 0.92, 0.50) - Vector3(0, 0.34, 0.74)).normalized()
			var fork := _about(Vector3(0, 0.34, 0.74), Basis(axis, -state.steer * 0.9))
			bars = fork
			_groups["steer"].transform = fork
			_groups["F"].transform = fork * _about(Vector3(0, 0.34, 0.74), Basis(Vector3.RIGHT, spin))
			_turn("B", Vector3(0, 0.34, -0.72), Basis(Vector3.RIGHT, spin))
		"glider":
			spin += (6.0 + state.velocity.length() * 1.6) * dt
			_turn("bladesL", Vector3(0.62, 1.81, -1.32), Basis(Vector3.BACK, spin))
			_turn("bladesR", Vector3(-0.62, 1.81, -1.32), Basis(Vector3.BACK, -spin))
		"robot":
			_walk(state, dt)


func _about(pivot: Vector3, turn: Basis, shift := Vector3.ZERO) -> Transform3D:
	return Transform3D(turn, pivot - turn * pivot + shift)


func _turn(id: String, pivot: Vector3, turn: Basis, shift := Vector3.ZERO) -> void:
	if _groups.has(id):
		_groups[id].transform = _about(pivot, turn, shift)


func _walk(state: Dictionary, dt: float) -> void:
	var speed: float = Vector2(state.velocity.x, state.velocity.z).length()
	var go := clampf(speed / 9.0, 0.0, 1.0)
	var phase: float = state.walk / 3.3 * PI
	var air: float = 0.0 if state.wheels_on_ground > 0 else 1.0
	lean = lerpf(lean, air, 1.0 - exp(-8.0 * dt))
	spin += dt
	var hip := {}
	var lowest := INF
	var chains := {}
	for s: float in [1.0, -1.0]:
		var g := "L" if s > 0.0 else "R"
		var p := phase + (0.0 if s > 0.0 else PI)
		var thigh := (-sin(p) * 0.52 - 0.10) * go
		var knee := (0.16 + 0.85 * pow(maxf(0.0, cos(p)), 1.4)) * go + 0.06
		thigh = lerpf(thigh, -0.65 if s > 0.0 else -0.15, lean)
		knee = lerpf(knee, 1.05, lean)
		var x := s * 0.88
		var a := _about(Vector3(x, 4.0, 0), Basis(Vector3.RIGHT, thigh))
		var b := a * _about(Vector3(x, 2.34, 0), Basis(Vector3.RIGHT, knee))
		var c := b * _about(Vector3(x, 0.60, 0), Basis(Vector3.RIGHT, -(thigh + knee) * 0.92))
		chains[g] = [a, b, c]
		lowest = minf(lowest, minf((c * Vector3(x, 0.0, 0.8)).y, (c * Vector3(x, 0.0, -0.6)).y))
	_bob = lerpf(_bob, -lowest * (1.0 - lean), 1.0 - exp(-24.0 * dt))
	var root := Transform3D(Basis(Vector3.BACK, sin(phase) * 0.025 * go), Vector3(0, _bob, 0))
	hip["hip"] = root
	for g: String in chains:
		hip["thigh" + g] = root * chains[g][0]
		hip["shin" + g] = root * chains[g][1]
		hip["foot" + g] = root * chains[g][2]
	var chest := root * _about(Vector3(0, 4.4, 0), Basis(Vector3.UP, sin(phase) * 0.13 * go) * Basis(Vector3.RIGHT, 0.07 * go + sin(spin * 1.6) * 0.008))
	hip["torso"] = chest
	hip["head"] = chest * _about(Vector3(0, 6.5, 0), Basis(Vector3.UP, -sin(phase) * 0.13 * go + sin(spin * 0.5) * 0.12 * (1.0 - go)))
	for s: float in [1.0, -1.0]:
		var g := "L" if s > 0.0 else "R"
		var swing := sin(phase + (0.0 if s > 0.0 else PI)) * 0.55 * go
		var arm := chest * _about(Vector3(s * 1.52, 6.02, 0), Basis(Vector3.BACK, s * lerpf(0.05, 0.55, lean)) * Basis(Vector3.RIGHT, swing - 0.05))
		hip["arm" + g] = arm
		hip["fore" + g] = arm * _about(Vector3(s * 1.70, 4.56, 0), Basis(Vector3.RIGHT, -0.25 - 0.45 * go))
	for id: String in hip:
		if _groups.has(id):
			_groups[id].transform = hip[id]


func part_count() -> int:
	return _parts.size()
