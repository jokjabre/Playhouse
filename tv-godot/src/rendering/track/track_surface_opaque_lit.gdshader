shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Shadow-receiving stylized glossy plastic shader activated ONLY on desktop High / Ultra tiers
// when RenderQualityProfile.shadows_enabled is true so cars visibly cast shadows onto the track.
// Low (TV) and Medium stay on the zero-overhead unshaded track_surface_opaque.gdshader path.

#include "res://src/rendering/track/track_surface_common.gdshaderinc"

varying float v_stress;

void vertex() {
	v_stress = (1.0 - COLOR.a) * use_tex;
}

void fragment() {
	vec3 base_col = albedo_color * COLOR.rgb;
	if (use_tex > 0.5) {
		base_col *= texture(albedo_tex, UV).rgb;
		if (v_stress > 0.001) {
			base_col = mix(base_col, vec3(0.93, 0.90, 0.87), v_stress * 0.76);
		}
	}
	ALBEDO = base_col;
	ROUGHNESS = clamp(0.42 - spec_strength * 0.34, 0.16, 0.45);
	METALLIC = 0.06;
	SPECULAR = clamp(0.35 + spec_strength * 0.45, 0.25, 0.80);
	EMISSION = emission_color * (emission_energy * 0.85);
}
