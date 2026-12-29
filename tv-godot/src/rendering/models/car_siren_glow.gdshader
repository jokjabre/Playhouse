shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

// Single-draw-call GPU-strobed emergency ground bounce wash around police/fire/ambulance/hazard cars.
// Exact same per-instance contract as car_lightbar.gdshader:
//   COLOR.rgb           = left lens linear color
//   COLOR.a             = per-car strobe phase offset (0..1)
//   INSTANCE_CUSTOM.rgb = right lens linear color
//   INSTANCE_CUSTOM.a   = strobe mode (0.0 = alternating L/R, 1.0 = double-pulse hazard)

uniform float strobe_time = 0.0;
uniform float lights_enabled = 1.0;
uniform float glow_intensity = 0.0;

varying vec4 v_phase_mode;
varying vec3 v_right_col;

void vertex() {
	v_phase_mode = vec4(COLOR.a * 6.2831853, INSTANCE_CUSTOM.a, 0.0, 0.0);
	v_right_col = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	float phase = v_phase_mode.x;
	float double_pulse = v_phase_mode.y;

	vec2 uv_l = (UV - vec2(0.35, 0.50)) * vec2(2.4, 2.1);
	vec2 uv_r = (UV - vec2(0.65, 0.50)) * vec2(2.4, 2.1);
	float fall_l = exp(-dot(uv_l, uv_l) * 2.8);
	float fall_r = exp(-dot(uv_r, uv_r) * 2.8);

	float p_l = 0.0;
	float p_r = 0.0;
	if (lights_enabled > 0.5) {
		if (double_pulse > 0.5) {
			float p = smoothstep(0.02, 0.34, sin(strobe_time * 16.0 + phase));
			p_l = p;
			p_r = p;
		} else {
			float s = sin(strobe_time * 18.0 + phase);
			p_l = smoothstep(-0.08, 0.24, s);
			p_r = smoothstep(-0.08, 0.24, -s);
		}
	}

	vec3 wash = (COLOR.rgb * (fall_l * p_l) + v_right_col * (fall_r * p_r)) * glow_intensity;
	ALBEDO = wash;
	ALPHA = clamp(max(fall_l * p_l, fall_r * p_r) * glow_intensity, 0.0, 1.0);
}
