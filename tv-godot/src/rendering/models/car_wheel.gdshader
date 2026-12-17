shader_type spatial;
render_mode cull_back, depth_draw_opaque, unshaded;

// Single-surface stylized wheel shader (cuts wheel draw calls from 2 -> 1).
// UV.x < 0.5 = matte dark rubber tire; UV.x >= 0.5 = metallic colored rim using COLOR.rgb.

uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 sun_color : source_color = vec3(1.0, 0.969, 0.902);
uniform vec3 sky_color : source_color = vec3(0.62, 0.82, 0.98);
uniform vec3 ground_color : source_color = vec3(0.18, 0.34, 0.48);
uniform float sun_energy = 1.0;
uniform float ambient_energy = 0.65;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec3 v_rim_col;

vec3 safe_norm(vec3 v, vec3 fb) {
	float l = length(v);
	return l > 0.0001 ? v / l : fb;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_rim_col = COLOR.rgb;
}

void fragment() {
	vec3 N = safe_norm(v_world_normal, vec3(0.0, 1.0, 0.0));
	vec3 V = safe_norm(CAMERA_POSITION_WORLD - v_world_pos, vec3(0.0, 1.0, 0.0));
	vec3 L = safe_norm(sun_dir, vec3(0.498, 0.769, 0.395));
	vec3 H = safe_norm(L + V, vec3(0.0, 1.0, 0.0));

	float is_rim = step(0.5, UV.x);
	vec3 tire_col = vec3(0.013, 0.015, 0.022);
	vec3 base_col = mix(tire_col, v_rim_col, is_rim);

	float hemi = N.y * 0.5 + 0.5;
	vec3 amb = mix(ground_color, sky_color, hemi) * ambient_energy;
	float ndotl = clamp(dot(N, L) * 0.78 + 0.22, 0.0, 1.0);

	float ndoth = clamp(dot(N, H), 0.0, 1.0);
	float s2 = ndoth * ndoth;
	float s4 = s2 * s2;
	float s16 = s4 * s4 * s4 * s4;
	float spec = mix(s4 * 0.06, s16 * 0.65, is_rim) * sun_energy;

	vec3 lit = base_col * (amb + sun_color * ndotl * sun_energy);
	ALBEDO = lit + mix(sun_color, v_rim_col + sun_color * 0.5, is_rim) * spec;
}
