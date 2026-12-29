shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform;

// Single-draw-call additive GPU particle shader for velocity-stretched sparks & slipstream ribbons.
// Same O(1) ballistic encoding as particle_ballistic.gdshader:
//   MODEL_MATRIX[0].xyz = initial velocity v0
//   MODEL_MATRIX[2].z   = velocity stretch multiplier
//   MODEL_MATRIX[3].xyz = spawn world position p0
//   INSTANCE_CUSTOM     = (spawn_time, max_life, gravity, base_size)
//   COLOR               = linear particle tint + base alpha

uniform float visual_time = 0.0;

varying float v_age;

void vertex() {
	vec3 p0 = MODEL_MATRIX[3].xyz;
	vec3 v0 = MODEL_MATRIX[0].xyz;
	float stretch = max(1.0, MODEL_MATRIX[2].z);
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
		vec3 v = vec3(v0.x, v0.y - gravity * t, v0.z);
		vec3 p = p0 + v0 * t + vec3(0.0, -0.5 * gravity * t * t, 0.0);
		float fade = 1.0 - age;
		float sz = base_size * (0.45 + 0.55 * fade);
		float v_len_sq = dot(v, v);
		vec3 world_pos;
		if (v_len_sq > 0.0001) {
			float v_len = sqrt(v_len_sq);
			vec3 y_axis = v / v_len;
			vec3 ref = abs(y_axis.z) < 0.99 ? vec3(0.0, 0.0, -1.0) : vec3(1.0, 0.0, 0.0);
			vec3 x_axis = normalize(cross(y_axis, ref));
			vec3 z_axis = normalize(cross(x_axis, y_axis));
			float spd_boost = clamp(v_len * 0.08, 0.6, 2.4);
			float r_sc = sz * 0.36;
			float l_sc = sz * stretch * spd_boost;
			world_pos = p + x_axis * (VERTEX.x * r_sc) + y_axis * (VERTEX.y * l_sc) + z_axis * (VERTEX.z * r_sc);
		} else {
			world_pos = p + VERTEX * sz;
		}
		VERTEX = (VIEW_MATRIX * vec4(world_pos, 1.0)).xyz;
	}
}

void fragment() {
	float life_fade = clamp(1.0 - v_age, 0.0, 1.0);
	float hot_boost = 1.25 + life_fade * 1.4;
	ALBEDO = COLOR.rgb * (hot_boost * life_fade * COLOR.a);
	ALPHA = clamp(life_fade * COLOR.a, 0.0, 1.0);
}
