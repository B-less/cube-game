extends "res://game/dock_art.gd"
## One static mesh per crossing, with the same notch as the first Docks gate.

func build(route, map: WorldMap) -> MeshInstance3D:
	var basis := Basis.looking_at(-route.way)
	_gate(Vector3.ZERO, 3.3, route.colour)
	var last: Vector3 = route.legs.back().b
	_gate(basis.inverse() * (last - route.start) + Vector3.BACK * 4, 3.5, GOLD)
	for leg in route.legs:
		var edge: Vector3 = basis.inverse() * (leg.a - route.start)
		var land: Vector3 = basis.inverse() * (leg.b - route.start)
		for side: float in [-1.0, 1.0]:
			_bar(edge + Vector3(2.6 * side, 0.11, -0.5), Vector3(1.6, 0.08, 0.36), route.colour)
			_bar(land + Vector3(2.6 * side, 0.11, 0.5), Vector3(1.6, 0.08, 0.36), GOLD)
		if route.part == "pulse":
			_arrows(Vector3(0, 0.12, 3), Basis.IDENTITY, route.colour)
			continue
		var from: float = 0.0 if leg == route.legs.front() else edge.z - 21
		for i in range(int(from) + 3, int(edge.z) - 1, 10):
			var p: Vector3 = route.start + route.way * i
			var y := map.floor_at(p.x, p.z, leg.a.y + 0.3)
			var slope := map.floor_at(p.x + route.way.x, p.z + route.way.z, leg.a.y + 0.3) - y
			_arrows(Vector3(0, y - route.start.y + 0.16, i), Basis(Vector3.RIGHT, -atan(slope)), route.colour)
	if route.part == "bloom":
		# Lead the player up the ramp before the left turn across the alley.
		for z in [95, 88, 81, 74, 67, 62]:
			var y := map.floor_at(69, z, route.start.y + 0.5)
			var rise := map.floor_at(69, z - 1, route.start.y + 0.5) - y
			var point: Vector3 = basis.inverse() * (Vector3(69, y + 0.18, z) - route.start)
			_arrows(point, basis.inverse() * Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -atan(rise)), route.colour)
	var node := _mesh()
	node.transform = Transform3D(basis, route.start)
	node.visibility_range_end = 165.0
	return node


## Nia's signal hangs in the open shaft. A single unlit mesh, visible from
## every side of the deck even when the phone camera can't see the giant cube.
func signal_cube() -> MeshInstance3D:
	_bar(Vector3.ZERO, Vector3.ONE * 0.55, WHITE)
	for axis in 3:
		var size := Vector3.ONE * 0.09
		size[axis] = 1.64
		for x: float in [-0.78, 0.78]:
			for y: float in [-0.78, 0.78]:
				var corner := Vector3.ZERO
				corner[(axis + 1) % 3] = x
				corner[(axis + 2) % 3] = y
				_bar(corner, size, Hud.LIME)
	return _mesh()
