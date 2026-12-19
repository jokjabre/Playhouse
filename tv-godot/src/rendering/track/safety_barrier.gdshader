shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// Translucent toy catch-fence & horizontal tension cables along non-gap track edges.
// UV.x = longitudinal track coordinate (s * 0.35), UV.y = vertical height [0..1] above rail rim.

uniform vec3 rail_color : source_color = vec3(0.49, 0.85, 1.0);
uniform vec3 field_color : source_color = vec3(0.22, 0.76, 0.98);
uniform float field_alpha = 0.16;
uniform float rail_alpha = 0.86;
uniform float glow_boost = 1.0;

void fragment() {
	float y = clamp(UV.y, 0.0, 1.0);
	float fw = max(fwidth(y), 0.008);

	// Top rail + two horizontal tension wires + subtle bottom collar.
	float top_rail = smoothstep(0.92 - fw, 0.92 + fw, y);
	float mid_hi = 1.0 - smoothstep(0.018, 0.018 + fw * 1.4, abs(y - 0.66));
	float mid_lo = 1.0 - smoothstep(0.018, 0.018 + fw * 1.4, abs(y - 0.33));
	float bot_collar = 1.0 - smoothstep(0.04, 0.04 + fw * 1.5, y);

	float wire_mask = clamp(top_rail + max(mid_hi, mid_lo) * 0.78 + bot_collar * 0.55, 0.0, 1.0);

	// Subtle diagonal catch-fence diamond/weave modulation that stays clean without moire.
	float diag_a = abs(fract(UV.x * 1.5 + y * 1.2) - 0.5);
	float diag_b = abs(fract(UV.x * 1.5 - y * 1.2) - 0.5);
	float mesh_hint = (1.0 - smoothstep(0.03, 0.09, min(diag_a, diag_b))) * 0.08 * (1.0 - y * 0.25);

	float glass_band = field_alpha * (0.75 + 0.25 * (1.0 - abs(y - 0.5) * 1.6));
	float alpha = clamp(max(glass_band + mesh_hint, wire_mask * rail_alpha), 0.0, 0.95);
	vec3 col = mix(field_color, rail_color, wire_mask) * glow_boost;

	ALBEDO = col;
	ALPHA = alpha;
}
