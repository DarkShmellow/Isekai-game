// Isekai MMO - stylized anime water (World Visual Overhaul 001).
// Used by the sea plane (depth based colour: turquoise shallows, azure middle, deep blue,
// animated shore foam and sun sparkles) and by the stream ribbons (flowing streaks and
// white foam from the mesh vertex colours). No textures needed.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, diffuse_burley, specular_schlick_ggx;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;

uniform vec3 deep_color : source_color = vec3(0.008, 0.12, 0.38);
uniform vec3 mid_color : source_color = vec3(0.02, 0.34, 0.62);
uniform vec3 shallow_color : source_color = vec3(0.03, 0.42, 0.52);
uniform vec3 foam_color : source_color = vec3(0.95, 0.99, 1.0);
uniform vec3 sparkle_color : source_color = vec3(1.0, 0.97, 0.86);

uniform bool use_depth = true;          // sea: false for stream ribbons
uniform bool vertex_color_foam = false; // streams: COLOR = water/foam colour
uniform float depth_range = 10.0;       // metres of water until the deepest colour
uniform float foam_width = 0.65;        // metres from the shore where foam starts
uniform float alpha_min : hint_range(0.0, 1.0) = 0.88;
uniform float alpha_max : hint_range(0.0, 1.0) = 0.98;
uniform float wave_scale = 0.055;
uniform float wave_speed = 0.7;
uniform float wave_strength : hint_range(0.0, 1.0) = 0.42;
uniform float foam_amount : hint_range(0.0, 1.0) = 0.85;
uniform float sparkle_strength : hint_range(0.0, 1.0) = 0.30;
uniform float flow_scale = 0.35;

varying vec3 world_pos;
varying vec4 mesh_color;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Small stylized wave height (used for the surface normal).
float wave_h(vec2 p, float t) {
	float h = sin(p.x * wave_scale + t * wave_speed) * 0.5;
	h += sin(p.y * wave_scale * 1.31 - t * wave_speed * 0.83 + p.x * wave_scale * 0.4) * 0.35;
	h += sin((p.x + p.y) * wave_scale * 2.15 + t * wave_speed * 1.4) * 0.18;
	return h;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mesh_color = COLOR;
}

float foam_k_like(vec3 f) {
	return clamp(max(f.r, max(f.g, f.b)), 0.0, 1.0);
}

void fragment() {
	vec2 p = world_pos.xz;
	float t = TIME;
	// Surface normal from the wave field (world space -> view space).
	float e = 0.35;
	float h0 = wave_h(p, t);
	float hx = wave_h(p + vec2(e, 0.0), t);
	float hz = wave_h(p + vec2(0.0, e), t);
	vec3 wn = normalize(vec3((h0 - hx) * wave_strength, 1.0, (h0 - hz) * wave_strength));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	vec3 col = mid_color;
	vec3 foam = vec3(0.0);
	float alpha = 1.0;
	float sparkle = 0.0;

	if (vertex_color_foam) {
		// Streams: vertex colour carries the water/foam blend from the ribbon builder
		// (authored as sRGB, so convert to linear like an albedo colour).
		vec3 vc = pow(max(mesh_color.rgb, vec3(0.0)), vec3(2.2));
		col = mix(vc, mid_color, 0.10);
		float streak = smoothstep(0.66, 0.92, vnoise(vec2(p.x * 0.45, p.y * 0.45 - t * 0.9)));
		foam = foam_color * clamp((mesh_color.r - 0.60) * 2.5 + streak * 0.14, 0.0, 1.0) * foam_amount;
		alpha = mix(0.88, 0.97, clamp((mesh_color.r - 0.25) * 1.6, 0.0, 1.0));
		sparkle = pow(vnoise(p * 1.7 + vec2(t * 0.6, -t * 0.8)), 10.0) * 1.6 * sparkle_strength;
	} else {
		// Sea: colour and foam from the real water depth behind the surface.
		float raw = texture(depth_texture, SCREEN_UV).x;
		vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
		view.xyz /= view.w;
		// Real vertical water depth: water surface height minus the scene height behind it.
		vec3 scene_world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
		float water_depth = max(world_pos.y - scene_world.y, 0.0);
		float d = clamp(water_depth / depth_range, 0.0, 1.0);
		col = mix(shallow_color, mid_color, smoothstep(0.0, 0.42, d));
		col = mix(col, deep_color, smoothstep(0.40, 1.0, d));
		// Animated shore foam: a white rim at the coast plus broken foam lines just off it.
		float shore = 1.0 - smoothstep(0.0, foam_width, water_depth);
		float rim = 1.0 - smoothstep(0.0, foam_width * 0.35, water_depth);
		float bands = smoothstep(0.45, 0.70, vnoise(p * 1.05 + vec2(t * 0.35, -t * 0.22)))
				* smoothstep(0.0, 0.55, water_depth) * (1.0 - smoothstep(0.55, foam_width * 1.6, water_depth));
		float lines = smoothstep(0.55, 0.66, sin(water_depth * 6.5 - t * 1.6) * 0.5 + 0.5) * (1.0 - smoothstep(0.2, foam_width * 1.2, water_depth));
		float foam_k = clamp(shore * (0.55 + 0.45 * bands) + rim * 0.85 + lines * 0.35 * bands, 0.0, 1.0) * foam_amount;
		foam = foam_color * foam_k;
		alpha = mix(0.40, alpha_max, smoothstep(0.0, 0.7, d));
		alpha = max(alpha, foam_k);
		// Stylized sun glints: scattered bright dashes that drift slowly.
		float sp = vnoise(p * 2.6 + vec2(t * 0.9, t * 0.35));
		sparkle = pow(sp, 11.0) * 3.0 * sparkle_strength * smoothstep(0.08, 0.3, d);
	}

	// A gentle bright band across the wave crests so the water reads as painted, not flat.
	float crest = smoothstep(0.35, 0.75, h0 * 0.5 + 0.5);
	ALBEDO = mix(col, col * 1.18 + vec3(0.0, 0.05, 0.04), crest * 0.35);
	ALBEDO = mix(ALBEDO, foam, clamp(foam.r, 0.0, 1.0) * 0.9);
	EMISSION = ALBEDO * 0.34 + sparkle_color * sparkle + foam_color * foam_k_like(foam) * 0.10;
	// Painted anime water: flat bright colour with little mirror reflection, sparkles and foam on top.
	ROUGHNESS = 0.30;
	METALLIC = 0.0;
	SPECULAR = 0.18;
	ALPHA = clamp(alpha, 0.0, 1.0);
}

