// Francisco Cidade | fcidade.com | fcidade.itch.io
// Anime: hard two-tone cel shading with a second, deeper shade, a cut-out specular highlight, a hair
// "angel ring", a rim of light and flat emission. Light is read from the lights of the scene; nothing is baked.
// Pair it with anime_outline.gdshader as `next_pass`.
shader_type spatial;
render_mode ambient_light_disabled;

group_uniforms surface;
// Base colour. Multiplies the texture.
uniform vec4 albedo : source_color = vec4(1.0);
// The picture of the surface, multiplied by the colour. Without one the surface is plain white.
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
// How many times the picture repeats over the surface, across and down.
uniform vec2 uv_scale = vec2(1.0);
// Slides the picture over the surface, as a share of its size.
uniform vec2 uv_offset = vec2(0.0);
// Multiply the colour by the mesh's vertex colours.
uniform bool use_vertex_color = false;
// Light added to the surface whether or not any reaches it.
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);

group_uniforms shading;
// What the surface colour is multiplied by in the first shade. A saturated cool tint (violet, blue) reads as anime shade.
uniform vec4 shadow_color : source_color = vec4(0.62, 0.58, 0.85, 1.0);
// What the surface colour is multiplied by in the deep shade, where the surface turns well away from the light.
uniform vec4 deep_shadow_color : source_color = vec4(0.4, 0.34, 0.66, 1.0);
// Where the light gives way to the first shade, as the cosine of the angle to the light. Raise it to shrink the lit side.
uniform float light_threshold : hint_range(-0.5, 0.9) = 0.1;
// Where the first shade gives way to the deep one, as the cosine of the angle to the light. Set it at or below -1 to have no deep shade.
uniform float deep_threshold : hint_range(-1.0, 0.5) = -0.35;
// How soft the edge between two tones is. Anime is crisp: 0 is a hard cut, 0.2 an airbrushed edge.
uniform float edge_softness : hint_range(0.0, 0.5) = 0.03;
// Cut the sun's shadows and the lamps' pools to a crisp edge, one pixel wide. Off keeps them soft.
uniform bool crisp_shadows = true;

group_uniforms highlight;
// Strength of the cut-out specular highlight. 0 turns it off.
uniform float spec_amount : hint_range(0.0, 1.0) = 0.0;
// Size of the highlight: 0 a tiny spot, 1 most of the lit side.
uniform float spec_size : hint_range(0.0, 1.0) = 0.15;
// How soft the edge of the highlight is.
uniform float spec_softness : hint_range(0.0, 0.5) = 0.02;
// Colour of the highlight.
uniform vec4 spec_color : source_color = vec4(1.0);

group_uniforms hair_ring;
// Strength of the band of light that crosses round surfaces at one height, as on glossy hair. 0 turns it off.
uniform float ring : hint_range(0.0, 1.0) = 0.0;
// Height of the band on the surface as seen from the camera: -1 the bottom, 0 the middle, 1 the top.
uniform float ring_height : hint_range(-1.0, 1.0) = 0.35;
// Thickness of the band.
uniform float ring_width : hint_range(0.02, 0.6) = 0.14;
// Colour of the band.
uniform vec4 ring_color : source_color = vec4(1.0, 0.97, 0.9, 1.0);

group_uniforms rim;
// Strength of the rim of light round the silhouette. 0 turns it off.
uniform float rim : hint_range(0.0, 1.0) = 0.0;
// Colour of the rim of light.
uniform vec4 rim_color : source_color = vec4(0.7, 0.95, 1.0, 1.0);
// How far in from the silhouette the rim reaches.
uniform float rim_width : hint_range(0.0, 1.0) = 0.3;
// 0 lights the rim all round, 1 only where a light falls (a backlight).
uniform float rim_follows_light : hint_range(0.0, 1.0) = 0.6;

void vertex() {
	UV = UV * uv_scale + uv_offset;
}

// A tone edge: 0 before `at`, 1 after, over `edge_softness` (or a one-pixel edge when it is 0).
float tone(float x, float at) {
	float w = max(edge_softness, fwidth(x) * 0.5 + 0.0005);
	return smoothstep(at - w, at + w, x);
}

float rim_amount(vec3 normal, vec3 view) {
	float facing = 1.0 - clamp(dot(normal, view), 0.0, 1.0);
	return smoothstep(1.0 - rim_width, 1.0 - rim_width + 0.04, facing) * rim;
}

// 1 on the band of the hair ring, 0 elsewhere. The normal is in view space, so the band follows the camera.
float ring_amount(vec3 normal) {
	float w = ring_width;
	return (1.0 - smoothstep(w * 0.85, w, abs(normal.y - ring_height))) * ring;
}

void fragment() {
	vec4 c = albedo * texture(albedo_texture, UV);
	if (use_vertex_color) {
		c *= COLOR;
	}
	ALBEDO = c.rgb;
	// The deepest shade is a flat tint of the colour; each light adds the lighter tones on top.
	EMISSION = c.rgb * deep_shadow_color.rgb + emission.rgb
			+ rim_color.rgb * rim_amount(NORMAL, VIEW) * (1.0 - rim_follows_light)
			+ ring_color.rgb * ring_amount(NORMAL);
	METALLIC = 0.0;
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
}

// Light's reach, cut to on or off at a one-pixel edge.
float crisp(float a, bool directional) {
	float at = directional ? 0.5 : 0.04;
	float w = max(fwidth(a), 0.0005);
	return smoothstep(at - w, at + w, a);
}

void light() {
	float reach = crisp_shadows ? crisp(ATTENUATION, LIGHT_IS_DIRECTIONAL) : ATTENUATION;
	float facing = dot(NORMAL, LIGHT);
	// each tone adds the difference to the one above, so the tones stack: deep, first shade, lit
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
