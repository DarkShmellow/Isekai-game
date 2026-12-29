// Isekai MMO - ink outline for alpha cut-out foliage (World Visual Overhaul 001).
// Derived from anime_outline.gdshader by Francisco Cidade (CC0, Anime Toon Shader Free):
// the same inverted-hull line pushed out in screen pixels with a brush-like width change,
// plus a texture alpha cut so leaf cards are outlined by their shape, not by their quad.
shader_type spatial;
render_mode unshaded, cull_front;

uniform sampler2D alpha_texture : filter_linear_mipmap, repeat_enable;
uniform bool use_alpha = true;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.25;
uniform vec4 outline_color : source_color = vec4(0.10, 0.08, 0.17, 1.0);
uniform float outline_width : hint_range(0.0, 16.0) = 1.4;
uniform float outline_variation : hint_range(0.0, 1.0) = 0.35;
uniform float variation_scale : hint_range(0.2, 12.0) = 2.2;
uniform float outline_smooth : hint_range(0.0, 1.0) = 0.0;
uniform float outline_fade_start = 24.0;
uniform float outline_fade_end = 80.0;

varying float fade;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float swing(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void vertex() {
	vec3 away = normalize(mix(NORMAL, VERTEX / max(length(VERTEX), 1e-5), outline_smooth) + vec3(1e-6));
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec2 dir = (PROJECTION_MATRIX * vec4(mat3(MODELVIEW_MATRIX) * away, 0.0)).xy;
	float aspect = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	dir.x *= aspect;
	float pressure = 1.0 + (swing((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * variation_scale) * 2.0 - 1.0) * outline_variation;
	if (length(dir) > 1e-6) {
		dir = normalize(dir);
		dir.x /= aspect;
		clip.xy += dir * outline_width * pressure * (2.0 / 1080.0) * clip.w;
	}
	fade = outline_fade_end > outline_fade_start ? 1.0 - smoothstep(outline_fade_start, outline_fade_end, clip.w) : 1.0;
	POSITION = clip;
}

void fragment() {
	if (use_alpha && texture(alpha_texture, UV).a < alpha_cutoff) {
		discard;
	}
	ALBEDO = outline_color.rgb;
	ALPHA = fade;
}
