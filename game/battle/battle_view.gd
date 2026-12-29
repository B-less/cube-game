class_name BattleView
extends Node3D
## Presentation adapter. Combat supplies contacts as
## {at: feet, health: current, max: full}. No ray hits or damage live here.
var g: Node
var fight := Fight.new()
var powers := Powers.new()
var screen := BattleHud.new()
var preview := false # true: GPT's pretend battle, without weapons or Shards
var recoil := 1.0 # how hard the last shot kicked
var contacts: Array[Dictionary] = []
var first := true
var foot := false
var trigger := false
var pressed := false
var sighted := false
var eye := Vector3.ZERO
var direction := Vector3.RIGHT
var rig := MeshInstance3D.new()
var pieces := SurfaceTool.new()
var spent := 0.0
var stride := 0.0
var dip := 0.0
var fall := 0.0
var spawn_index := 0
var lines: Array[MeshInstance3D] = []
var life: Array[float] = []
var next := 0


func setup(game: Node) -> void:
	g = game
	add_child(powers)
	powers.setup(fight)
	powers.hide()
	screen.view = self
	g.hud.battle = screen
	g.hud.add_child(screen)
	g.cam.add_child(rig)
	rig.hide()
	_hands()
	for i in 10:
		var beam := MeshInstance3D.new()
		beam.mesh = BoxMesh.new()
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		beam.material_override = mat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.hide()
		add_child(beam)
		lines.append(beam)
		life.append(0.0)
	fight.shot.connect(_trace)
	fight.hurt.connect(screen.hurt)
	fight.landed_hit.connect(screen.landed)
	fight.close_call.connect(_whizz)
	fight.burst.connect(_burst)
	fight.back.connect(_back)
	fight.powered.connect(func(id: String, _t: float): screen.note(Powers.ITEMS[id].name))
	fight.used.connect(func(id: String): screen.note(Powers.KIT[id].name))
	g.hud.menu_pressed.connect(screen.cancel)


func aim() -> Array[Vector3]:
	return [eye, direction]


func reduced() -> bool:
	return g.parts.settings.calm > .5


