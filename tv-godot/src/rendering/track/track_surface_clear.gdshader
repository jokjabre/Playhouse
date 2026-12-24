shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, fog_disabled;

#include "res://src/rendering/track/track_surface_common.gdshaderinc"

varying highp vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec3 v_color;
varying float v_stress;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR.rgb;
	v_stress = (1.0 - COLOR.a) * use_tex;
}

void fragment() {
	float fresnel = 0.0;
	ALBEDO = shade_track_plastic(v_world_pos, v_world_normal, v_color, UV, CAMERA_POSITION_WORLD, v_stress, fresnel);
	ALPHA = clamp(alpha_val + fresnel * 0.14, 0.0, 0.96);
}
