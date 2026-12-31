class_name Look
extends Node3D
## The look of the game, brought over from RIFTLINE: evening sun, sky, haze, and
## surfaces that draw concrete, brick, asphalt and steel without texture files.
## Everything that wants a material asks for it by name: look.mats["brick"].

const FULL := preload("res://game/gfx/surface.gdshader")
const LITE := preload("res://game/gfx/surface_lite.gdshader")
const FOLIAGE := preload("res://game/gfx/foliage.gdshader")
const WATER := preload("res://game/gfx/water.gdshader")
const SETTINGS := "user://graphics.cfg"
const NAMES := ["Low", "Medium", "High"]

signal quality_changed(level: int)

var mats := {}
var env: Environment
var sun: DirectionalLight3D
var quality := 1
var view_distance := 260.0

var _surfaces: Array[ShaderMaterial] = []
var _fine: NoiseTexture2D
var _macro: NoiseTexture2D
var _bump: NoiseTexture2D


static var _glow: GradientTexture2D


func _ready() -> void:
	_fine = _noise(11, 0.022, 5, false)
	_macro = _noise(73, 0.006, 3, false)
	_bump = _noise(29, 0.03, 4, true)
	_make_materials()
	_make_light()


func _noise(seed_value: int, frequency: float, octaves: int, normal_map: bool) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_value
	n.frequency = frequency
	n.fractal_octaves = octaves
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.generate_mipmaps = true
	t.as_normal_map = normal_map
	t.bump_strength = 6.0
	t.noise = n
	return t


func _surface(id: String, type: int, a: Color, b: Color, extra := {}) -> void:
	var m := ShaderMaterial.new()
	m.shader = FULL
	m.set_shader_parameter("surface_type", type)
	m.set_shader_parameter("base_color", a)
	m.set_shader_parameter("base_color_b", b)
	m.set_shader_parameter("noise_fine", _fine)
	m.set_shader_parameter("noise_macro", _macro)
	m.set_shader_parameter("noise_normal", _bump)
	m.set_shader_parameter("merged", true)
	for key: String in extra:
		m.set_shader_parameter(key, extra[key])
	_surfaces.append(m)
	mats[id] = m


