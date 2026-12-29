shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, skip_vertex_transform;

// Single-draw-call camera-facing soft billowing particle shader (tire smoke, landing dust, ocean foam mist).
// Static spawn parameters encoded once per slot at emit time:
//   MODEL_MATRIX[0].xyz = initial velocity v0
//   MODEL_MATRIX[2].z   = air drag coefficient (exponential slowdown)
//   MODEL_MATRIX[3].xyz = spawn world position p0
//   INSTANCE_CUSTOM     = (spawn_time, max_life, gravity, base_size)
//   COLOR               = linear smoke/mist tint + peak alpha

uniform float visual_time = 0.0;

varying float v_age;

void vertex() {
	vec3 p0 = MODEL_MATRIX[3].xyz;
	vec3 v0 = MODEL_MATRIX[0].xyz;
	float drag = max(0.05, MODEL_MATRIX[2].z);
	float spawn_time = INSTANCE_CUSTOM.x;
	float max_life = max(0.02, INSTANCE_CUSTOM.y);
	float gravity = INSTANCE_CUSTOM.z;
	float base_size = INSTANCE_CUSTOM.w;

	float t = visual_time - spawn_time;
	if (t < 0.0 || t >= max_life) {
		v_age = 1.0;
		VERTEX = (VIEW_MATRIX * vec4(p0, 1.0)).xyz;
	} else {
		float age = t / max_life;
		v_age = age;
		float drag_factor = (1.0 - exp(-drag * t)) / drag;
		vec3 p = p0 + v0 * drag_factor + vec3(0.0, -0.5 * gravity * t * t, 0.0);
		float inv = 1.0 - age;
		float grow = mix(0.55, 1.85, 1.0 - inv * inv);
		float sz = base_size * grow;
		vec3 center_view = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		VERTEX = center_view + vec3(VERTEX.x * sz, VERTEX.y * sz, 0.0);
	}
}

void fragment() {
	vec2 d = UV * 2.0 - vec2(1.0);
	float r2 = dot(d, d);
	float soft_disc = clamp(1.0 - smoothstep(0.15, 0.98, r2), 0.0, 1.0);
	float env_in = smoothstep(0.0, 0.14, v_age);
	float env_out = pow(clamp(1.0 - v_age, 0.0, 1.0), 1.35);
	float alpha = soft_disc * env_in * env_out * COLOR.a;
	ALBEDO = COLOR.rgb;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
