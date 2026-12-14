shader_type spatial;
render_mode cull_disabled;

// Dawn-brocade atlas bands from the Rosamere atelier (bloom.py ramp order).
// Bands 0 and 1 are skin and blush. Hair, eyes, decal, armor, and suit stay authored.
uniform sampler2D atlas_tex : source_color, filter_linear;
uniform bool has_atlas = false;
uniform float band_count = 16.0;
uniform vec3 skin_color = vec3(0.97, 0.36, 0.62);
uniform float skin_mix = 1.0;
uniform float emission_strength = 0.21;

void fragment() {
	vec3 authored = vec3(0.90, 0.72, 0.78);
	if (has_atlas) {
		authored = texture(atlas_tex, UV).rgb;
	}
	float band = floor(clamp(UV.x, 0.0, 0.999) * band_count);
	bool skin = band < 2.0;
	vec3 out_col = authored;
	if (skin && skin_mix > 0.001) {
		float luma = dot(authored, vec3(0.2126, 0.7152, 0.0722));
		float shade = clamp(0.48 + luma * 0.42, 0.42, 0.88);
		vec3 tinted = skin_color * shade;
		out_col = mix(authored, tinted, skin_mix);
	}
	ALBEDO = out_col;
	EMISSION = out_col * ((skin && skin_mix > 0.001) ? 0.04 : emission_strength);
	ROUGHNESS = 0.68;
}
