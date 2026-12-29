// Isekai MMO - stylized anime grass and small ground plants (World Visual Overhaul 001).
// Used by the curved grass blade clusters (vertex colours, no texture) and by the
// Quaternius flowers, ferns and bushes (texture with alpha cut-out). Wind sways the
// top of each blade; lighting is soft cel-banded with a little translucency.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform bool use_texture = false;
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
uniform bool alpha_cut = false;
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.35;

// wind
uniform float wind_strength = 0.28;
uniform float wind_speed = 1.6;
uniform float wind_height = 0.55;
uniform vec2 wind_dir = vec2(0.82, 0.57);

// colour and light
uniform vec4 lit_tint : source_color = vec4(1.02, 1.0, 0.88, 1.0);
uniform vec4 shade_tint : source_color = vec4(0.48, 0.64, 0.86, 1.0);
uniform float band_softness : hint_range(0.02, 0.6) = 0.28;
uniform float translucency : hint_range(0.0, 1.0) = 0.30;

varying vec3 plant_color;
varying float tip_factor;

void vertex() {
	// MultiMesh per-instance data: x = colour variation, y = phase, z = tip shift.
	vec4 inst = INSTANCE_CUSTOM;
	float var = inst.x > 0.001 ? inst.x : 1.0;
	float phase = inst.y > 0.001 ? inst.y : 0.0;
	float weight;
	if (use_texture) {
		weight = clamp(VERTEX.y / max(wind_height, 0.05), 0.0, 1.0);
		tip_factor = weight;
		plant_color = tint.rgb * var;
	} else {
		// Curved blades: UV.y runs from root (0) to tip (1).
		weight = pow(clamp(UV.y, 0.0, 1.0), 1.4);
		tip_factor = UV.y;
		plant_color = pow(COLOR.rgb, vec3(2.2)) * var;
	}
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float p = world_origin.x * 0.21 + world_origin.z * 0.17 + phase;
	float gust = sin(TIME * wind_speed * 0.55 + p) * 0.55 + sin(TIME * wind_speed * 1.31 + p * 1.7) * 0.45;
	float flutter = sin(TIME * wind_speed * 2.6 + VERTEX.x * 3.1 + VERTEX.z * 2.7 + p) * 0.25;
	vec2 sway = wind_dir * (0.45 + 0.55 * gust) + vec2(-wind_dir.y, wind_dir.x) * flutter;
	// Bend the blade over (not just slide it): the top moves and dips a little.
	VERTEX.xz += sway * weight * wind_strength;
	VERTEX.y -= length(sway) * weight * wind_strength * 0.35;
}

void fragment() {
	vec3 c = plant_color;
	if (use_texture) {
		vec4 t = texture(albedo_texture, UV);
		if (alpha_cut && t.a < alpha_cutoff) {
			discard;
		}
		c *= t.rgb;
	}
	ALBEDO = c;
	ROUGHNESS = 0.92;
	SPECULAR = 0.05;
	METALLIC = 0.0;
	// Light glowing through thin leaves at the tips.
	BACKLIGHT = c * translucency * tip_factor;
	// Tiny sky rim on leaf edges.
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	EMISSION = vec3(0.75, 0.90, 1.0) * rim * 0.06;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrap = smoothstep(-0.50, 0.55, ndl);
	float band = smoothstep(-band_softness, band_softness, ndl + 0.12);
	vec3 lt = mix(shade_tint.rgb, lit_tint.rgb, band);
	float k = mix(wrap * 0.60, 0.86, band);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION / PI * lt * k;
	SPECULAR_LIGHT += vec3(0.0);
}
