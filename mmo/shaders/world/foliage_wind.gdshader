// Isekai MMO - anime foliage with wind (World Visual Overhaul 001).
// Based on anime.gdshader by Francisco Cidade (CC0, Anime Toon Shader for Godot Free).
// Same hard cel tones, deep shade and rim, plus: leaf wind sway in the vertex stage,
// alpha cut-out so leaf cards keep their shape, and optional back-face drawing.
shader_type spatial;
render_mode ambient_light_disabled, cull_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform bool use_vertex_color = false;
uniform bool alpha_cut = true;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.35;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);

// wind
uniform float wind_strength = 0.32;
uniform float wind_speed = 1.25;
uniform float wind_height = 8.0;
uniform vec2 wind_dir = vec2(0.82, 0.57);

// shading
uniform vec4 shadow_color : source_color = vec4(0.58, 0.60, 0.86, 1.0);
uniform vec4 deep_shadow_color : source_color = vec4(0.36, 0.38, 0.66, 1.0);
uniform float light_threshold : hint_range(-0.5, 0.9) = 0.05;
uniform float deep_threshold : hint_range(-1.0, 0.5) = -0.42;
uniform float edge_softness : hint_range(0.0, 0.5) = 0.06;
uniform bool crisp_shadows = true;

uniform float spec_amount : hint_range(0.0, 1.0) = 0.0;
uniform float spec_size : hint_range(0.0, 1.0) = 0.15;
uniform float spec_softness : hint_range(0.0, 0.5) = 0.02;
uniform vec4 spec_color : source_color = vec4(1.0);

uniform float rim : hint_range(0.0, 1.0) = 0.22;
uniform vec4 rim_color : source_color = vec4(0.86, 0.97, 1.0, 1.0);
uniform float rim_width : hint_range(0.0, 1.0) = 0.28;
uniform float rim_follows_light : hint_range(0.0, 1.0) = 0.45;

varying float wind_phase;

void vertex() {
	UV = UV * uv_scale + uv_offset;
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	// Weight grows with height inside the plant/tree so trunks and branch bases stay put.
	float h = clamp(VERTEX.y / max(wind_height, 0.1), 0.0, 1.0);
	float w = h * h;
	float phase = world_origin.x * 0.17 + world_origin.z * 0.13;
	wind_phase = phase;
	float gust = sin(TIME * wind_speed + phase) * 0.62 + sin(TIME * wind_speed * 2.17 + phase * 1.9) * 0.38;
	float flutter = sin(TIME * wind_speed * 3.4 + VERTEX.x * 1.7 + VERTEX.z * 1.3 + phase) * 0.18;
	vec2 sway = wind_dir * (0.55 + 0.55 * gust) + vec2(-wind_dir.y, wind_dir.x) * flutter;
	VERTEX.xz += sway * w * wind_strength;
	VERTEX.y -= length(sway) * w * wind_strength * 0.18;
}

float tone(float x, float at) {
	float w = max(edge_softness, fwidth(x) * 0.5 + 0.0005);
	return smoothstep(at - w, at + w, x);
}

float rim_amount(vec3 normal, vec3 view) {
	float facing = 1.0 - clamp(dot(normal, view), 0.0, 1.0);
	return smoothstep(1.0 - rim_width, 1.0 - rim_width + 0.05, facing) * rim;
}

void fragment() {
	vec4 c = albedo * texture(albedo_texture, UV);
	if (use_vertex_color) {
		c *= COLOR;
	}
	if (alpha_cut && c.a < alpha_cutoff) {
		discard;
	}
	ALBEDO = c.rgb;
	EMISSION = c.rgb * deep_shadow_color.rgb + emission.rgb
			+ rim_color.rgb * rim_amount(NORMAL, VIEW) * (1.0 - rim_follows_light);
	METALLIC = 0.0;
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
}

float crisp(float a, bool directional) {
	float at = directional ? 0.5 : 0.04;
	float w = max(fwidth(a), 0.0005);
	return smoothstep(at - w, at + w, a);
}

void light() {
	float reach = crisp_shadows ? crisp(ATTENUATION, LIGHT_IS_DIRECTIONAL) : ATTENUATION;
	float facing = dot(NORMAL, LIGHT);
	float shade1 = tone(facing, deep_threshold);
	float lit = tone(facing, light_threshold) * reach;
	vec3 energy = LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += energy * (shade1 * (shadow_color.rgb - deep_shadow_color.rgb) + lit * (vec3(1.0) - shadow_color.rgb));
	if (spec_amount > 0.0) {
		float ndh = dot(NORMAL, normalize(LIGHT + VIEW));
		float hl = smoothstep(1.0 - spec_size - spec_softness, 1.0 - spec_size + spec_softness, ndh);
		SPECULAR_LIGHT += energy * spec_color.rgb * hl * spec_amount * lit;
	}
	if (rim_follows_light > 0.0) {
		SPECULAR_LIGHT += energy * rim_color.rgb * rim_amount(NORMAL, VIEW) * rim_follows_light * lit;
	}
}
