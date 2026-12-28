class_name Car
extends Node3D
## The car as the player sees it: 60 parts while it forms or a door is open, one
## merged body the rest of the time (far fewer draw calls on a tablet).

const MODEL := preload("res://assets/car/car.glb")
const FORM_TIME := 1.3

var formed := 0.0
var door := Vector2.ZERO # how far each door is open: left, right
var spin := 0.0

var _forming := Forming.new()
var _parts: Array[Dictionary] = []
var _nodes: Array[Node3D] = []
var _whole := MeshInstance3D.new()
var _wheels: Array[int] = []
var _shell := Node3D.new()
var _glow: StandardMaterial3D


func _ready() -> void:
	add_child(_shell)
	var scene: Node = MODEL.instantiate()
	var tools := {}
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var group := mi.name.get_slice("_", 0)
		var node := MeshInstance3D.new()
		node.name = mi.name
		node.mesh = mi.mesh
		_shell.add_child(node)
		var id := _parts.size()
		_parts.append({"id": id, "group": group, "rest": mi.transform, "size": mi.get_aabb().size})
		_nodes.append(node)
		if group == "wheel":
			_wheels.append(id)
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if not tools.has(mat.resource_name):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[mat.resource_name] = [st, mat]
			tools[mat.resource_name][0].append_from(mi.mesh, i, mi.transform)
	scene.free()
	var mesh := ArrayMesh.new()
	for id: String in tools:
		tools[id][0].commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, tools[id][1])
	_whole.mesh = mesh
	_shell.add_child(_whole)
	_forming.setup(_parts)
	show_at(0.0)


## Place the panels for this moment. `state` comes from CarPhysics.
func pose(state: Dictionary, dt: float) -> void:
	transform = Transform3D(state.basis, state.pos)
	spin += state.velocity.dot(state.basis.z) / 0.37 * dt
	show_at(formed)
	for i in _wheels:
		var rest: Transform3D = _parts[i].rest
		if formed < 1.0:
			continue
		var name_ := _nodes[i].name
		var turn := Basis(Vector3.UP, -state.steer * 1.0) if String(name_).begins_with("wheel_F") else Basis.IDENTITY
		var up: float = [state.travel[0], state.travel[1], state.travel[2], state.travel[3]][_corner(rest.origin)] - 0.10
		_nodes[i].transform = Transform3D(turn * Basis(Vector3.RIGHT, spin) * rest.basis, rest.origin + Vector3.UP * clampf(up, -0.10, 0.08))


func _corner(p: Vector3) -> int:
	return (0 if p.z > 0.0 else 2) + (0 if p.x > 0.0 else 1)


func show_at(t: float) -> void:
	formed = t
	visible = t > 0.0
	var pieces := t < 1.0 or door.x > 0.0 or door.y > 0.0
	_whole.visible = not pieces
	for i in _nodes.size():
		var n := _nodes[i]
		var wheel: bool = _parts[i].group == "wheel"
		n.visible = wheel or pieces
		if not n.visible:
			continue
		var at := _forming.pose(i, t)
		var side := 0.0
		if String(n.name).contains("door") or String(n.name).contains("mirror") or String(n.name).contains("handle"):
			side = door.x if at.origin.x > 0.0 else door.y
		if side > 0.0: # swings up on a hinge by the windscreen
			var s := signf(at.origin.x)
			var hinge := Vector3(s * 0.93, 0.58, 0.84)
			var turn := Basis(Vector3.BACK, -s * side * 0.28) * Basis(Vector3.RIGHT, side * 1.1)
			at = Transform3D(turn, hinge) * Transform3D(Basis.IDENTITY, -hinge) * at
		n.transform = at


func part_count() -> int:
	return _parts.size()
