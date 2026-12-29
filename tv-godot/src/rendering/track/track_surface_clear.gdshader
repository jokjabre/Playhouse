shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, fog_disabled;

#include "res://src/rendering/track/track_surface_common.gdshaderinc"

varying highp vec4 v_world_pos_stress;
varying vec3 v_world_normal;

void vertex() {
	highp vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_pos_stress = vec4(world_pos, (1.0 - COLOR.a) * use_tex);
	v_world_normal = track_safe_norm((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
}

void fragment() {
	vec3 tex_col = vec3(1.0);
	if (use_tex > 0.5) {
		tex_col = texture(albedo_tex, UV).rgb;
	}
	vec4 shaded = shade_track_plastic(
		v_world_pos_stress.xyz,
		v_world_normal,
		COLOR.rgb,
		tex_col,
		CAMERA_POSITION_WORLD,
		v_world_pos_stress.w
	);
	ALBEDO = shaded.rgb;
	ALPHA = clamp(alpha_val + shaded.a * 0.10, 0.0, 0.94);
}
