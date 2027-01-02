shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix, fog_disabled;

// Impact-reactive force-field containment shield above low Hot Wheels rails.
// Virtually invisible at rest (whisper-faint grazing lip strictly along the bottom 12%);
// blooms vivid expanding energy ripples + crisp micro-hex shimmer on left/right/airborne hits.
// Strictly WebGL2/ANGLE safe: float/vec3/vec4 uniforms only, zero int uniforms, 2 vec4 varyings.

uniform vec3 rail_color : source_color = vec3(0.72, 0.96, 1.0);
uniform vec3 field_color : source_color = vec3(0.18, 0.78, 1.0);
uniform float rest_alpha = 0.024;
uniform float glow_boost = 1.0;
uniform float visual_time = 0.0;

// Up to 6 simultaneous decaying barrier impacts: xyz = world_pos, w = intensity [0..1].
uniform vec4 impact_0 = vec4(0.0, -9999.0, 0.0, 0.0);
uniform vec4 impact_1 = vec4(0.0, -9999.0, 0.0, 0.0);
uniform vec4 impact_2 = vec4(0.0, -9999.0, 0.0, 0.0);
uniform vec4 impact_3 = vec4(0.0, -9999.0, 0.0, 0.0);
uniform vec4 impact_4 = vec4(0.0, -9999.0, 0.0, 0.0);
uniform vec4 impact_5 = vec4(0.0, -9999.0, 0.0, 0.0);
uniform vec3 impact_ages_0 = vec3(0.0, 0.0, 0.0);
uniform vec3 impact_ages_1 = vec3(0.0, 0.0, 0.0);

varying vec4 v_world_pos_u;
varying vec4 v_world_nrm_v;
varying float v_guard;

float hex_grid_edge(vec2 p) {
	p *= 3.8;
	vec2 q = vec2(p.x * 1.1547005, p.y + p.x * 0.5773503);
	vec2 pi = floor(q);
	vec2 pf = fract(q);
	float v = mod(pi.x + pi.y, 3.0);
	float ca = step(1.0, v);
	float cb = step(2.0, v);
	vec2 ma = step(pf.xy, pf.yx);
	float e = dot(ma, 1.0 - pf.yx + ca * (pf.x + pf.y - 1.0) + cb * (pf.yx - 2.0 * pf.xy));
	return 1.0 - smoothstep(0.0, 0.12, e);
}

float eval_impact_pulse(vec3 wpos, vec4 imp, float age) {
	if (imp.w <= 0.002) {
		return 0.0;
	}
	float dist = length(wpos - imp.xyz);
	float max_r = 1.35 + age * 2.8;
	float falloff = 1.0 - smoothstep(0.0, max_r, dist);
	float ring_r = 0.18 + age * 2.2;
	float ring = exp(-pow((dist - ring_r) * 2.2, 2.0));
	return (falloff * 0.72 + ring * 1.05) * imp.w;
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_nrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float n_len = length(world_nrm);
	world_nrm = n_len > 0.0001 ? world_nrm / n_len : vec3(0.0, 1.0, 0.0);
	v_world_pos_u = vec4(world_pos, UV.x);
	v_world_nrm_v = vec4(world_nrm, UV.y);
	v_guard = clamp(COLOR.r, 0.0, 1.0);
}

void fragment() {
	vec3 wpos = v_world_pos_u.xyz;
	float u_long = v_world_pos_u.w;
	float y = clamp(v_world_nrm_v.w, 0.0, 1.0);
	vec3 n = v_world_nrm_v.xyz;
	vec3 v_dir = normalize(CAMERA_POSITION_WORLD - wpos);
	float fresnel = pow(1.0 - clamp(abs(dot(n, v_dir)), 0.0, 1.0), 2.2);

	// Whisper-faint energy lip strictly near the bottom rail collar at rest; upper 88% is invisible
	// on calm straights. On danger zones (v_guard > 0: downhill turns, post-jump turns, hairpins),
	// show a translucent full-height hex catch-fence with directional flow and a crisp top rim.
	float lip_mask = 1.0 - smoothstep(0.0, 0.12, y);
	float lip_shimmer = 0.78 + 0.22 * sin(u_long * 6.0 - visual_time * 2.8);
	float rest_energy = lip_mask * rest_alpha * (0.65 + fresnel * 1.45) * lip_shimmer;

	// Accumulate localized impact ripples across the 6-slot ring buffer.
	float pulse = 0.0;
	pulse += eval_impact_pulse(wpos, impact_0, impact_ages_0.x);
	pulse += eval_impact_pulse(wpos, impact_1, impact_ages_0.y);
	pulse += eval_impact_pulse(wpos, impact_2, impact_ages_0.z);
	pulse += eval_impact_pulse(wpos, impact_3, impact_ages_1.x);
	pulse += eval_impact_pulse(wpos, impact_4, impact_ages_1.y);
	pulse += eval_impact_pulse(wpos, impact_5, impact_ages_1.z);
	pulse = clamp(pulse, 0.0, 1.6);

	// Soft vertical fade so the energy pulse dissolves cleanly at the top edge.
	float top_fade = 1.0 - smoothstep(0.76, 1.0, y);
	float hex_edge = hex_grid_edge(vec2(u_long * 2.4, y * 1.8));
	float impact_energy = clamp(pulse * top_fade * (0.48 + hex_edge * 0.95), 0.0, 0.96);

	float guard_amt = smoothstep(0.06, 0.65, v_guard);
	float guard_top_rim = smoothstep(0.78, 0.96, y) * (1.0 - smoothstep(0.96, 1.0, y));
	float chevron = smoothstep(0.68, 0.96, sin((u_long * 3.8 - abs(y - 0.48) * 3.2) - visual_time * 4.2) * 0.5 + 0.5);
	float guard_body = guard_amt * (top_fade * (0.12 + hex_edge * 0.34 + chevron * 0.14) + guard_top_rim * 0.48);

	float total = clamp(rest_energy + guard_body + impact_energy, 0.0, 0.96);
	if (total < 0.002) {
		discard;
	}

	// Electric-blue outer halo -> bright cyan body -> warm warning tint on high-guard slope turns -> white-cyan hex edges.
	vec3 outer_halo = vec3(0.06, 0.48, 0.95);
	vec3 guard_warn = vec3(0.24, 0.90, 0.98);
	vec3 guard_extreme = vec3(1.0, 0.78, 0.28);
	vec3 base_tint = mix(outer_halo, mix(guard_warn, guard_extreme, smoothstep(0.55, 1.0, v_guard) * 0.45), guard_amt);
	vec3 mid_col = mix(base_tint, field_color, clamp(pulse * 0.75, 0.0, 1.0));
	vec3 col = mix(mid_col, rail_color, clamp(hex_edge * 0.8 + pulse * 0.3 + guard_top_rim * 0.5, 0.0, 1.0)) * glow_boost;
	ALBEDO = col;
	ALPHA = total;
}
