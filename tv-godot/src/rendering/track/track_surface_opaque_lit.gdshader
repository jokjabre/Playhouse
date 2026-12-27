shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Shadow-receiving stylized glossy plastic shader activated ONLY on desktop High / Ultra tiers
// when RenderQualityProfile.shadows_enabled is true so cars visibly cast shadows onto the track.
// Low (TV) and Medium stay on the zero-overhead unshaded track_surface_opaque.gdshader path.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float use_tex = 0.0;
uniform vec3 albedo_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 emission_color : source_color = vec3(0.91, 0.478, 0.243);
uniform float emission_energy = 0.12;
uniform float spec_strength = 0.55;

void fragment() {
	vec3 base_col = albedo_color * COLOR.rgb;
	if (use_tex > 0.5) {
		base_col *= texture(albedo_tex, UV).rgb;
		float stress = (1.0 - COLOR.a) * use_tex;
		if (stress > 0.001) {
			base_col = mix(base_col, vec3(0.93, 0.90, 0.87), stress * 0.76);
		}
	}
	ALBEDO = base_col;
	ROUGHNESS = clamp(0.42 - spec_strength * 0.34, 0.16, 0.45);
	METALLIC = 0.06;
	SPECULAR = clamp(0.35 + spec_strength * 0.45, 0.25, 0.80);
	EMISSION = emission_color * (emission_energy * 0.85);
}
