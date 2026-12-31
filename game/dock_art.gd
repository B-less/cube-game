extends RefCounted
## Static lane marks and the reward each cost one mesh. Use the same notch and
## colours on the gate and the wing so the player can recognise the part.

const AQUA := Color("45f9e3")
const GOLD := Color("ffb43c")
const INK := Color("122938")
const WHITE := Color("effff8")

var _tool := SurfaceTool.new()
var _box := BoxMesh.new().get_mesh_arrays()


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


func _bar(at: Vector3, size: Vector3, colour: Color, turn := Basis.IDENTITY) -> void:
	for i: int in _box[Mesh.ARRAY_INDEX]:
		_tool.set_normal(turn * _box[Mesh.ARRAY_NORMAL][i])
		_tool.set_color(colour)
		_tool.add_vertex(at + turn * (_box[Mesh.ARRAY_VERTEX][i] * size))


func _mesh() -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var node := MeshInstance3D.new()
	node.mesh = _tool.commit()
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _gate(at: Vector3, width: float, colour: Color) -> void:
	for s: float in [-1.0, 1.0]:
		var p := at + Vector3.RIGHT * width * s
		_bar(p + Vector3.UP * 1.55, Vector3(0.42, 3.1, 0.5), INK)
		_bar(p + Vector3(0, 1.74, -0.26), Vector3(0.23, 2.7, 0.04), colour)
		_bar(p + Vector3(0, 0.23, 0), Vector3(0.7, 0.46, 0.8), INK)
		_bar(p + Vector3(0, 0.42, 0), Vector3(0.72, 0.12, 0.82), WHITE)
		var tilt := Basis(Vector3.BACK, -s * 0.75)
		_bar(p + Vector3(-0.50 * s, 3.5, 0), Vector3(1.65, 0.36, 0.50), INK, tilt)
		_bar(p + Vector3(-0.50 * s, 3.5, -0.26), Vector3(1.67, 0.21, 0.05), colour, tilt)
		_bar(p + Vector3(-s * 0.72, 0.14, 0), Vector3(1.5, 0.04, 0.32), colour)


func _arrows(at: Vector3, turn: Basis, colour: Color) -> void:
	for s: float in [-1.0, 1.0]:
		var angle := turn * Basis(Vector3.UP, s * 0.53)
		_bar(at + turn * Vector3(s * 0.95, 0, 0), Vector3(2.32, 0.035, 0.42), colour, angle)


func lane(path: Dictionary) -> MeshInstance3D:
	_gate(path.start, 3.65, AQUA)
	_gate(path.land + Vector3.BACK * 5.0, 5.4, GOLD)
	for z in [-2, 0, 8, 20, 32, 44]:
		_arrows(path.start + Vector3(0, 0.145, z), Basis.IDENTITY, AQUA)
	var top: Vector3 = path.crest
	var ramp := Basis.looking_at((path.ramp - top).normalized())
	for t: float in [0.16, 0.48, 0.80]:
		_arrows(path.ramp.lerp(top, t) + ramp.y * 0.08, ramp, AQUA)
	_arrows(path.lip - Vector3.BACK * 5.5 + Vector3.UP * 0.06, Basis.IDENTITY, AQUA)
	for edge: Vector3 in [path.lip, path.land]:
		var shade := AQUA if edge == path.lip else GOLD
		# Keep the centre clear so the paint never cuts through a bridge tile.
		for s: float in [-1.0, 1.0]:
			_bar(edge + Vector3(s * 3.38, 0.07, 0), Vector3(3.25, 0.055, 0.46), shade)
			var dz := -1.0 if edge == path.lip else 1.0
			_bar(edge + Vector3(s * 1.75, 0.08, dz * 1.7), Vector3(0.16, 0.065, 3.4), shade)
	return _mesh()


func wing() -> MeshInstance3D:
	# A split, swept cap that clips onto the stock wing, clear of the doors.
	_bar(Vector3.ZERO, Vector3(1.73, 0.11, 0.27), INK)
	_bar(Vector3(0, 0.045, -0.14), Vector3(1.48, 0.045, 0.03), AQUA)
	for s: float in [-1.0, 1.0]:
		var lean := Basis(Vector3.BACK, s * 0.24)
		_bar(Vector3(s * 0.65, 0.115, 0), Vector3(0.74, 0.09, 0.29), GOLD, lean)
		_bar(Vector3(s * 0.65, 0.115, -0.15), Vector3(0.74, 0.05, 0.025), WHITE, lean)
		_bar(Vector3(s * 0.97, 0.175, 0), Vector3(0.075, 0.30, 0.39), INK, Basis(Vector3.RIGHT, 0.35))
		_bar(Vector3(s * 0.97, 0.32, 0.05), Vector3(0.085, 0.045, 0.40), AQUA)
	_bar(Vector3(0, 0.065, -0.14), Vector3(0.17, 0.17, 0.06), GOLD, Basis(Vector3.BACK, PI / 4.0))
	return _mesh()
