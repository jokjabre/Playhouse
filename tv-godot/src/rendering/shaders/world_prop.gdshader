shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform float use_albedo_tex : hint_range(0.0, 1.0) = 0.0;
uniform float use_vertex_color : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.65;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.05;
uniform float u_prop_fade : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec3 base_col = albedo_color.rgb;
	if (use_albedo_tex > 0.5) {
		base_col *= texture(albedo_tex, UV).rgb;
	}
	if (use_vertex_color > 0.5) {
		base_col *= COLOR.rgb;
	}

	if (u_prop_fade < 0.995) {
		int bx = int(floor(FRAGCOORD.x)) & 3;
		int by = int(floor(FRAGCOORD.y)) & 3;
		int b_idx = (((bx ^ by) & 1) << 3)
			| ((by & 1) << 2)
			| ((((bx >> 1) ^ (by >> 1)) & 1) << 1)
			| ((by >> 1) & 1);
		float threshold = (float(b_idx) + 0.5) / 16.0;
		if (u_prop_fade < threshold) {
			discard;
		}
	}

	ALBEDO = base_col;
	ROUGHNESS = roughness_val;
	METALLIC = metallic_val;
}
