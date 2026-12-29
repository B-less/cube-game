class_name RiderPose
extends SkeletonModifier3D
## Sits the runner on the bike: leans the body over the tank, then bends the
## arms and legs so the hands hold the grips and the boots rest on the pegs.
## Every point is in the runner's own space: +z ahead, +x left.

const UP := Transform3D(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3.ZERO)

var hips := Vector3(0, 0.62, 0.02)
var bend := 0.78
var grips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] # left, right
var pegs: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]

var _k: Skeleton3D


func _process_modification_with_delta(_delta: float) -> void:
	_k = get_skeleton()
	if _k == null:
		return
	_turn("pelvis", bend * 0.70, hips)
	for id: String in ["spine_01", "spine_02", "spine_03"]:
		_turn(id, bend + 0.03)
	_turn("neck_01", bend * 0.45)
	_turn("Head", 0.05) # eyes on the road
	for i in 2:
		var s := 1.0 if i == 0 else -1.0
		var e := "_l" if i == 0 else "_r"
		var ahead := Basis(Vector3.UP, -s * PI / 2.0)
		_limb("thigh" + e, "calf" + e, "foot" + e, pegs[i], Vector3(s * 0.32, 0.25, 1.0), Basis.IDENTITY)
		_limb("upperarm" + e, "lowerarm" + e, "hand" + e, grips[i] + Vector3(0, 0.035, -0.085), Vector3(s * 0.8, -0.55, -0.2), Basis(Vector3.RIGHT, 0.25) * ahead)


## The skeleton is stored lying down (z up, facing -y); these stand it up.
func _pose(bone: int) -> Transform3D:
	return UP * _k.get_bone_global_pose(bone)


func _rest(bone: int) -> Basis:
	return UP.basis * _k.get_bone_global_rest(bone).basis


func _set_pose(bone: int, pose: Transform3D) -> void:
	_k.set_bone_global_pose(bone, UP.affine_inverse() * pose)


func _turn(id: String, forward: float, at := Vector3.INF) -> void:
	var b := _k.find_bone(id)
	var pose := _pose(b)
	pose.basis = Basis(Vector3.RIGHT, forward) * _rest(b)
	if at.is_finite():
		pose.origin = at
	_set_pose(b, pose)


## Two bones reaching for `goal`, with the elbow or knee pushed towards `pole`.
func _limb(top: String, mid: String, end: String, goal: Vector3, pole: Vector3, hold: Basis) -> void:
	var a := _k.find_bone(top)
	var b := _k.find_bone(mid)
	var c := _k.find_bone(end)
	var from := _pose(a).origin
	var l1 := _k.get_bone_rest(b).origin.length()
	var l2 := _k.get_bone_rest(c).origin.length()
	var to := goal - from
	var d := clampf(to.length(), 0.05, (l1 + l2) * 0.999)
	var dir := to.normalized()
	var out := (pole - dir * pole.dot(dir)).normalized()
	var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var joint := from + dir * along + out * sqrt(maxf(0.0, l1 * l1 - along * along))
	_aim(a, _k.get_bone_rest(b).origin, joint - from)
	_aim(b, _k.get_bone_rest(c).origin, goal - _pose(b).origin)
	var pose := _pose(c)
	pose.basis = hold * _rest(c)
	_set_pose(c, pose)


func _aim(bone: int, child: Vector3, way: Vector3) -> void:
	var pose := _pose(bone)
	var now := (pose.basis * child).normalized()
	pose.basis = Basis(Quaternion(now, way.normalized())) * pose.basis
	_set_pose(bone, pose)
