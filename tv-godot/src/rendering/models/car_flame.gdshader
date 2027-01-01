shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

// Single-draw-call GPU exhaust flame flicker shader.
//   INSTANCE_CUSTOM.r = racer index / 32.0 (phase offset per car)
//   INSTANCE_CUSTOM.g = boost intensity (0.0 = high-speed cruise, 1.0 = active nitro boost)
//   Mesh vertex colors mark outer cobalt/cyan shell (r < 0.5) vs inner white-cyan core (r >= 0.5).
//   Mesh UV.y runs 1.0 at the exhaust nozzle (z = 0.0) to 0.0 at the flame tip (z = -length).

uniform float visual_time = 0.0;

varying float v_car_phase;
varying float v_boost;

void vertex() {
	float car_id = INSTANCE_CUSTOM.r * 32.0;
	float boost_t = clamp(INSTANCE_CUSTOM.g, 0.0, 1.0);
	v_car_phase = INSTANCE_CUSTOM.r;
	v_boost = boost_t;
	float flick = 0.90 + sin(visual_time * 38.0 + car_id * 1.7) * 0.10 + sin(visual_time * 61.0 + car_id * 3.1) * 0.05;
	float f_len = mix(0.55, 1.08, boost_t) * flick;
	float tip_t = clamp(1.0 - UV.y, 0.0, 1.0);
	// Pin exhaust base strictly at z = 0.0 so flickering stretches backward without hiding in the bumper.
	VERTEX.z *= f_len;
	float flutter = sin(visual_time * 47.0 + car_id * 2.3 + tip_t * 5.0) * 0.016 * tip_t * mix(0.5, 1.0, boost_t);
	VERTEX.y += flutter;
}

void fragment() {
	float boost_t = v_boost;
	float base_t = clamp(UV.y, 0.0, 1.0);
	float is_core = step(0.5, COLOR.r);

	// Soft Fresnel rim highlights the flame silhouette without looking like a solid neon block.
	float ndv = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(clamp(1.0 - ndv, 0.0, 1.0), 1.65);

	// Muted sky-blue/ice-blue fill with a crisper brighter edge outline.
	vec3 outer_fill = mix(vec3(0.28, 0.50, 0.80), vec3(0.56, 0.78, 0.96), smoothstep(0.25, 0.95, base_t));
	vec3 outer_edge = vec3(0.84, 0.94, 1.0);
	vec3 outer_col = mix(outer_fill, outer_edge, rim * 0.78);
	vec3 core_col = mix(vec3(0.68, 0.86, 0.98), vec3(0.96, 0.99, 1.0), smoothstep(0.30, 0.92, base_t));

	float tip_fade = smoothstep(0.0, 0.38, base_t);
	float outer_alpha = tip_fade * mix(0.14, 0.56, rim);
	float core_alpha = smoothstep(0.06, 0.45, base_t) * mix(0.26, 0.48, rim);

	float flicker_a = 0.92 + sin(visual_time * 44.0 + v_car_phase * 54.0 + base_t * 4.0) * 0.08;
	float boost_alpha = mix(0.70, 1.0, boost_t);

	ALBEDO = mix(outer_col, core_col, is_core);
	ALPHA = clamp(mix(outer_alpha, core_alpha, is_core) * flicker_a * boost_alpha, 0.0, 1.0);
}
