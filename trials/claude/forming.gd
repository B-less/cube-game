extends RefCounted
## Claude's forming entry. Each piece has three beats: burst out, hover in line, slam home.
## The hover is short, but it is what lets the eye read "that panel goes there".

const CUBE := Vector3(0, 0.55, 0)
const START := {"frame": 0.00, "wheel": 0.14, "body": 0.22, "glass": 0.46, "light": 0.62}
const WINDOW := 0.40

var _rest: Array[Transform3D] = []
var _hover: Array[Vector3] = []
var _arc: Array[Vector3] = []
var _axis: Array[Vector3] = []
var _from := PackedFloat32Array()


func setup(parts: Array[Dictionary]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for part in parts:
		var rest: Transform3D = part.rest
		var p := rest.origin
		var size: Vector3 = part.size
		# a panel comes in along its thin side, so it lands flat instead of sliding
		var thin := size.min_axis_index()
		var out := rest.basis[thin]
		if out.dot(p - Vector3(0, 0.5, p.z * 0.6)) < 0.0:
			out = -out
		var ahead := clampf((p.z + 2.3) / 4.6, 0.0, 1.0)
		_rest.append(rest)
		_hover.append(p + out * rng.randf_range(0.55, 0.95) + Vector3.UP * 0.12)
		_arc.append(Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.4, 1.1), rng.randf_range(-1.0, 1.0)))
		_axis.append(Vector3(rng.randfn(), rng.randfn(), rng.randfn() + 0.01).normalized())
		var span := 0.03 if part.group == "light" else 0.10 if part.group != "body" else 0.30
		_from.append(minf(START[part.group] + ahead * span, 1.0 - WINDOW - 0.01))


## Where part `i` is at time `t` (0 = still a cube, 1 = finished car).
func pose(i: int, t: float) -> Transform3D:
	var rest := _rest[i]
	if t >= 1.0:
		return rest
	var q := clampf((t - _from[i]) / WINDOW, 0.0, 1.0)
	if q >= 1.0:
		return rest
	var fly := 1.0 - pow(1.0 - minf(q / 0.68, 1.0), 1.7)
	var slam := clampf((q - 0.72) / 0.28, 0.0, 1.0)
	slam *= slam
	var at := CUBE.lerp(_hover[i], fly) + _arc[i] * sin(fly * PI)
	at = at.lerp(rest.origin, slam)
	at.y = maxf(at.y, 0.08)
	var grow := lerpf(0.04, 1.0, smoothstep(0.0, 0.35, q))
	var turn := Basis(_axis[i], (1.0 - fly) * 6.0) * rest.basis
	return Transform3D(turn.scaled_local(Vector3.ONE * grow), at)
