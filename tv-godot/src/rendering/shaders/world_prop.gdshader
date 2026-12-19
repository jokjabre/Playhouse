shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

#include "res://src/rendering/shaders/sightline_cutout.gdshaderinc"

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform float use_albedo_tex : hint_range(0.0, 1.0) = 0.0;
uniform float use_vertex_color : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.65;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.05;
uniform float u_prop_fade : hint_range(0.0, 1.0) = 1.0;
uniform vec3 cutout_rim_color : source_color = vec3(0.45, 0.78, 1.0);
uniform float cutout_rim_strength : hint_range(0.0, 1.0) = 0.22;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float edge = apply_sightline_cutout(v_world_pos, FRAGCOORD.xy, u_prop_fade);

	vec3 base_col = albedo_color.rgb;
	if (use_albedo_tex > 0.5) {
		base_col *= texture(albedo_tex, UV).rgb;
	}
	if (use_vertex_color > 0.5) {
		base_col *= COLOR.rgb;
	}

	ALBEDO = base_col;
	ROUGHNESS = roughness_val;
	METALLIC = metallic_val;
	EMISSION = cutout_rim_color * (edge * cutout_rim_strength);
}
