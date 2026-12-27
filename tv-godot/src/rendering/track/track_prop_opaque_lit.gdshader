shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Shadow-receiving opaque track prop shader activated ONLY on desktop High / Ultra tiers
// when RenderQualityProfile.shadows_enabled is true.

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform float use_albedo_tex : hint_range(0.0, 1.0) = 0.0;
uniform float use_vertex_color : hint_range(0.0, 1.0) = 1.0;
uniform vec3 emission_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_energy = 0.0;
uniform float spec_strength = 0.22;

void fragment() {
	vec3 base_col = albedo_color.rgb;
	if (use_albedo_tex > 0.5) {
		base_col *= texture(albedo_tex, UV).rgb;
	}
	if (use_vertex_color > 0.5) {
		base_col *= COLOR.rgb;
	}
	ALBEDO = base_col;
	ROUGHNESS = clamp(0.55 - spec_strength * 0.60, 0.22, 0.65);
	METALLIC = 0.08;
	SPECULAR = clamp(0.25 + spec_strength * 0.50, 0.20, 0.70);
	EMISSION = emission_color * emission_energy;
}
