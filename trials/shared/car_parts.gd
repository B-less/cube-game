extends RefCounted
## The parts every forming entry must assemble. The car faces +z and its wheels touch y = 0.
## Each part: {id, group, rest: Transform3D, size: Vector3}. Groups: frame, wheel, body, glass, light.


static func make() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var add := func(group: String, pos: Vector3, size: Vector3, tilt := 0.0) -> void:
		out.append({
			"id": out.size(), "group": group, "size": size,
			"rest": Transform3D(Basis(Vector3.RIGHT, tilt), pos),
		})
	add.call("frame", Vector3(0, 0.30, 0), Vector3(1.6, 0.10, 4.0))
	for x: float in [-0.78, 0.78]:
		add.call("frame", Vector3(x, 0.42, 0), Vector3(0.10, 0.14, 4.2))
	for z: float in [-2.0, -0.7, 0.8, 2.05]:
		add.call("frame", Vector3(0, 0.45, z), Vector3(1.5, 0.10, 0.10))
	for z: float in [1.44, -1.38]:
		for x: float in [-0.88, 0.88]:
			add.call("wheel", Vector3(x, 0.37, z), Vector3(0.27, 0.74, 0.74))
	# side panels, front to back on both sides
	for x: float in [-0.95, 0.95]:
		for i in 6:
			var z := -1.95 + i * 0.78
			var over_wheel := absf(z - 1.44) < 0.45 or absf(z + 1.38) < 0.45
			add.call("body", Vector3(x, 0.86 if over_wheel else 0.60, z), Vector3(0.06, 0.24 if over_wheel else 0.62, 0.74))
	# bonnet, roof, tail
	for x: float in [-0.44, 0.44]:
		add.call("body", Vector3(x, 0.80, 1.85), Vector3(0.86, 0.05, 0.72), 0.14)
		add.call("body", Vector3(x, 0.87, 1.15), Vector3(0.86, 0.05, 0.68), 0.06)
		add.call("body", Vector3(x * 0.72, 1.24, -0.35), Vector3(0.60, 0.05, 0.62))
		add.call("body", Vector3(x * 0.72, 1.20, -0.98), Vector3(0.60, 0.05, 0.62), -0.10)
		add.call("body", Vector3(x, 0.98, -1.92), Vector3(0.86, 0.05, 0.62), -0.05)
	add.call("body", Vector3(0, 0.50, 2.24), Vector3(1.7, 0.36, 0.08))
	add.call("body", Vector3(0, 0.66, -2.26), Vector3(1.7, 0.50, 0.08))
	add.call("body", Vector3(0, 1.24, -2.12), Vector3(1.7, 0.04, 0.32))
	for x: float in [-0.34, 0.34]:
		add.call("glass", Vector3(x, 1.06, 0.42), Vector3(0.66, 0.04, 0.90), 0.42)
		add.call("glass", Vector3(x, 1.09, -1.48), Vector3(0.62, 0.04, 0.50), -0.35)
	for x: float in [-0.76, 0.76]:
		for z: float in [0.10, -0.62]:
			add.call("glass", Vector3(x, 1.06, z), Vector3(0.04, 0.32, 0.66))
	for x: float in [-0.62, 0.62]:
		add.call("light", Vector3(x, 0.60, 2.30), Vector3(0.36, 0.06, 0.05))
	add.call("light", Vector3(0, 0.80, -2.32), Vector3(1.5, 0.05, 0.05))
	return out
