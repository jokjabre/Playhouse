shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;

// Compact twin 3D volumetric headlight beam cones for Sunset & Night modes.
// Fresnel edge softening gives silky glow from core to silhouette with zero straight-line road cuts.

uniform float pool_intensity = 0.0;

void fragment() {
	float fwd = clamp(UV.y, 0.0, 1.0);
	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float edge_soft = pow(ndotv, 1.65);
	float len_fade = smoothstep(0.0, 0.04, fwd) * pow(1.0 - fwd, 1.85);
	float alpha = edge_soft * len_fade * pool_intensity;
	vec3 beam_col = mix(vec3(1.0, 0.96, 0.84), vec3(0.88, 0.94, 1.0), fwd * 0.45);
	ALBEDO = beam_col * COLOR.rgb * (alpha * 1.15);
	ALPHA = clamp(alpha, 0.0, 1.0);
}