func _plain(id: String, color: Color, rough: float, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	mats[id] = m
	return m


func _make_materials() -> void:
	var worn := Color(0.35, 0.33, 0.31)
	_surface("road", 1, Color(0.25, 0.25, 0.26), Color(0.20, 0.20, 0.21), {
		"roughness_base": 0.92, "bump_strength": 0.3, "puddle_amount": 0.30, "dirt_amount": 0.0, "tex_scale": 0.45})
	_surface("asphalt", 1, Color(0.33, 0.33, 0.34), Color(0.27, 0.27, 0.28), {
		"roughness_base": 0.92, "bump_strength": 0.28, "puddle_amount": 0.07, "dirt_amount": 0.0, "tex_scale": 0.45})
	_surface("pavement", 0, Color(0.56, 0.55, 0.52), Color(0.47, 0.46, 0.43), {
		"roughness_base": 0.88, "bump_strength": 0.5, "dirt_amount": 0.3, "slab_size": 2.0})
	_surface("concrete", 0, Color(0.60, 0.59, 0.56), Color(0.50, 0.49, 0.46), {
		"roughness_base": 0.88, "bump_strength": 0.7, "dirt_amount": 0.45, "edge_wear": 0.5, "wear_color": Color(0.70, 0.69, 0.66)})
	_surface("deck", 0, Color(0.50, 0.50, 0.49), Color(0.42, 0.42, 0.41), {
		"roughness_base": 0.85, "bump_strength": 0.5, "dirt_amount": 0.25, "slab_size": 4.0, "edge_wear": 0.6, "wear_color": Color(0.72, 0.70, 0.64)})
	_surface("hazard", 0, Color(0.82, 0.62, 0.12), Color(0.72, 0.53, 0.10), {
		"roughness_base": 0.7, "bump_strength": 0.5, "dirt_amount": 0.4, "edge_wear": 1.0, "wear_color": Color(0.55, 0.54, 0.51)})
	_surface("grass", 5, Color(0.22, 0.32, 0.12), Color(0.36, 0.38, 0.17), {
		"dirt_color": Color(0.17, 0.15, 0.09), "roughness_base": 0.95, "bump_strength": 0.5, "tex_scale": 0.3, "merged": false})
	_surface("dirt", 0, Color(0.38, 0.31, 0.22), Color(0.31, 0.25, 0.18), {
		"roughness_base": 0.96, "bump_strength": 0.8, "dirt_amount": 0.2, "tex_scale": 0.5})
	_surface("rock", 0, Color(0.46, 0.45, 0.42), Color(0.36, 0.35, 0.33), {
		"roughness_base": 0.9, "bump_strength": 1.2, "dirt_amount": 0.3, "tex_scale": 0.6})
	# walls: the same surface, plain or with windows
	var walls := {
		"brick": [6, Color(0.50, 0.22, 0.15), Color(0.62, 0.32, 0.22), Color(0.62, 0.60, 0.55), 0.4, Color(0.10, 0.22, 0.20)],
		"brown": [6, Color(0.40, 0.29, 0.21), Color(0.50, 0.38, 0.28), Color(0.56, 0.53, 0.48), 0.4, Color(0.30, 0.10, 0.08)],
		"plaster": [7, Color(0.78, 0.74, 0.64), Color(0.70, 0.66, 0.56), Color(0.55, 0.40, 0.30), 0.35, Color(0.12, 0.18, 0.28)],
		"ochre": [7, Color(0.74, 0.56, 0.34), Color(0.66, 0.49, 0.29), Color(0.62, 0.58, 0.50), 0.35, Color(0.18, 0.12, 0.10)],
		"blue": [7, Color(0.50, 0.60, 0.66), Color(0.44, 0.53, 0.58), Color(0.70, 0.68, 0.62), 0.35, Color(0.32, 0.24, 0.10)],
		"panel": [2, Color(0.17, 0.19, 0.25), Color(0.13, 0.15, 0.20), Color(0.42, 0.46, 0.54), 0.3, Color(0.10, 0.30, 0.34)],
		"slab": [0, Color(0.62, 0.61, 0.58), Color(0.54, 0.53, 0.50), Color(0.45, 0.44, 0.42), 0.6, Color(0.14, 0.15, 0.17)],
	}
	for id: String in walls:
		var w: Array = walls[id]
		var look := {"wear_color": w[3], "dirt_amount": 0.5, "bump_strength": w[4], "sign_color": w[5]}
		_surface(id, w[0], w[1], w[2], look)
		_surface(id + "_w", w[0], w[1], w[2], look.merged({"windows": 1}))
		_surface(id + "_h", w[0], w[1], w[2], look.merged({"windows": 3}))
	_surface("tower_w", 0, Color(0.30, 0.33, 0.36), Color(0.26, 0.29, 0.32), {
		"windows": 2, "roughness_base": 0.4, "metallic_base": 0.4, "wear_color": Color(0.50, 0.52, 0.54), "dirt_amount": 0.2, "bump_strength": 0.2})
	_surface("tower2_w", 0, Color(0.46, 0.38, 0.30), Color(0.42, 0.34, 0.27), {
		"windows": 2, "roughness_base": 0.4, "metallic_base": 0.4, "wear_color": Color(0.58, 0.50, 0.42), "dirt_amount": 0.2, "bump_strength": 0.2})
	_surface("roof", 8, Color(0.36, 0.17, 0.13), Color(0.28, 0.14, 0.11), {"dirt_amount": 0.3, "bump_strength": 0.5})
	_surface("roof_grey", 8, Color(0.30, 0.31, 0.33), Color(0.24, 0.25, 0.27), {"dirt_amount": 0.3, "bump_strength": 0.5})
	_surface("wood", 4, Color(0.58, 0.43, 0.27), Color(0.46, 0.33, 0.21), {"roughness_base": 0.85, "bump_strength": 0.5, "tex_scale": 0.6})
	_surface("barn", 4, Color(0.52, 0.14, 0.10), Color(0.42, 0.12, 0.09), {"dirt_amount": 0.5, "edge_wear": 0.4, "wear_color": Color(0.45, 0.35, 0.25)})
	_surface("sheet", 3, Color(0.70, 0.71, 0.70), Color(0.60, 0.61, 0.60), {
		"metallic_base": 0.45, "roughness_base": 0.5, "bump_strength": 0.3, "rust_amount": 0.2, "dirt_amount": 0.55, "corrugation_freq": 2.2, "tex_scale": 0.4})
	_surface("steel", 2, Color(0.44, 0.45, 0.46), Color(0.36, 0.37, 0.38), {"metallic_base": 0.7, "roughness_base": 0.45, "bump_strength": 0.6, "rust_amount": 0.18})
	_surface("steel_dark", 2, Color(0.14, 0.14, 0.15), Color(0.11, 0.11, 0.12), {"metallic_base": 0.6, "roughness_base": 0.55, "bump_strength": 0.4, "rust_amount": 0.2})
	_surface("steel_yellow", 2, Color(0.82, 0.58, 0.10), Color(0.74, 0.50, 0.08), {
		"metallic_base": 0.35, "roughness_base": 0.5, "rust_amount": 0.22, "edge_wear": 0.6, "wear_color": worn, "wear_metallic": 0.9})
	_surface("white", 2, Color(0.86, 0.86, 0.83), Color(0.78, 0.78, 0.75), {"metallic_base": 0.1, "roughness_base": 0.6, "rust_amount": 0.1, "dirt_amount": 0.4})
	var boxes := [Color(0.50, 0.17, 0.12), Color(0.16, 0.30, 0.48), Color(0.20, 0.36, 0.26), Color(0.55, 0.55, 0.53), Color(0.72, 0.36, 0.12)]
	for i in boxes.size():
		_surface("container%d" % i, 3, boxes[i], (boxes[i] as Color).darkened(0.12), {
			"metallic_base": 0.3, "roughness_base": 0.55, "bump_strength": 0.35, "rust_amount": 0.32, "edge_wear": 0.7,
			"wear_color": Color(0.30, 0.22, 0.17), "wear_metallic": 0.4, "dirt_amount": 0.45, "tex_scale": 0.5})
	_plain("glass", Color(0.07, 0.10, 0.12), 0.07, 0.5)
	_plain("paint", Color(0.82, 0.80, 0.72), 0.75)
	_plain("paint_yellow", Color(0.85, 0.64, 0.18), 0.75)
	_plain("lamp", Color(1.0, 0.86, 0.62), 0.5, 0.0, 2.2)
	for n: Array in [["neon_lime", Color(0.55, 1.0, 0.08)], ["neon_aqua", Color(0.05, 0.85, 1.0)], ["neon_orange", Color(1.0, 0.36, 0.04)], ["neon_pink", Color(1.0, 0.12, 0.50)], ["neon_violet", Color(0.45, 0.25, 1.0)]]:
		var tube := _plain(n[0], n[1], 0.6, 0.0, 1.25)
		tube.albedo_color = (n[1] as Color).darkened(0.7) # keeps the colour deep in sunlight
	_plain("rubber", Color(0.05, 0.05, 0.055), 0.85)
	_plain("bark", Color(0.30, 0.22, 0.15), 0.95)
	_plain("car0", Color(0.55, 0.12, 0.10), 0.3, 0.5)
	_plain("car1", Color(0.75, 0.76, 0.78), 0.3, 0.5)
	_plain("car2", Color(0.12, 0.20, 0.32), 0.3, 0.5)
	_plain("cube", Color(0.78, 1.0, 0.24), 0.4, 0.0, 1.6)
	for n: String in ["neon_lime", "neon_aqua", "neon_orange", "neon_pink", "neon_violet"]:
		mats["pool_" + n] = light_pool(mats[n].emission)
	var shade := _plain("shade", Color(0.03, 0.03, 0.06, 0.46), 1.0)
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.render_priority = -1
	for f: Array in [["pine", Color(0.13, 0.30, 0.13), Color(0.24, 0.40, 0.17), 0.25], ["leaf", Color(0.20, 0.33, 0.12), Color(0.38, 0.42, 0.14), 0.35], ["tuft", Color(0.30, 0.42, 0.16), Color(0.52, 0.50, 0.24), 6.0]]:
		var m := ShaderMaterial.new()
		m.shader = FOLIAGE
		m.set_shader_parameter("col_a", f[1])
		m.set_shader_parameter("col_b", f[2])
		m.set_shader_parameter("sway", f[3])
		mats[f[0]] = m
	var sea := ShaderMaterial.new()
	sea.shader = WATER
	sea.set_shader_parameter("noise_normal", _bump)
	sea.set_shader_parameter("noise_macro", _macro)
	sea.set_shader_parameter("shallow_color", Color(0.07, 0.20, 0.22))
	mats["sea"] = sea


## The round patch of light a lamp throws on the street.
static func light_pool(color: Color) -> StandardMaterial3D:
	var pool := StandardMaterial3D.new()
	pool.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pool.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pool.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pool.disable_fog = true
	pool.albedo_color = color * 0.55
	pool.albedo_texture = _round_glow()
	return pool


static func _round_glow() -> GradientTexture2D:
	if _glow == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1))
		g.set_color(1, Color(0, 0, 0))
		g.add_point(0.45, Color(0.32, 0.32, 0.32))
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 64
		_glow.height = 64
	return _glow


