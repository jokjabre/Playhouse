shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;

// Sweeping volumetric lighthouse beacon cones with smooth Fresnel edge softening.

uniform vec3 beam_color : source_color = vec3(1.0, 0.90, 0.62);
uniform float beam_intensity = 0.65;

void fragment() {
	float fwd = clamp(UV.y, 0.0, 1.0);
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float edge_soft = pow(ndotv, 1.55);
	float len_fade = smoothstep(0.0, 0.05, fwd) * pow(1.0 - fwd, 1.70);
	float alpha = edge_soft * len_fade * beam_intensity;
	ALBEDO = beam_color * (alpha * 1.45);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
