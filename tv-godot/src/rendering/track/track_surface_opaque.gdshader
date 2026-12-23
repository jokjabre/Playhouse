shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, fog_disabled;

#include "res://src/rendering/track/track_surface_common.gdshaderinc"
#include "res://src/rendering/shaders/sightline_cutout.gdshaderinc"

varying highp vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec3 v_color;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR.rgb;
}

void fragment() {
	float cutout_edge = apply_track_sightline_cutout(v_world_pos, FRAGCOORD.xy);
	float fresnel = 0.0;
	vec3 col = shade_track_plastic(v_world_pos, v_world_normal, v_color, UV, CAMERA_POSITION_WORLD, fresnel);
	ALBEDO = col + vec3(0.10, 0.14, 0.18) * cutout_edge;
}
