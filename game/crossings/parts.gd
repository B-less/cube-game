extends "res://game/dock_art.gd"
## Visual fittings only. Attach to each animated group in its rest coordinates.
## No changes to the hit boxes, flight model or joint poses.

func fit(garage: Dictionary, id: String, colour: Color) -> void:
	var car: Vehicle = garage.car[0]
	if id == "bloom":
		for group in car._groups.values():
			for i in group.mesh.get_surface_count():
				var mat: Material = group.mesh.surface_get_material(i)
				if mat.resource_name == "paint":
					var finish := mat.duplicate() as StandardMaterial3D
					finish.albedo_color = colour
					group.set_surface_override_material(i, finish)
		return
	for s: float in [-1.0, 1.0]:
		var side := "L" if s > 0 else "R"
		match id:
			"tide":
				for axle: String in ["F", "B"]:
					var hub := Vector3(s * 0.993, 0.37, 1.44 if axle == "F" else -1.38)
					for i in 12:
						var spin := Basis(Vector3.RIGHT, i * TAU / 12)
						_bar(hub + spin.y * 0.25, Vector3(0.032, 0.048, 0.138), colour, spin)
						if i % 3 == 0:
							_bar(hub + spin.y * 0.13, Vector3(0.036, 0.2, 0.044), WHITE, spin)
					_mount(car, axle + side, id)
			"forge":
				var cuff := Vector3(1.7 * s, 3.33, 0)
				_bar(cuff, Vector3(0.93, 0.5, 0.9), INK)
				for offset: float in [-0.22, 0.22]:
					_bar(cuff + Vector3.UP * offset, Vector3(0.98, 0.09, 0.96), colour)
				for finger in [-1, 1]:
					_bar(cuff + Vector3(s * 0.39, -0.54, finger * 0.26), Vector3(0.21, 0.82, 0.19), colour)
				_mount(garage.robot[0], "fore" + side, id)
			"swift":
				var tilt := Basis(Vector3.UP, s * 0.38) * Basis(Vector3.BACK, s * 0.18)
				for i in 3:
					var centre := Vector3(s * 4.58, 1.87, -0.82) + tilt.x * s * (0.24 + i * 0.45)
					_bar(centre, Vector3(0.49, 0.077, 0.63 - 0.14 * i), WHITE if i == 1 else colour, tilt)
				_bar(Vector3(s * 5.81, 2.24, -1.32), Vector3(0.065, 0.33, 0.35), colour, tilt)
			"jet":
				var nozzle := Vector3(s * 0.61, 0.36, -2.18)
				_bar(nozzle, Vector3(0.43, 0.24, 0.42), INK)
				_bar(nozzle + Vector3.FORWARD * 0.215, Vector3(0.34, 0.155, 0.035), colour)
				_bar(nozzle + Vector3.FORWARD * 0.24, Vector3(0.26, 0.067, 0.02), WHITE)
			"pulse":
				_bar(Vector3(s * 0.34, 0.65, -2.302), Vector3(0.61, 0.19, 0.12), INK)
				for i in 3:
					_bar(Vector3(s * (0.18 + 0.16 * i), 0.65, -2.376), Vector3(0.07, 0.14, 0.04), colour, Basis(Vector3.BACK, -s * 0.48))
	if id in ["jet", "pulse", "swift"]:
		_mount(garage.glider[0] if id == "swift" else car, "base", id)


func _mount(vehicle: Vehicle, joint: String, id: String) -> void:
	var node := _mesh()
	node.name = id
	vehicle._groups[joint].add_child(node)
	_tool = SurfaceTool.new()
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
