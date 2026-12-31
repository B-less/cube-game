extends RefCounted
## The ground and walls that a physics entry drives on.
## `kind` picks the shape of the ground. Heights are in metres, y is up, +z is forward.

var kind := "flat"
var walls: Array[AABB] = []


func height(x: float, z: float) -> float:
	match kind:
		"ramp":
			return (z - 60.0) * 0.25 if z > 60.0 and z < 72.0 else 0.0
		"bumps":
			return 0.10 * sin(z * 0.9) * sin(x * 0.7) if z > 10.0 else 0.0
	return 0.0


func normal(x: float, z: float) -> Vector3:
	var e := 0.05
	var dx := height(x + e, z) - height(x - e, z)
	var dz := height(x, z + e) - height(x, z - e)
	if absf(dx) > 0.5 or absf(dz) > 0.5: # a cliff edge, not a slope
		return Vector3.UP
	return Vector3(-dx, 2.0 * e, -dz).normalized()


## Walls that could touch something within 8 m of `pos`.
func walls_near(pos: Vector3) -> Array[AABB]:
	var out: Array[AABB] = []
	for w in walls:
		if w.grow(8.0).has_point(pos):
			out.append(w)
	return out
