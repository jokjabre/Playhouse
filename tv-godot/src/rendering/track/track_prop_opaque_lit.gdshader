shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// PBR opaque track prop shader for snap-joiners, boosters, gantries, piers, and beacons.

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform float use_albedo_tex = 0.0;
uniform float use_vertex_color = 1.0;
uniform vec3 emission_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_energy = 0.0;
uniform float spec_strength = 0.28;
uniform float clearcoat_strength = 0.22;

void fragment() {
	vec3 sampled_tex = texture(albedo_tex, UV).rgb;
	vec3 base_col = albedo_color.rgb;
	if (use_albedo_tex > 0.5) {
		base_col *= sampled_tex;
	}
	if (use_vertex_color > 0.5) {
		base_col *= COLOR.rgb;
	}
	ALBEDO = base_col;
	ROUGHNESS = clamp(0.50 - spec_strength * 0.52, 0.18, 0.64);
	METALLIC = 0.08;
	SPECULAR = clamp(0.32 + spec_strength * 0.45, 0.24, 0.78);
	CLEARCOAT = clamp(clearcoat_strength, 0.0, 0.75);
	CLEARCOAT_ROUGHNESS = 0.20;
	EMISSION = emission_color * emission_energy;
}
