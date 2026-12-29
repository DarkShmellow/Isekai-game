class_name GameSettings
extends RefCounted
# Graphics settings of Isekai MMO: quality preset, render scale, render distance and
# Distant Tree LOD (trees keep their full model at any distance when it is OFF).
# One place loads, saves, cleans and applies them, so the settings menu and the tests
# use the same code. Saved in user://settings.cfg with ConfigFile.
#
# Quality preset:
#   Low    = no MSAA, sun shadows off
#   Medium = 2x MSAA, sun shadows up to 45 m
#   High   = 4x MSAA, sun shadows up to 90 m
# Render scale: 3D render scale (Window.scaling_3d_scale), 0.5 .. 1.0. This works on
#   Android too, where changing the real display resolution is not supported.
# Render distance: camera far plane + fog start/end. Objects fade into the haze before
#   the far plane, so they do not pop out abruptly. Far objects are not drawn at all.

const SAVE_PATH := "user://settings.cfg"
const SECTION := "graphics"

const QUALITY_NAMES := ["Low", "Medium", "High"]
# msaa uses Viewport.MSAA_* values: 0 off, 1 = 2x, 2 = 4x.
const QUALITY_PRESETS := [
	{"msaa": 0, "shadows": false, "shadow_distance": 0.0},
	{"msaa": 1, "shadows": true, "shadow_distance": 45.0},
	{"msaa": 2, "shadows": true, "shadow_distance": 90.0},
]
const RENDER_SCALE_MIN := 0.5
const RENDER_SCALE_MAX := 1.0
const RENDER_SCALE_STEP := 0.1
const RENDER_DISTANCE_MIN := 50.0
const RENDER_DISTANCE_MAX := 600.0
const RENDER_DISTANCE_STEP := 10.0
const FOG_BEGIN_FRACTION := 0.55	# fog starts at this part of the render distance
const FOG_END_FRACTION := 0.98		# fog is full just before the far plane

# First-run defaults: lighter on phones, full quality on PC.
static func defaults() -> Dictionary:
	var mobile := OS.has_feature("mobile")
	if mobile:
		return {"quality": 1, "render_scale": 0.85, "render_distance": 200.0, "distant_tree_lod": true}
	return {"quality": 2, "render_scale": 1.0, "render_distance": 360.0, "distant_tree_lod": true}

# Clamp to the allowed ranges and snap to the slider steps.
static func sanitize(settings: Dictionary) -> Dictionary:
	var d := defaults()
	var out := {}
	var q := int(settings.get("quality", d["quality"]))
	out["quality"] = clampi(q, 0, QUALITY_PRESETS.size() - 1)
	var rs := float(settings.get("render_scale", d["render_scale"]))
	rs = snappedf(rs, RENDER_SCALE_STEP)
	out["render_scale"] = clampf(rs, RENDER_SCALE_MIN, RENDER_SCALE_MAX)
	var rd := float(settings.get("render_distance", d["render_distance"]))
	rd = snappedf(rd, RENDER_DISTANCE_STEP)
	out["render_distance"] = clampf(rd, RENDER_DISTANCE_MIN, RENDER_DISTANCE_MAX)
	out["distant_tree_lod"] = bool(settings.get("distant_tree_lod", d["distant_tree_lod"]))
	return out

# Read the saved settings. A missing or broken file gives the defaults.
static func load_settings(path: String = SAVE_PATH) -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return defaults()
	var raw := {}
	for key in ["quality", "render_scale", "render_distance", "distant_tree_lod"]:
		if cfg.has_section_key(SECTION, key):
			raw[key] = cfg.get_value(SECTION, key)
	return sanitize(raw)

# Write the settings. Returns true when the file was saved.
static func save_settings(settings: Dictionary, path: String = SAVE_PATH) -> bool:
	var s := sanitize(settings)
	var cfg := ConfigFile.new()
	cfg.load(path)	# keep other sections if the file already exists
	cfg.set_value(SECTION, "quality", int(s["quality"]))
	cfg.set_value(SECTION, "render_scale", float(s["render_scale"]))
	cfg.set_value(SECTION, "render_distance", float(s["render_distance"]))
	cfg.set_value(SECTION, "distant_tree_lod", bool(s["distant_tree_lod"]))
	return cfg.save(path) == OK

static func quality_preset(settings: Dictionary) -> Dictionary:
	var qi := clampi(int(settings.get("quality", 2)), 0, QUALITY_PRESETS.size() - 1)
	return QUALITY_PRESETS[qi]

# Apply the settings to the running game.
# `window` is the main viewport (root Window), `dimension` is the loaded dimension
# (World or Dungeon: gives the sun, environment and its own culling), `camera` is the
# active 3D camera. Works for every Dimension, so settings stay valid in a dungeon.
static func apply(settings: Dictionary, window: Window, world: Dimension, camera: Camera3D) -> void:
	var s := sanitize(settings)
	var preset := quality_preset(s)
	var scale := float(s["render_scale"])
	var dist := float(s["render_distance"])
	if window != null:
		window.scaling_3d_scale = scale			# render scale (also on Android)
		window.msaa_3d = int(preset["msaa"])	# anti-aliasing follows the preset
	if camera != null:
		camera.far = dist						# far objects beyond this are not drawn
	if world == null:
		return
	# Distant Tree LOD (trees only): ON = far trees use the far LOD, OFF = full model at any distance.
	world.set_distant_tree_lod(bool(s["distant_tree_lod"]))
	if world.sun != null:
		var shadows := bool(preset["shadows"])
		world.sun.shadow_enabled = shadows
		if shadows:
			world.sun.directional_shadow_max_distance = minf(float(preset["shadow_distance"]), dist)
	if world.world_environment != null and world.world_environment.environment != null:
		var env := world.world_environment.environment
		# Depth fog fades far things into the sky colour, so nothing pops at the far plane.
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_depth_begin = dist * FOG_BEGIN_FRACTION
		env.fog_depth_end = dist * FOG_END_FRACTION
		env.fog_depth_curve = 1.0
		env.fog_density = 0.6
	# Let the dimension sync its own culling (trees, rocks, terrain, grass, cover ...)
	world.apply_graphics_settings(s, camera)