func _make_light() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.055, 0.075, 0.23)
	sky.sky_horizon_color = Color(0.86, 0.36, 0.50)
	sky.sky_curve = 0.16
	sky.ground_bottom_color = Color(0.16, 0.13, 0.24)
	sky.ground_horizon_color = Color(0.55, 0.28, 0.44)
	sky.sun_angle_max = 22.0
	sky.sun_curve = 0.06
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.glow_intensity = 0.75
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.32, 0.24, 0.46)
	env.fog_sky_affect = 0.2
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.06
	var holder := WorldEnvironment.new()
	holder.environment = env
	add_child(holder)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-24.0, 128.0, 0.0)
	sun.light_color = Color(1.0, 0.70, 0.56)
	sun.light_energy = 1.35
	sun.shadow_blur = 1.4
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	add_child(sun)


## 0 is for tablets like the SM1: no real-time shadows, half resolution, simple shading.
func set_quality(level: int, save := true) -> void:
	quality = clampi(level, 0, 2)
	var low := quality == 0
	var vp := get_viewport()
	vp.scaling_3d_scale = [0.55, 0.8, 1.0][quality]
	vp.msaa_3d = Viewport.MSAA_2X if quality == 2 and not OS.has_feature("mobile") else Viewport.MSAA_DISABLED
	view_distance = [170.0, 280.0, 420.0][quality]
	env.fog_density = [0.0055, 0.0026, 0.0017][quality]
	env.fog_aerial_perspective = 0.0 if low else 0.45
	env.fog_sun_scatter = 0.0 if low else 0.35
	env.glow_enabled = not low
	env.adjustment_enabled = not low
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution = 0.0
	env.ambient_light_color = Color(0.46, 0.45, 0.64)
	env.ambient_light_energy = 0.95 if low else 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED if low else Environment.REFLECTION_SOURCE_SKY
	sun.shadow_enabled = not low
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if quality < 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 55.0 if quality < 2 else 110.0
	RenderingServer.directional_shadow_atlas_set_size(2048 if quality < 2 else 4096, true)
	RenderingServer.global_shader_parameter_set("rl_detail", float(quality))
	RenderingServer.global_shader_parameter_set("rl_lite_sun_dir", -sun.global_basis.z)
	RenderingServer.global_shader_parameter_set("rl_lite_sun_col", sun.light_color * sun.light_energy)
	RenderingServer.global_shader_parameter_set("rl_lite_amb", env.ambient_light_color * env.ambient_light_energy)
	for m in _surfaces:
		m.shader = LITE if low else FULL
	if save:
		var cfg := ConfigFile.new()
		cfg.set_value("graphics", "quality", quality)
		cfg.save(SETTINGS)
	quality_changed.emit(quality)


## First start: pick a level from the graphics chip. After that, the player's choice.
func load_quality() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		set_quality(cfg.get_value("graphics", "quality", 1), false)
		return
	var chip := RenderingServer.get_video_adapter_name().to_lower()
	for weak in ["powervr", "mali-4", "mali-t", "mali-g31", "mali-g51", "mali-g52", "mali-g57", "adreno (tm) 3", "adreno (tm) 4", "adreno (tm) 5", "adreno (tm) 60"]:
		if chip.contains(weak):
			set_quality(0, false)
			return
	set_quality(1 if OS.has_feature("mobile") else 2, false)
