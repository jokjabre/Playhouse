shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

// Continuous animated rushing water ribbon & start-mouth pour stream shader
// for WaterChuteTrackProvider. All scalar uniforms are float for WebGL2/ANGLE.

uniform vec3 water_color : source_color = vec3(0.64, 0.89, 0.99);
uniform vec3 foam_color : source_color = vec3(0.95, 0.99, 1.0);
uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 sun_color : source_color = vec3(1.0, 0.969, 0.902);
uniform vec3 sky_color : source_color = vec3(0.62, 0.82, 0.98);
uniform vec3 fog_color : source_color = vec3(0.80, 0.91, 0.98);

uniform float flow_speed = 5.4;
uniform float alpha_val = 0.54;
uniform float sun_energy = 1.05;
uniform float visual_time = 0.0;
uniform float fog_begin = 140.0;
uniform float fog_end = 680.0;

varying highp vec4 v_world_pos_foam;
varying vec3 v_world_normal;
varying vec2 v_uv;

vec3 safe_norm(vec3 v, vec3 fb) {
	float l = length(v);
	return l > 0.0001 ? v / l : fb;
}

void vertex() {
	highp vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_pos_foam = vec4(world_pos, COLOR.a);
	v_world_normal = safe_norm((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
	v_uv = UV;
}

void fragment() {
	vec3 world_pos = v_world_pos_foam.xyz;
	float extra_foam = clamp(v_world_pos_foam.w, 0.0, 1.0);
	vec3 N = safe_norm(v_world_normal, vec3(0.0, 1.0, 0.0));
	vec3 V = safe_norm(CAMERA_POSITION_WORLD - world_pos, vec3(0.0, 1.0, 0.0));
	vec3 L = safe_norm(sun_dir, vec3(0.498, 0.769, 0.395));

	// Scrolling dual-layer rushing current streaks & aerated foam crests.
	float v_fast = v_uv.y - visual_time * flow_speed;
	float v_slow = v_uv.y * 0.62 - visual_time * (flow_speed * 0.72);
	float u_center = abs(v_uv.x - 0.5) * 2.0;

	float streak_a = sin(v_uv.x * 24.0 + sin(v_fast * 1.9) * 1.4) * 0.5 + 0.5;
	float streak_b = sin(v_uv.x * 38.0 - v_slow * 3.4 + cos(v_fast * 2.7) * 1.1) * 0.5 + 0.5;
	float wave_crest = pow(streak_a * 0.55 + streak_b * 0.45, 2.2);

	float edge_meniscus = smoothstep(0.68, 0.98, u_center);
	float edge_wave = sin(v_fast * 6.5 + v_uv.x * 14.0) * 0.5 + 0.5;
	float foam_mask = clamp(
		edge_meniscus * (0.62 + edge_wave * 0.38)
		+ wave_crest * 0.42
		+ extra_foam * 0.68,
		0.0,
		1.0
	);

	// Sparkling sunlight reflection on moving ripples.
	vec3 Nw = safe_norm(N + vec3((streak_a - 0.5) * 0.18, 0.0, (streak_b - 0.5) * 0.14), N);
	vec3 H = safe_norm(L + V, vec3(0.0, 1.0, 0.0));
	float ndoth = clamp(dot(Nw, H), 0.0, 1.0);
	float s2 = ndoth * ndoth;
	float s4 = s2 * s2;
	float s8 = s4 * s4;
	float s16 = s8 * s8;
	float s32 = s16 * s16;
	float glint = s32 * min(sun_energy, 1.45) * 0.65;

	float f1 = 1.0 - clamp(abs(dot(Nw, V)), 0.0, 1.0);
	float fresnel = f1 * f1;

	vec3 body_col = mix(water_color * COLOR.rgb, sky_color, 0.25 + fresnel * 0.30);
	vec3 col = mix(body_col, foam_color, foam_mask * 0.85) + sun_color * glint;
	vec3 excess = max(col - vec3(0.98), vec3(0.0));
	col = col - excess + excess / (vec3(1.0) + excess * 0.7);

	float dist = length(CAMERA_POSITION_WORLD - world_pos);
	float fog_t = clamp((dist - fog_begin) / max(fog_end - fog_begin, 1.0), 0.0, 1.0);
	ALBEDO = mix(col, fog_color, fog_t);

	// Feather outer edge smoothly so the water sheet melts cleanly into the trough walls.
	float edge_fade = 1.0 - smoothstep(0.92, 1.0, u_center);
	float out_alpha = (alpha_val + foam_mask * 0.34 + glint * 0.22) * mix(edge_fade, 1.0, extra_foam);
	ALPHA = clamp(out_alpha, 0.08, 0.90);
}
