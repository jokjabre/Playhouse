shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_add;

// Animated glowing chevron strip placed on motorized booster decks.
// UV.x = across deck [0..1], UV.y = along travel direction [0..1].

uniform vec3 arrow_color : source_color = vec3(0.18, 0.90, 1.0);
uniform vec3 accent_color : source_color = vec3(1.0, 0.82, 0.22);
uniform float visual_time = 0.0;
uniform float intensity = 1.15;

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float arrow_phase = fract(UV.y * 4.0 + visual_time * 3.6 - x * 0.85);
	float chevron = smoothstep(0.18, 0.34, arrow_phase) * (1.0 - smoothstep(0.56, 0.76, arrow_phase));
	float side_fade = 1.0 - smoothstep(0.68, 0.98, x);
	float end_fade = smoothstep(0.0, 0.12, UV.y) * (1.0 - smoothstep(0.88, 1.0, UV.y));
	float center_boost = 1.0 - smoothstep(0.0, 0.45, x);

	float mask = chevron * side_fade * end_fade;
	vec3 col = mix(arrow_color, accent_color, center_boost * 0.35) * intensity;
	ALBEDO = col * mask;
	ALPHA = clamp(mask * 0.95, 0.0, 1.0);
}
