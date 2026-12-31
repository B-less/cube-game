class_name Runner
extends Node3D
## The player's body. Every character moves with the run, jump, roll and driving
## animations of the CC0 Quaternius skeleton that RIFTLINE uses.
## To add a character: fit it to tools/rig.json, pack it with tools/pack_character.py,
## then add one line to BODIES and one to Parts.CATALOG with the same id.

const MODEL := preload("res://assets/characters/UAL1_Standard.fbx")
const OUTFIT := preload("res://game/actors/outfit.gdshader")
const SKIN := preload("res://game/actors/body.gdshader")
const BODIES := {
	"runner_relay": preload("res://assets/characters/relay.glb"), # by GPT
	"runner_comet": preload("res://assets/characters/comet.glb"),
}
const SUIT := "runner_suit" # the first look of the game, built here from simple shapes
const P := "Armature|"
const LOOPS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Driving"]
const UPPER := ["spine_01", "spine_02", "spine_03", "neck_01", "Head", "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l", "clavicle_r", "upperarm_r", "lowerarm_r", "hand_r"]

var skeleton: Skeleton3D
var tree: AnimationTree
var who := ""
var _bright: Array[StandardMaterial3D] = [] # the coloured parts of the suit
var _look: ShaderMaterial # of a character with its own body
var _worn: Array[Node] = []
var _trim := Color(0, 0, 0, 0)
var rider := RiderPose.new()
var _model: Node3D
var _dummies: Array[MeshInstance3D] = [] # the plain body under the suit
var _hand := -1
var _speed := 0.0
var _air := 0.0
var _seat := 0.0
var _armed := 0.0
var _weapon := "" # what is in the right hand, "" for nothing
var _weapons := {} # id -> its model, made when first needed
var _fist: BoneAttachment3D
var _armed_clip: AnimationNodeAnimation

## Where a weapon sits in the right hand, so that it points ahead in the aiming pose.
const FIST := {
	"gun": Transform3D(Vector3(-0.998592, 0.021386, -0.048549), Vector3(-0.04398, 0.178036, 0.983041), Vector3(0.029667, 0.983792, -0.176844), Vector3(-0.002199, 0.093902, 0.049152)),
	"breaker": Transform3D(Vector3(-0.48123, -0.611243, -0.628331), Vector3(0.795517, -0.003448, -0.605922), Vector3(0.368199, -0.791436, 0.487913), Vector3(0.16569, -0.271146, 0.219561))}


func _ready() -> void:
	_model = MODEL.instantiate()
	_model.rotation.y = PI # the library model faces -Z, the game faces +Z
	add_child(_model)
	skeleton = _model.find_children("*", "Skeleton3D", true, false)[0]
	_hand = skeleton.find_bone("hand_r")
	var player: AnimationPlayer = _model.find_children("*", "AnimationPlayer", true, false)[0]
	for id: String in LOOPS:
		player.get_animation(P + id).loop_mode = Animation.LOOP_LINEAR
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		mi.visible = false
		_dummies.append(mi)
	become("runner_relay" if who == "" else who)
	_build_tree(player)
	rider.influence = 0.0
	rider.active = false
	skeleton.add_child(rider)


## Change character. Works at any time, also in the middle of a jump.
func become(id: String) -> void:
	if not BODIES.has(id):
		id = SUIT
	if skeleton == null: # not in the game yet
		who = id
		return
	if who == id and not _worn.is_empty():
		return
	who = id
	for old in _worn:
		old.queue_free()
	_worn.clear()
	_bright.clear()
	_look = null
	for mi in _dummies:
		mi.visible = id == SUIT
	if id == SUIT:
		_dress()
	else:
		var scene: Node = (BODIES[id] as PackedScene).instantiate()
		var from: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var body := MeshInstance3D.new()
		_look = ShaderMaterial.new()
		_look.shader = SKIN
		body.mesh = from.mesh
		body.skin = from.skin # finds the bones by name, so it fits this skeleton too
		body.material_override = _look
		scene.free()
		skeleton.add_child(body)
		body.skeleton = NodePath("..")
		_worn.append(body)
	if _trim.a > 0.0:
		tint(_trim)


