shader_type spatial;
render_mode unshaded, skip_vertex_transform;

// Single-draw-call GPU ballistic particle shader (WebGL2 + Mobile Vulkan safe).
// Static spawn parameters encoded once per slot at emit time:
//   MODEL_MATRIX[0].xyz = initial velocity v0
//   MODEL_MATRIX[2].z   = velocity stretch multiplier
//   MODEL_MATRIX[3].xyz = spawn world position p0
//   INSTANCE_CUSTOM     = (spawn_time, max_life, gravity, base_size)
//   COLOR.rgb           = particle albedo color

uniform float visual_time = 0.0;

varying vec3 v_color;

void vertex() {
	vec3 p0 = MODEL_MATRIX[3].xyz;
	vec3 v0 = MODEL_MATRIX[0].xyz;
	float stretch = MODEL_MATRIX[2].z;
	float spawn_time = INSTANCE_CUSTOM.x;
	float max_life = max(0.02, INSTANCE_CUSTOM.y);
	float gravity = INSTANCE_CUSTOM.z;
	float base_size = INSTANCE_CUSTOM.w;

	float t = visual_time - spawn_time;
	if (t < 0.0 || t >= max_life) {
		// Collapse expired/inactive instances to a zero-area point in view space.
		VERTEX = (VIEW_MATRIX * vec4(p0, 1.0)).xyz;
		v_color = COLOR.rgb;
	} else {
		vec3 v = vec3(v0.x, v0.y - gravity * t, v0.z);
		vec3 p = p0 + v0 * t + vec3(0.0, -0.5 * gravity * t * t, 0.0);
		float fade = 1.0 - (t / max_life);
		float sz = base_size * fade;
		float v_len_sq = dot(v, v);
		vec3 world_pos;
		if (stretch > 1.001 && v_len_sq > 0.0001) {
			vec3 y_axis = v * inversesqrt(v_len_sq);
			vec3 ref = abs(y_axis.z) < 0.99 ? vec3(0.0, 0.0, -1.0) : vec3(1.0, 0.0, 0.0);
			vec3 x_axis = normalize(cross(y_axis, ref));
			vec3 z_axis = normalize(cross(x_axis, y_axis));
			float r_sc = sz * 0.55;
			float l_sc = sz * stretch;
			world_pos = p + x_axis * (VERTEX.x * r_sc) + y_axis * (VERTEX.y * l_sc) + z_axis * (VERTEX.z * r_sc);
		} else {
			world_pos = p + VERTEX * sz;
		}
		VERTEX = (VIEW_MATRIX * vec4(world_pos, 1.0)).xyz;
		v_color = COLOR.rgb;
	}
}

void fragment() {
	ALBEDO = v_color;
}
