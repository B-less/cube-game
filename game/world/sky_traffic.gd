class_name SkyTraffic
extends Node3D
## Flying pods that circle the blocks above the avenues, some of them right
## through the legs of the Core. For the eye only: nothing can hit them.

const ROUND := 14.0 # radius of a corner
const LANES := [ # centre, half width, height, direction
	[Vector2(-50, -50), 47.0, 32.5, 1.0], [Vector2(50, -50), 47.0, 35.5, 1.0],
	[Vector2(50, 50), 47.0, 32.5, 1.0], [Vector2(-50, 50), 47.0, 35.5, 1.0],
	[Vector2.ZERO, 103.0, 24.0, -1.0], [Vector2.ZERO, 197.0, 28.0, 1.0]]

var _sets: Array[MultiMesh] = []
var _pods: Array = [] # lane, start, speed, set, index
var _t := 0.0


func setup(world: World) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var counts := [0, 0, 0]
	for lane in LANES.size():
		var n := 6 if lane < 4 else 14
		var pace := rng.randf_range(15.0, 21.0) # one speed for each lane, so nobody drives into anybody
		for i in n:
			var k := rng.randi() % 3
			_pods.append([lane, (i + rng.randf() * 0.6) / n, pace, k, counts[k]])
			counts[k] += 1
	for k in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = world.kit("pod", ["neon_aqua", "neon_pink", "neon_orange"][k])
		mm.instance_count = counts[k]
		mm.custom_aabb = AABB(Vector3(-220, 0, -220), Vector3(440, 60, 440))
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_sets.append(mm)
	_process(0.0)


func thin(on: bool) -> void:
	for mm in _sets:
		mm.visible_instance_count = mm.instance_count / 2 if on else -1


func _process(dt: float) -> void:
	_t += dt
	for p: Array in _pods:
		var lane: Array = LANES[p[0]]
		_sets[p[3]].set_instance_transform(p[4], _spot(lane, p[1], p[2]))


func _spot(lane: Array, start: float, pace: float) -> Transform3D:
	var half: float = lane[1]
	var straight := (half - ROUND) * 2.0
	var side := straight + ROUND * PI / 2.0
	var d := fposmod(start + _t * pace * lane[3] / (side * 4.0), 1.0) * 4.0
	var q := int(d)
	var along := (d - q) * side
	var at: Vector2 # on the +x side, going towards +z, then round the corner
	var a := 0.0
	if along < straight:
		at = Vector2(half, along - straight / 2.0)
	else:
		a = (along - straight) / ROUND
		at = Vector2(half - ROUND + cos(a) * ROUND, straight / 2.0 + sin(a) * ROUND)
	var turned := a + q * PI / 2.0
	at = at.rotated(q * PI / 2.0) + lane[0]
	var y: float = lane[2] + sin(_t * 0.8 + start * 40.0) * 0.4
	var yaw := -turned + (0.0 if lane[3] > 0.0 else PI)
	var bank: float = 0.30 * lane[3] * sin(minf(a * 2.0, PI))
	return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, bank), Vector3(at.x, y, at.y))
