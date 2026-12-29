class_name AnimeStyle
extends RefCounted
# One place for the anime fantasy art direction of the world (World Visual Overhaul 001).
# It builds and shares every world material, so terrain, trees, rocks, grass, water and
# sky all use the same lighting idea and palette:
#   - cel shading core from "Anime Toon Shader for Godot (Free)" by Francisco Cidade (CC0)
#     (shaders/anime/anime.gdshader + anime_outline.gdshader)
#   - project shaders in shaders/world/ for ground, wind-swept foliage, grass, sea/streams
#     and the painted sky, built on the same cel bands and cool violet shade colour.
# Materials are cached, so the 5000+ trees / 1100 rocks share a few materials.

const DIR_ANIME := "res://shaders/anime/"
const DIR_WORLD := "res://shaders/world/"
const SHADER_ANIME := DIR_ANIME + "anime.gdshader"
const SHADER_OUTLINE := DIR_ANIME + "anime_outline.gdshader"
const SHADER_OUTLINE_ALPHA := DIR_WORLD + "outline_alpha.gdshader"
const SHADER_FOLIAGE := DIR_WORLD + "foliage_wind.gdshader"
const SHADER_GRASS := DIR_WORLD + "grass_anime.gdshader"
const SHADER_TERRAIN := DIR_WORLD + "terrain_anime.gdshader"
const SHADER_WATER := DIR_WORLD + "water_anime.gdshader"
const SHADER_SKY := DIR_WORLD + "sky_anime.gdshader"

# Anime fantasy palette: warm sunlit colour, cool violet-blue shade, ink line colour.
const OUTLINE_COLOR := Color(0.10, 0.08, 0.17)
const SHADOW_COLOR := Color(0.60, 0.64, 0.92)
const DEEP_SHADOW_COLOR := Color(0.44, 0.48, 0.78)
const RIM_COLOR := Color(0.82, 0.96, 1.0)
const SUN_COLOR := Color(1.0, 0.95, 0.84)
const SUN_ENERGY := 1.34
const FILL_COLOR := Color(0.62, 0.78, 1.0)
const FILL_ENERGY := 0.24
const ENV_AMBIENT_ENERGY := 0.52

# Ground palette (final environment materials, easy to recolour later).
const GROUND_LIT_TINT := Color(1.10, 1.05, 0.92)
const GROUND_SHADE_TINT := Color(0.55, 0.65, 0.88)

static var _shaders := {}
static var _materials := {}

static func shader(path: String) -> Shader:
	if not _shaders.has(path):
		_shaders[path] = load(path)
	return _shaders[path]

# Drop all cached materials (tests call this when they change nothing; hot reload).
static func clear_cache() -> void:
	_materials.clear()

static func _get_or_make(key: String, builder: Callable) -> ShaderMaterial:
	if not _materials.has(key):
		_materials[key] = builder.call()
	return _materials[key]

