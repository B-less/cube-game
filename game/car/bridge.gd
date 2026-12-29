class_name Bridge
extends Node3D
## The bridge cube: tiles run out from the player's feet to the far side, then fold back.

const TILE := 2.0
const WIDTH := 3.4

var formed := 0.0
var length := 0.0
var time := 1.0

var _spots: Array[Transform3D] = []
var _meshes: Array[MultiMesh] = []


func _ready() -> void:
	var scene: Node = (load("res://assets/vehicles/bridge.glb") as PackedScene).instantiate()
	var tools := {}
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if not tools.has(mat.resource_name):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				tools[mat.resource_name] = [st, mat]
			tools[mat.resource_name][0].append_from(mi.mesh, i, mi.transform)
	scene.free()
	for id: String in tools:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = tools[id][0].commit()
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = tools[id][1]
		add_child(node)
		_meshes.append(mm)
	visible = false


func lay(a: Vector3, b: Vector3) -> void:
	length = a.distance_to(b)
	var n := maxi(2, ceili(length / TILE))
	var turn := Basis.looking_at(-(b - a).normalized())
	_spots.clear()
	for i in n:
		_spots.append(Transform3D(turn.scaled_local(Vector3(1, 1, length / n / TILE)), a.lerp(b, (i + 0.5) / n)))
	for mm in _meshes:
		mm.instance_count = n
	time = 0.45 + n * 0.07


## Each tile rides out on the ones before it, turning over once before it locks.
func show_at(t: float, cube: Vector3) -> void:
	formed = t
	visible = t > 0.0
	var n := _spots.size()
	for i in n:
		var q := clampf((t * (1.0 + 0.55) - float(i) / n) / 0.55, 0.0, 1.0)
		var rest := _spots[i]
		var from: Vector3 = _spots[i - 1].origin if i > 0 else cube
		var e := q * q * (3.0 - 2.0 * q)
		var at := from.lerp(rest.origin, e) + Vector3.UP * sin(e * PI) * 0.9
		var turn := rest.basis * Basis(Vector3.RIGHT, (1.0 - e) * PI)
		for mm in _meshes:
			mm.set_instance_transform(i, Transform3D(turn.scaled_local(Vector3.ONE * clampf(q * 3.0, 0.001, 1.0)), at))