func _piece(p: Vector3, s: Vector3, col: String, angle := Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = s
	var basis := Basis.from_euler(angle)
	var arrays := mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		pieces.set_color(Color(col))
		pieces.set_normal(basis * normals[i])
		pieces.add_vertex(p + basis * vertices[i])


func _hands() -> void:
	# Local rig stays inside the runner's collision radius. Weapons.gd adds the weapon.
	pieces.begin(Mesh.PRIMITIVE_TRIANGLES)
	rig.scale = Vector3.ONE * .32
	for side in [-1, 1]:
		var p := Vector3(.245, -.275, -.338) if side == 1 else Vector3(-.119, -.327, -.46)
		var rot := Vector3(.44, side * .62, -side * .2)
		var hand := Vector3(.201, -.211, -.41) if side == 1 else Vector3(.064, -.218, -.645)
		_piece(p, Vector3(.119, .125, .44), "20384a", rot)
		_piece(p + Basis.from_euler(rot).z * -.073, Vector3(.134, .139, .063), "ce632d", rot)
		_piece(p + Basis.from_euler(rot).z * -.119, Vector3(.13, .137, .015), "83e5da", rot)
		_piece(hand, Vector3(.119, .099, .142), "17202e", rot * .56)
		for j in 4:
			_piece(hand + Vector3(.031 * side, .056, .038 - j * .028), Vector3(.048, .068, .024), "394b5b", Vector3(.16, 0, side * .29))

	pieces.index()
	rig.mesh = pieces.commit()
	rig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	rig.material_override = mat


func _trace(a: Vector3, b: Vector3, _weapon: String, _by: String) -> void:
	if not fight.on or not a.is_finite() or not b.is_finite() or a.distance_to(b) < .02: return
	var beam := lines[next]
	var axis := a.direction_to(b)
	var mine := a.distance_to(eye) < 2
	if mine: a += axis * minf(1.6, a.distance_to(b) * .5) # not a wall of light in front of the eye
	beam.position = (a + b) * .5
	beam.basis = Basis.looking_at(axis, Vector3.RIGHT if absf(axis.y) > .98 else Vector3.UP)
	var thick := .011 if mine else .03
	beam.scale = Vector3(thick, thick, maxf(.02, a.distance_to(b)))
	var local := mine
	beam.material_override.albedo_color = Color(1.4, 3, 3) if local else Color(1.7, .65, .09)
	beam.show()
	life[next] = .14
	next = (next + 1) % lines.size()
	if local: spent = .14


func _whizz(a: Vector3, b: Vector3, gap: float) -> void:
	if not fight.on or not a.is_finite() or not b.is_finite(): return
	screen.streak = Geometry3D.get_closest_point_to_segment(eye, a, b) - eye
	screen.whizz = .21
	g.sounds.play("flyby", -9.0 - gap * 3.0, randf_range(.86, 1.14))


func _burst(_by: String) -> void:
	screen.cancel()
	g.hud.clear_input()
	g.vel = Vector3.ZERO


func _back() -> void:
	var starts := Breakfield.starts()
	spawn_index = (spawn_index + 1) % starts.size()
	g.pos = starts[spawn_index] if preview else g.combat.safest()
	g.cam_yaw = atan2(900 - g.pos.x, -g.pos.z)
	g.cam_pitch = 0.0
	g.cam_at = g.pos + Vector3.UP * 1.5
	g.vel = Vector3.ZERO


func leave() -> void:
	if not fight.on: return
	fight.leave()
	g.world.field.light(false)
	foot = false
	g.hud.clear_input()
	screen.cancel()
	screen.reset()
	g.cam.near = .12
	g.cam_pitch = clampf(g.cam_pitch, -.12, 1.0)
	g.runner.visible = true
	powers.hide()
	rig.hide()
	for beam in lines: beam.hide()
	contacts.clear()


func frame(dt: float) -> void:
	var p: Vector3 = g.body.pos if g.me == g.Me.DRIVE else g.pos
	if not Breakfield.has_point(p):
		leave()
		return
	if not fight.on:
		fight.enter()
		fight.safe = 0.0
		spent = 0.0
		dip = 0.0
		first = true
		g.world.field.light(true)
		powers.show()
		g.cam_pitch = 0
		if preview:
			for spot in Breakfield.shard_spots():
				contacts.append({"at": spot, "health": 72.0, "max": 100.0})
	if foot != (g.me == g.Me.FOOT):
		screen.cancel()
		# Keep the steering finger down when driving onto the island.
		if foot or g.hud.aiming: g.hud.clear_input()
		foot = g.me == g.Me.FOOT
		g.cam.near = .035 if foot else .12
		if not foot: g.cam_pitch = clampf(g.cam_pitch, -.12, 1.0)
	rig.hide()
	eye = p + Vector3.UP * 1.62
	if preview and foot and not screen.choosing:
		fight.demo(dt, eye)
	else:
		fight.frame(dt)
	powers.frame(dt, p, foot)
	for i in lines.size():
		if life[i] > 0:
			life[i] -= dt
			lines[i].visible = life[i] > 0
	screen.tick(dt)
	if not foot: return
	trigger = (pressed or g.hud._has("fire") or key_fire()) and fight.standing() and not screen.choosing
	pressed = false
	sighted = (g.hud._has("scope") or (Input.is_key_pressed(KEY_SHIFT) and not g.chat.is_open)) and fight.standing() and not screen.choosing
	spent = maxf(0, spent - dt)
	if preview:
		if trigger and spent <= 0: spent = .18
		fight.charge = 1.0 - spent / .18
	if g.it == g.It.POCKET: g._cube.hide()
	g.runner.visible = not first and fight.standing()
	rig.visible = first and fight.standing() and not screen.choosing and not scoped()
	var steady := .12 if reduced() else 1.0
	var speed := minf(1.0, Vector2(g.vel.x, g.vel.z).length() / 8)
	if g._on_ground():
		if fall < -4.5: dip = .075
		stride += speed * dt * 12
	fall = g.vel.y
	dip = move_toward(dip, 0, dt * .48)
	eye = g.pos + Vector3.UP * (1.62 + (.019 * sin(stride) * speed - dip) * steady)
	var gain := .46 if sighted else 1.0
	var far := 24 if fight.weapon == "needle" else 48
	if sighted and fight.weapon == "needle": gain = .24
	g.cam_yaw -= g.hud.look.x * .0045 * gain
	g.cam_pitch = clampf(g.cam_pitch + g.hud.look.y * .0034 * gain, -1.3, 1.28)
	g.hud.look = Vector2.ZERO
	direction = Vector3(sin(g.cam_yaw) * cos(g.cam_pitch), -sin(g.cam_pitch), cos(g.cam_yaw) * cos(g.cam_pitch))
	g.cam_at = eye
	g.cam.position = eye if first else pull_back(eye, eye - direction * (2.4 if sighted else 4.2))
	if g.cam.position.distance_to(eye) < .5: g.runner.visible = false
	g.cam.look_at(g.cam.position + direction)
	g.cam.fov = lerpf(g.cam.fov, far if sighted else 70, 1 - exp(-16 * dt))
	var kick := spent / .18 * recoil
	rig.position = Vector3(-.039 if sighted else 0, .023 if sighted else 0, 0)
	rig.position += Vector3(.004 * cos(stride) * speed, .006 * sin(stride) * speed - dip * .19, kick * .019) * steady
	if sighted: rig.position.x = 0.0
	rig.rotation.x = kick * .064 * steady
	g.shake = 0.0
	g.punch = 0.0


func scoped() -> bool: # looking through the Needle
	return first and sighted and fight.weapon == "needle"


func key_fire() -> bool:
	return Input.is_key_pressed(KEY_F) and not g.chat.is_open


func pull_back(a: Vector3, b: Vector3) -> Vector3:
	var dist := a.distance_to(b)
	for w in g.world.map.walls_near(a) + g.world.map.walls_near(b):
		var hit: Variant = w.grow(.16).intersects_segment(a, b)
		if hit != null: dist = minf(dist, a.distance_to(hit))
	var ray := a.direction_to(b)
	for i in range(1, ceili(dist / .16) + 1):
		var p := a + ray * minf(dist, i * .16)
		if p.y < Breakfield.ground(p.x, p.z) + .18: return a + ray * ((i - 1) * .16)
	return a + ray * dist
