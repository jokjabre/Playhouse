shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, fog_disabled;

// Shared hex-tech shader for Respawn Hex Beam shells, energy carry ribbons, and scan cylinders.
// Reuses the exact hex_grid_edge lattice math from safety_barrier.gdshader.
// WebGL2/ANGLE safe: float/vec3 uniforms only, zero int uniforms.

uniform vec3 primary_color : source_color = vec3(0.24, 0.90, 1.0);
uniform vec3 edge_color : source_color = vec3(0.84, 0.98, 1.0);
uniform float visual_time = 0.0;
uniform float intensity = 1.0;

varying vec2 v_uv;

float hex_grid_edge(vec2 p) {
	p *= 4.2;
	vec2 q = vec2(p.x * 1.1547005, p.y + p.x * 0.5773503);
	vec2 pi = floor(q);
	vec2 pf = fract(q);
	float v = mod(pi.x + pi.y, 3.0);
	float ca = step(1.0, v);
	float cb = step(2.0, v);
	vec2 ma = step(pf.xy, pf.yx);
	float e = dot(ma, 1.0 - pf.yx + ca * (pf.x + pf.y - 1.0) + cb * (pf.yx - 2.0 * pf.xy));
	return 1.0 - smoothstep(0.0, 0.14, e);
}

void vertex() {
	v_uv = UV;
}

void fragment() {
	float hex_e = hex_grid_edge(vec2(v_uv.x * 2.5, v_uv.y * 2.0 - visual_time * 0.65));
	float scan = smoothstep(0.75, 1.0, sin((v_uv.y * 10.0) - visual_time * 9.0) * 0.5 + 0.5);
	float edge_fade = sin(clamp(v_uv.y, 0.0, 1.0) * 3.14159);
	float alpha = clamp((0.18 + hex_e * 0.62 + scan * 0.25) * edge_fade * intensity, 0.0, 0.92);
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = mix(primary_color, edge_color, clamp(hex_e * 0.78 + scan * 0.35, 0.0, 1.0));
	ALPHA = alpha;
}
