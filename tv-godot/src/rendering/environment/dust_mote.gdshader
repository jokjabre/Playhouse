shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform;

// Floating sunlit/moonlit dust motes drifting lazily through the Kid's Bedroom window shafts.
//   INSTANCE_CUSTOM = (phase, drift_speed, bob_amp, base_size)

uniform float visual_time = 0.0;
uniform vec3 mote_color : source_color = vec3(1.0, 0.95, 0.82);
uniform float mote_intensity = 0.55;

varying float v_twinkle;

void vertex() {
	float phase = INSTANCE_CUSTOM.x * 6.2831853;
	float spd = max(0.1, INSTANCE_CUSTOM.y);
	float amp = INSTANCE_CUSTOM.z;
	float sz = INSTANCE_CUSTOM.w;

	vec3 p = MODEL_MATRIX[3].xyz;
	p.x += sin(visual_time * 0.24 * spd + phase) * amp;
	p.y += sin(visual_time * 0.18 * spd + phase * 1.37) * (amp * 0.72);
	p.z += cos(visual_time * 0.21 * spd + phase * 0.83) * amp;

	v_twinkle = 0.55 + 0.45 * sin(visual_time * 1.35 * spd + phase * 2.1);
	vec3 center_view = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	VERTEX = center_view + vec3(VERTEX.x * sz, VERTEX.y * sz, 0.0);
}

void fragment() {
	vec2 d = UV * 2.0 - vec2(1.0);
	float r2 = dot(d, d);
	float glow = clamp(1.0 - smoothstep(0.05, 0.98, r2), 0.0, 1.0);
	float alpha = glow * glow * v_twinkle * mote_intensity;
	ALBEDO = mote_color * alpha;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