func _dress() -> void:
	var cloth := ShaderMaterial.new()
	cloth.shader = OUTFIT
	cloth.set_shader_parameter("base", Color(0.17, 0.20, 0.23))
	cloth.set_shader_parameter("col_a", Color(0.14, 0.17, 0.20))
	cloth.set_shader_parameter("col_b", Color(0.19, 0.22, 0.25))
	cloth.set_shader_parameter("pattern_scale", 2.0)
	for mi in _dummies:
		mi.material_override = cloth
	var white := _mat(Color(0.82, 0.83, 0.80), 0.35)
	var coral := _mat(Color(0.82, 0.24, 0.14), 0.55)
	var dark := _mat(Color(0.05, 0.06, 0.07), 0.5)
	var visor := _mat(Color(0.05, 0.08, 0.05), 0.08, 0.6)
	var lime := _mat(Color(0.75, 1.0, 0.2), 0.5)
	lime.emission_enabled = true
	lime.emission = Color(0.7, 1.0, 0.2)
	lime.emission_energy_multiplier = 1.4
	_bright = [coral, lime]
	var head := _on("Head")
	_ball(head, white, Vector3(0, 0.10, 0.005), Vector3(0.145, 0.155, 0.165))
	_ball(head, visor, Vector3(0, 0.095, 0.045), Vector3(0.125, 0.085, 0.140))
	_block(head, coral, Vector3(0, 0.255, 0.0), Vector3(0.03, 0.02, 0.22))
	var chest := _on("spine_03")
	_ball(chest, coral, Vector3(0, 0.02, 0.01), Vector3(0.205, 0.235, 0.155))
	_block(chest, dark, Vector3(0, 0.02, -0.185), Vector3(0.27, 0.36, 0.13))
	_block(chest, lime, Vector3(0, 0.05, -0.255), Vector3(0.13, 0.13, 0.012))
	for s: float in [-0.095, 0.095]:
		_block(chest, dark, Vector3(s, 0.02, 0.145), Vector3(0.035, 0.36, 0.02))
	for s in ["l", "r"]:
		_ball(_on("upperarm_" + s), coral, Vector3(0, 0.05, 0), Vector3(0.075, 0.12, 0.075))
		_ball(_on("hand_" + s), white, Vector3(0, 0.05, 0), Vector3(0.05, 0.075, 0.04))
		_ball(_on("calf_" + s), white, Vector3(0, 0.20, 0.0), Vector3(0.075, 0.20, 0.080))
		_ball(_on("foot_" + s), coral, Vector3(0, 0.07, -0.01), Vector3(0.062, 0.12, 0.062))


## Lights and trim in another colour, for friends.
func tint(c: Color) -> void:
	_trim = c
	if _look != null:
		_look.set_shader_parameter("trim", c)
		_look.set_shader_parameter("own_trim", 1.0)
	if _bright.is_empty():
		return
	_bright[0].albedo_color = c.darkened(0.15)
	_bright[1].albedo_color = c
	_bright[1].emission = c


func _mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _on(bone: String) -> BoneAttachment3D:
	var a := BoneAttachment3D.new()
	a.bone_name = bone
	skeleton.add_child(a)
	_worn.append(a)
	return a


func _ball(on: Node3D, m: Material, at: Vector3, r: Vector3) -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 18
	mesh.rings = 9
	_put(on, mesh, m, at, r * 2.0)


func _block(on: Node3D, m: Material, at: Vector3, s: Vector3) -> void:
	_put(on, BoxMesh.new(), m, at, s)


