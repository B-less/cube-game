class_name Powers
extends Node3D
## Only hand effects to Fight. Weapons read Fight.boost("damage"/"rate").
const ITEMS := {
	"patch": {"name": "Patch", "heal": 40.0},
	"plate": {"name": "Plate", "shield": 32.0},
	"slip": {"name": "Slip", "speed": 1.2, "seconds": 7.0},
	"coil": {"name": "Coil", "rate": 1.2, "seconds": 6.0},
	"prism": {"name": "Prism", "damage": 1.15, "seconds": 5.0},
}
const COLORS := ["72ff90", "59e5ff", "ffda60", "eb9afe", "ff885a"]
const KIT := {
	"surge": {"name": "Surge", "wait": 14.0, "seconds": 3.0, "speed": 1.45, "tip": "Bike burst   /   3 s faster"},
	"brace": {"name": "Brace", "wait": 18.0, "shield": 24.0, "tip": "Robot armour   /   +24 shield"},
	"lift": {"name": "Lift", "wait": 12.0, "tip": "Glider launch   /   jump higher"},
	"mend": {"name": "Mend", "wait": 24.0, "heal": 22.0, "tip": "Bridge weave   /   +22 health"},
}
var chosen := ["surge", "brace"]
var drops: Array[Dictionary] = []
var fight: Fight
var spin := 0.0


func setup(f: Fight) -> void:
	fight = f
	fight.powers = ITEMS.duplicate(true)
	fight.skills = KIT.duplicate(true)
	var shape := BoxMesh.new()
	shape.size = Vector3.ONE * .78
	for i in Breakfield.STORES.size():
		var p := Breakfield.at(Breakfield.STORES[i])
		var obj := MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(COLORS[i % 5])
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = .52
		obj.mesh = shape
		obj.material_override = mat
		obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		obj.position = p + Vector3.UP
		add_child(obj)
		drops.append({"obj": obj, "p": p, "id": ITEMS.keys()[i % 5], "wait": 0.0, "color": mat.albedo_color})


func use(slot: int, g: Node) -> void:
	var id: String = chosen[slot]
	if id == "lift" and not g._on_ground(): return
	if id == "brace" and fight.shield >= Fight.SHIELD: return
	if id == "mend" and fight.health >= Fight.HEALTH: return
	if fight.use(id) and id == "lift":
		g.vel.y = 11.5


func frame(dt: float, p: Vector3, foot: bool) -> void:
	spin += dt
	for d in drops:
		d.wait = maxf(0, d.wait - dt)
		var dist := p.distance_squared_to(d.p)
		d.obj.visible = d.wait <= 0 and dist < 110 * 110
		if not d.obj.visible: continue
		d.obj.rotation = Vector3(.64, spin * 1.45, .78)
		d.obj.position.y = d.p.y + 1.08 + .16 * sin(spin * 2)
		if not foot or dist > 2.25 or fight.active.has(d.id): continue
		if d.id == "patch" and fight.health >= Fight.HEALTH: continue
		if d.id == "plate" and fight.shield >= Fight.SHIELD: continue
		if fight.take(d.id):
			d.wait = 25.0
			d.obj.hide()
