shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, fog_disabled;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform float use_albedo_tex : hint_range(0.0, 1.0) = 0.0;
uniform float use_vertex_color : hint_range(0.0, 1.0) = 1.0;
uniform vec3 emission_color : source_color = vec3(0.0, 0.0, 0.0);
uniform float emission_energy = 0.0;

uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 sun_color : source_color = vec3(1.0, 0.969, 0.902);
uniform vec3 sky_color : source_color = vec3(0.62, 0.82, 0.98);
uniform vec3 ground_color : source_color = vec3(0.18, 0.34, 0.48);
uniform vec3 fog_color : source_color = vec3(0.80, 0.91, 0.98);
uniform float sun_energy = 1.0;
uniform float ambient_energy = 0.65;
uniform float spec_strength = 0.22;
uniform float fog_begin = 260.0;
uniform float fog_end = 1050.0;

varying highp vec3 v_world_pos;
varying vec3 v_world_normal;

vec3 prop_safe_norm(vec3 v, vec3 fb) {
	float l = length(v);
	return l > 0.0001 ? v / l : fb;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = prop_safe_norm((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
}

void fragment() {
	vec3 base_col = albedo_color.rgb;
	if (use_albedo_tex > 0.5) {
		base_col *= texture(albedo_tex, UV).rgb;
	}
	if (use_vertex_color > 0.5) {
		base_col *= COLOR.rgb;
	}

	vec3 N = prop_safe_norm(v_world_normal, vec3(0.0, 1.0, 0.0));
	vec3 V = prop_safe_norm(CAMERA_POSITION_WORLD - v_world_pos, vec3(0.0, 1.0, 0.0));
	vec3 L = prop_safe_norm(sun_dir, vec3(0.498, 0.769, 0.395));
	vec3 H = prop_safe_norm(L + V, vec3(0.0, 1.0, 0.0));

	float hemi = N.y * 0.5 + 0.5;
	vec3 amb = mix(ground_color, sky_color, hemi) * ambient_energy;
	float ndotl = clamp(dot(N, L) * 0.70 + 0.30, 0.0, 1.0);
	float ndoth = clamp(dot(N, H), 0.0, 1.0);
	float s2 = ndoth * ndoth;
	float s4 = s2 * s2;
	float s8 = s4 * s4;

	vec3 col = base_col * (amb + sun_color * ndotl * sun_energy);
	col += sun_color * (s8 * spec_strength * sun_energy);
	col += emission_color * emission_energy;

	float dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float fog_t = clamp((dist - fog_begin) / max(fog_end - fog_begin, 1.0), 0.0, 1.0);
	ALBEDO = mix(col, fog_color, fog_t);
}