# Ink outline for the next_pass of an anime material. Width is in pixels of a 1080 line
# screen; the line fades out with distance so far trees and rocks stay clean.
static func make_outline(width := 1.5, fade_start := 26.0, fade_end := 90.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(SHADER_OUTLINE)
	m.set_shader_parameter(&"outline_color", OUTLINE_COLOR)
	m.set_shader_parameter(&"outline_width", width)
	m.set_shader_parameter(&"outline_variation", 0.35)
	m.set_shader_parameter(&"variation_scale", 2.2)
	m.set_shader_parameter(&"outline_fade_start", fade_start)
	m.set_shader_parameter(&"outline_fade_end", fade_end)
	return m

# Ink outline for alpha cut-out foliage: same brush line, cut by the leaf picture.
static func make_outline_alpha(texture: Texture2D, cutoff := 0.25, width := 1.4, fade_start := 24.0, fade_end := 80.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(SHADER_OUTLINE_ALPHA)
	m.set_shader_parameter(&"outline_color", OUTLINE_COLOR)
	m.set_shader_parameter(&"outline_width", width)
	m.set_shader_parameter(&"outline_variation", 0.35)
	m.set_shader_parameter(&"variation_scale", 2.2)
	m.set_shader_parameter(&"outline_fade_start", fade_start)
	m.set_shader_parameter(&"outline_fade_end", fade_end)
	if texture != null:
		m.set_shader_parameter(&"alpha_texture", texture)
		m.set_shader_parameter(&"use_alpha", true)
		m.set_shader_parameter(&"alpha_cutoff", cutoff)
	else:
		m.set_shader_parameter(&"use_alpha", false)
	return m

# Solid cel shaded surface with texture (bark, rock): anime.gdshader + ink outline.
static func solid_material(key: String, texture: Texture2D, outline := true, rim := 0.22, spec := 0.0, tint := Color(1, 1, 1)) -> ShaderMaterial:
	return _get_or_make(key + "_" + tint.to_html(false), func() -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = shader(SHADER_ANIME)
		m.set_shader_parameter(&"albedo", tint)
		if texture != null:
			m.set_shader_parameter(&"albedo_texture", texture)
		m.set_shader_parameter(&"shadow_color", SHADOW_COLOR)
		m.set_shader_parameter(&"deep_shadow_color", DEEP_SHADOW_COLOR)
		m.set_shader_parameter(&"light_threshold", 0.05)
		m.set_shader_parameter(&"deep_threshold", -0.40)
		m.set_shader_parameter(&"edge_softness", 0.05)
		m.set_shader_parameter(&"rim", rim)
		m.set_shader_parameter(&"rim_color", RIM_COLOR)
		m.set_shader_parameter(&"rim_width", 0.30)
		m.set_shader_parameter(&"rim_follows_light", 0.5)
		m.set_shader_parameter(&"spec_amount", spec)
		if outline:
			m.next_pass = make_outline(1.5, 26.0, 90.0)
		return m)

# Tree canopy: anime cel shading + wind + leaf alpha cut-out + outline.
static func foliage_material(key: String, texture: Texture2D, tint: Color, wind_height: float, outline := true) -> ShaderMaterial:
	return _get_or_make(key, func() -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = shader(SHADER_FOLIAGE)
		m.set_shader_parameter(&"albedo", tint)
		if texture != null:
			m.set_shader_parameter(&"albedo_texture", texture)
		m.set_shader_parameter(&"alpha_cut", true)
		m.set_shader_parameter(&"alpha_cutoff", 0.36)
		m.set_shader_parameter(&"wind_strength", 0.30)
		m.set_shader_parameter(&"wind_speed", 1.15)
		m.set_shader_parameter(&"wind_height", wind_height)
		m.set_shader_parameter(&"shadow_color", Color(0.62, 0.68, 0.90))
		m.set_shader_parameter(&"deep_shadow_color", Color(0.40, 0.46, 0.72))
		m.set_shader_parameter(&"light_threshold", 0.05)
		m.set_shader_parameter(&"deep_threshold", -0.42)
		m.set_shader_parameter(&"edge_softness", 0.07)
		m.set_shader_parameter(&"rim", 0.14)
		m.set_shader_parameter(&"rim_color", RIM_COLOR)
		m.set_shader_parameter(&"rim_width", 0.26)
		m.set_shader_parameter(&"rim_follows_light", 0.35)
		if outline:
			m.next_pass = make_outline_alpha(texture, 0.36, 1.0, 14.0, 46.0)
		return m)

# Terrain ground: painted vertex colours + detail daubs + soft cel sun.
static func terrain_material(detail_texture: Texture2D) -> ShaderMaterial:
	return _get_or_make("terrain", func() -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = shader(SHADER_TERRAIN)
		if detail_texture != null:
			m.set_shader_parameter(&"detail_texture", detail_texture)
		m.set_shader_parameter(&"lit_tint", GROUND_LIT_TINT)
		m.set_shader_parameter(&"shade_tint", GROUND_SHADE_TINT)
		m.set_shader_parameter(&"detail_strength", 0.62)
		return m)

# Curved grass blades (vertex colours, no texture) for the grass field MultiMeshes.
static func grass_material(wind_strength := 0.30) -> ShaderMaterial:
	return _get_or_make("grass_blade_%.2f" % wind_strength, func() -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = shader(SHADER_GRASS)
		m.set_shader_parameter(&"use_texture", false)
		m.set_shader_parameter(&"wind_strength", wind_strength)
		m.set_shader_parameter(&"wind_speed", 1.7)
		m.set_shader_parameter(&"wind_height", 0.6)
		return m)

# Quaternius flowers / ferns / bushes / tall grass cards: texture + wind + soft cel light.
static func cover_material(key: String, texture: Texture2D, tint: Color, wind_height: float, alpha_cut: bool, wind_strength := 0.26) -> ShaderMaterial:
	return _get_or_make(key, func() -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = shader(SHADER_GRASS)
		m.set_shader_parameter(&"use_texture", true)
		if texture != null:
			m.set_shader_parameter(&"albedo_texture", texture)
		m.set_shader_parameter(&"tint", tint)
		m.set_shader_parameter(&"alpha_cut", alpha_cut)
		m.set_shader_parameter(&"alpha_cutoff", 0.3)
		m.set_shader_parameter(&"wind_strength", wind_strength)
		m.set_shader_parameter(&"wind_speed", 1.5)
		m.set_shader_parameter(&"wind_height", wind_height)
		return m)

# Sea and stream water.
static func water_material(key: String, vertex_color_foam: bool, use_depth: bool) -> ShaderMaterial:
	return _get_or_make(key, func() -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = shader(SHADER_WATER)
		m.set_shader_parameter(&"vertex_color_foam", vertex_color_foam)
		m.set_shader_parameter(&"use_depth", use_depth)
		if vertex_color_foam:
			m.set_shader_parameter(&"flow_scale", 0.35)
		return m)

# Painted anime sky for the WorldEnvironment.
static func sky_material() -> ShaderMaterial:
	return _get_or_make("sky", func() -> ShaderMaterial:
		var m := ShaderMaterial.new()
		m.shader = shader(SHADER_SKY)
		return m)

# Shared mesh of one pack model (gltf), with its two own materials replaced by anime
# materials chosen by material name. Used by trees, rocks and ground cover.
static func pack_mesh_cached(cache: Dictionary, key: String, model_path: String, material_for: Callable) -> Mesh:
	if cache.has(key):
		return cache[key]
	var scene := load(model_path) as PackedScene
	var result: Mesh = null
	if scene != null:
		var inst := scene.instantiate()
		var mi := _first_mesh_instance(inst)
		if mi != null and mi.mesh != null:
			var src := mi.mesh
			var mesh := src.duplicate() as Mesh
			for si in mesh.get_surface_count():
				var src_mat: Material = src.surface_get_material(si)
				var mat_name := ""
				if src_mat != null:
					mat_name = src_mat.resource_name
				var new_mat: Material = material_for.call(mat_name, src_mat)
				if new_mat != null:
					mesh.surface_set_material(si, new_mat)
			result = mesh
		inst.free()
	cache[key] = result
	return result

# Shared anime lighting rig for the world and the visual test area: warm sun with
# crisp shadows, a soft cool fill light, the painted sky and the graded environment.
# Returns {"sun", "fill", "world_environment"}.
static func build_sky_and_lights(host: Node3D) -> Dictionary:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-44.0, -36.0, 0.0)
	sun.light_energy = SUN_ENERGY
	sun.light_color = SUN_COLOR
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 0.7
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.4
	sun.light_angular_distance = 0.25
	host.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.name = "FillLight"
	fill.rotation_degrees = Vector3(-32.0, 142.0, 0.0)
	fill.light_energy = FILL_ENERGY
	fill.light_color = FILL_COLOR
	fill.shadow_enabled = false
	fill.light_specular = 0.0
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	host.add_child(fill)

	var sky := Sky.new()
	sky.sky_material = sky_material()
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.62, 0.76, 0.96)
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_energy = ENV_AMBIENT_ENERGY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_intensity = 0.32
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.06
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.68, 0.84, 0.98)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.20
	env.fog_depth_begin = 190.0
	env.fog_depth_end = 600.0
	env.fog_density = 0.6
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.35
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	host.add_child(we)
	return {"sun": sun, "fill": fill, "world_environment": we}

static func _first_mesh_instance(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n as MeshInstance3D
	for ch in n.get_children():
		var found := _first_mesh_instance(ch)
		if found != null:
			return found
	return null

# The texture of a gltf surface material (or null).
static func material_texture(mat: Material) -> Texture2D:
	if mat is BaseMaterial3D:
		return (mat as BaseMaterial3D).albedo_texture
	return null