func _put(on: Node3D, mesh: Mesh, m: Material, at: Vector3, s: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = at
	mi.scale = s
	on.add_child(mi)


func _clip(id: String) -> AnimationNodeAnimation:
	var a := AnimationNodeAnimation.new()
	a.animation = P + id
	return a


func _build_tree(player: AnimationPlayer) -> void:
	tree = AnimationTree.new()
	_model.add_child(tree)
	tree.root_node = NodePath("..")
	tree.anim_player = tree.get_path_to(player)
	var b := AnimationNodeBlendTree.new()
	var move := AnimationNodeBlendSpace1D.new()
	move.min_space = 0.0
	move.max_space = 9.0
	move.add_blend_point(_clip("Idle"), 0.0)
	move.add_blend_point(_clip("Walk"), 1.6)
	move.add_blend_point(_clip("Jog_Fwd"), 4.2)
	move.add_blend_point(_clip("Sprint"), 8.0)
	b.add_node("move", move)
	var pace := AnimationNodeTimeScale.new()
	b.add_node("pace", pace)
	b.connect_node("pace", 0, "move")
	b.add_node("jump_clip", _clip("Jump"))
	b.add_node("air", AnimationNodeBlend2.new())
	b.connect_node("air", 0, "pace")
	b.connect_node("air", 1, "jump_clip")
	_armed_clip = _clip("Pistol_Aim_Neutral")
	b.add_node("armed_clip", _armed_clip)
	var armed := AnimationNodeBlend2.new()
	armed.filter_enabled = true
	for bone: String in UPPER:
		armed.set_filter_path(NodePath("%s:%s" % [_model.get_path_to(skeleton), bone]), true)
	b.add_node("armed", armed)
	b.connect_node("armed", 0, "air")
	b.connect_node("armed", 1, "armed_clip")
	var last := "armed"
	for shot: Array in [["throw", "Punch_Cross", true, 0.06, 0.22, 1.7], ["catch", "Interact", true, 0.12, 0.25, 2.6], ["land", "Jump_Land", false, 0.05, 0.25, 1.9], ["roll", "Roll", false, 0.08, 0.2, 1.75], ["wind", "Punch_Jab", true, 0.1, 0.1, 0.0], ["fire", "Pistol_Shoot", true, 0.02, 0.1, 1.6], ["swing", "Sword_Attack", true, 0.05, 0.2, 1.7]]:
		var one := AnimationNodeOneShot.new()
		one.fadein_time = shot[3]
		one.fadeout_time = shot[4]
		if shot[2]:
			one.filter_enabled = true
			for bone: String in UPPER:
				one.set_filter_path(NodePath("%s:%s" % [_model.get_path_to(skeleton), bone]), true)
		b.add_node(shot[0] + "_clip", _clip(shot[1]))
		b.add_node(shot[0] + "_pace", AnimationNodeTimeScale.new())
		b.connect_node(shot[0] + "_pace", 0, shot[0] + "_clip")
		b.add_node(shot[0], one)
		b.connect_node(shot[0], 0, last)
		b.connect_node(shot[0], 1, shot[0] + "_pace")
		last = shot[0]
	b.add_node("drive_clip", _clip("Driving"))
	b.add_node("drive", AnimationNodeBlend2.new())
	b.connect_node("drive", 0, last)
	b.connect_node("drive", 1, "drive_clip")
	b.connect_node("output", 0, "drive")
	tree.tree_root = b
	tree.active = true
	tree.set("parameters/throw_pace/scale", 1.7)
	tree.set("parameters/catch_pace/scale", 2.4)
	tree.set("parameters/land_pace/scale", 1.9)
	tree.set("parameters/roll_pace/scale", 1.75)
	tree.set("parameters/fire_pace/scale", 1.6)
	tree.set("parameters/swing_pace/scale", 1.7)


func move(speed: float, airborne: bool, seated: bool, dt: float) -> void:
	_speed = lerpf(_speed, speed, 1.0 - exp(-10.0 * dt))
	_air = move_toward(_air, float(airborne), dt * 7.0)
	_seat = move_toward(_seat, float(seated), dt * 5.0)
	tree.set("parameters/move/blend_position", _speed)
	if _look != null:
		_look.set_shader_parameter("wind", 0.25 + minf(_speed / 8.0, 1.0) * 0.75)
	tree.set("parameters/pace/scale", clampf(_speed / 7.2, 1.0, 1.25) if _speed > 6.0 else 1.0)
	tree.set("parameters/air/blend_amount", _air)
	tree.set("parameters/drive/blend_amount", _seat)
	_armed = move_toward(_armed, float(_weapon != ""), dt * 6.0)
	tree.set("parameters/armed/blend_amount", _armed)


## Take hold of a bike. The points are in the runner's space, left then right.
func grip(on: bool, dt: float, grips: Array[Vector3] = [], pegs: Array[Vector3] = []) -> void:
	rider.influence = move_toward(rider.influence, float(on), dt * 6.0)
	rider.active = rider.influence > 0.0
	if on:
		rider.grips = grips
		rider.pegs = pegs


## Take a weapon into the hand, or put it away with "".
func hold(id: String) -> void:
	if id == _weapon:
		return
	if _weapons.has(_weapon):
		_weapons[_weapon].visible = false
	_weapon = id
	if id == "":
		return
	if _fist == null:
		_fist = BoneAttachment3D.new()
		_fist.bone_name = "hand_r"
		skeleton.add_child(_fist)
	if not _weapons.has(id):
		var m := Weapons.model(id)
		m.transform = FIST["breaker" if id == "breaker" else "gun"]
		_fist.add_child(m)
		_weapons[id] = m
	_weapons[id].visible = true
	_armed_clip.animation = P + ("Sword_Idle" if id == "breaker" else "Pistol_Aim_Neutral")


func weapon_at(at: Vector3) -> Vector3:
	return _weapons[_weapon].global_transform * at if _weapons.has(_weapon) else hand()


func play(shot: String) -> void:
	tree.set("parameters/%s/request" % shot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func stop(shot: String) -> void:
	tree.set("parameters/%s/request" % shot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


func hand() -> Vector3:
	return skeleton.global_transform * (skeleton.get_bone_global_pose(_hand) * Vector3(0, 0.13, 0.03))
