shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;

// Single-draw-call GPU exhaust flame flicker shader.
//   INSTANCE_CUSTOM.r = racer index / 32.0 (phase offset per car)
//   Mesh vertex colors supply inner core vs. outer cyan cone tint.

uniform float visual_time = 0.0;

varying vec4 v_color;

void vertex() {
	float car_id = INSTANCE_CUSTOM.r * 32.0;
	float f_len = 0.72 * (0.8 + sin(visual_time * 34.0 + car_id * 1.7) * 0.22);
	VERTEX.z *= f_len;
	v_color = COLOR;
}

void fragment() {
	ALBEDO = v_color.rgb;
	ALPHA = v_color.a * 0.88;
}
