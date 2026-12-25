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

// Compatibility uniforms shared with TrackMaterials._apply_prop_shader_lighting().
uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 sun_color : source_color = vec3(1.0, 0.969, 0.902);
uniform vec3 sky_color : source_color = vec3(0.62, 0.82, 0.98);
uniform vec3 ground_color : source_color = vec3(0.18, 0.34, 0.48);
uniform vec3 fog_color : source_color = vec3(0.80, 0.91, 0.98);
uniform float sun_energy = 1.0;
uniform float ambient_energy = 0.65;
uniform float fog_begin = 260.0;
uniform float fog_end = 1050.0;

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
