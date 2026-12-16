shader_type spatial;
render_mode cull_back, depth_draw_opaque, specular_schlick_ggx;

uniform vec3 water_color : source_color = vec3(0.208, 0.682, 0.878);
uniform vec3 deep_color : source_color = vec3(0.043, 0.435, 0.627);
uniform vec3 sky_reflect_color : source_color = vec3(0.796, 0.918, 0.976);
uniform vec3 foam_color : source_color = vec3(0.95, 0.98, 1.0);
uniform vec3 sun_glint_color : source_color = vec3(1.0, 0.98, 0.92);

uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 splash_center = vec3(0.0, 0.0, 0.0);
uniform float splash_radius = 18.0;
uniform float splash_enabled = 0.0;

uniform float reflect_strength = 0.45;
uniform float spec_boost = 1.0;
uniform float wave_height = 0.14;
uniform float normal_strength = 0.55;
uniform int quality_level = 2;

varying highp vec3 v_world_pos;

highp float wrap_phase(highp float pos_term, highp float time_term) {
	return mod(pos_term, TAU) + mod(time_term, TAU);
}

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return len > 0.0001 ? v / len : fallback;
}

void vertex() {
	highp vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (quality_level > 0) {
		highp vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
		highp float cam_dist = length(cam_pos.xz - world_pos.xz);
		float wave_atten = 1.0 - smoothstep(180.0, 520.0, cam_dist);
		if (wave_atten > 0.001) {
			highp float t = TIME;
			float wave_a = sin(wrap_phase(world_pos.x * 0.026, t * 0.95)) * cos(wrap_phase(world_pos.z * 0.023, -t * 0.80));
			float wave_b = sin(wrap_phase((world_pos.x * 0.65 + world_pos.z * 0.76) * 0.021, -t * 0.70));
			float disp = (wave_a * 0.60 + wave_b * 0.40) * (wave_height * 0.65) * wave_atten;
			VERTEX.y += disp;
			world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		}
	}
	v_world_pos = world_pos;
}

void fragment() {
	highp vec2 p = v_world_pos.xz;
	highp float t = TIME;
	highp vec3 cam_pos = CAMERA_POSITION_WORLD;

	highp float dist_cam = length(cam_pos.xz - p);
	float detail_fade = 1.0 - smoothstep(45.0, 260.0, dist_cam);

	vec3 world_normal = vec3(0.0, 1.0, 0.0);
	float caustic = 0.0;
	float crest = 0.0;

	// Skip all wave trig on distant horizon pixels (detail_fade <= 0.005) and ultra-low tier.
	if (detail_fade > 0.005 && quality_level > 0) {
		float n_scale = normal_strength * detail_fade * 0.85;
		if (quality_level >= 2) {
			// Full 4-wave domain-warped water for High/Balanced tiers.
			vec2 warp = vec2(
				sin(wrap_phase(p.y * 0.095, t * 0.65)) * 1.45 + cos(wrap_phase(p.x * 0.070, -t * 0.45)) * 0.85,
				cos(wrap_phase(p.x * 0.088, -t * 0.58)) * 1.45 + sin(wrap_phase(p.y * 0.065, t * 0.42)) * 0.85
			);
			highp vec2 pw = p + warp;

			float p1 = wrap_phase(pw.x * 0.24 + pw.y * 0.06, t * 1.20);
			float p2 = wrap_phase(pw.x * -0.09 + pw.y * 0.27, -t * 1.05);
			float p3 = wrap_phase(pw.x * 0.22 - pw.y * 0.24, t * 1.45);
			float p4 = wrap_phase(pw.x * 0.14 + pw.y * 0.32, -t * 0.88);
			float c1 = wrap_phase(pw.x * 0.146 + pw.y * 0.243, t * 0.485);
			float c2 = wrap_phase(pw.x * 0.0085 + pw.y * 0.5665, -t * 1.9115);

			float cp1 = cos(p1);
			float cp2 = cos(p2);
			float cp3 = cos(p3);
			float cp4 = cos(p4);
			float dx = cp1 * 0.036 + cp2 * -0.024 + cp3 * 0.028 + cp4 * 0.022;
			float dz = cp1 * 0.020 + cp2 * 0.038 + cp3 * -0.026 + cp4 * 0.030;
			world_normal = safe_normalize(vec3(-dx * n_scale, 1.0, -dz * n_scale), vec3(0.0, 1.0, 0.0));

			float shimmer = (sin(p1 + cp2 * 0.9) + sin(p3 + cp4 * 0.9)) * 0.25 + 0.5;
			caustic = smoothstep(0.56, 0.94, shimmer);
			crest = smoothstep(0.78, 0.99, (sin(c1) + cos(c2)) * 0.25 + 0.5);
		} else {
			// Lightweight 2-wave analytical water for Performance tier (cuts fragment ALU >60%).
			float p1 = wrap_phase(p.x * 0.22 + p.y * 0.07, t * 1.15);
			float p2 = wrap_phase(p.x * -0.10 + p.y * 0.25, -t * 0.98);
			float cp1 = cos(p1);
			float cp2 = cos(p2);
			float dx = cp1 * 0.045 - cp2 * 0.032;
			float dz = cp1 * 0.026 + cp2 * 0.044;
			world_normal = safe_normalize(vec3(-dx * n_scale, 1.0, -dz * n_scale), vec3(0.0, 1.0, 0.0));

			float shimmer = (sin(p1) + cp2) * 0.25 + 0.5;
			caustic = smoothstep(0.58, 0.94, shimmer);
		}
	}

	NORMAL = safe_normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz, vec3(0.0, 1.0, 0.0));

	vec3 base_water = mix(deep_color, water_color, 0.44 + 0.56 * detail_fade);
	base_water += water_color * (caustic * 0.07 * detail_fade);
	base_water = mix(base_water, foam_color, crest * 0.08 * detail_fade);

	if (splash_enabled > 0.5) {
		float d_splash = length(p - splash_center.xz);
		float safe_rad = max(splash_radius, 1.0);
		float zone_t = 1.0 - smoothstep(0.0, safe_rad * 1.25, d_splash);
		if (zone_t > 0.001) {
			float ring_wave = sin(wrap_phase(d_splash * 0.95, -t * 2.4)) * 0.5 + 0.5;
			float zone_foam = smoothstep(0.76, 0.98, ring_wave) * zone_t * 0.24;
			base_water = mix(base_water, mix(water_color * 1.15, foam_color, 0.34), zone_t * 0.16 + zone_foam);
		}
	}

	vec3 V = safe_normalize(cam_pos - v_world_pos, vec3(0.0, 1.0, 0.0));
	float ndotv = clamp(dot(world_normal, V), 0.0, 1.0);
	float f1 = clamp(1.0 - ndotv, 0.0, 1.0);
	float fresnel = f1 * f1 * f1;
	float sky_mix = fresnel * clamp(0.10 + reflect_strength * 0.22, 0.08, 0.42);
	float horizon_fade = smoothstep(720.0, 1500.0, dist_cam);
	vec3 water_col = mix(base_water, sky_reflect_color, max(sky_mix, horizon_fade));

	// Fast repeated-squaring specular (~48 power) avoids expensive transcendental pow() per pixel.
	vec3 L = safe_normalize(sun_dir, vec3(0.0, 1.0, 0.0));
	vec3 H = safe_normalize(L + V, vec3(0.0, 1.0, 0.0));
	float ndoth = clamp(dot(world_normal, H), 0.0, 1.0);
	float s2 = ndoth * ndoth;
	float s4 = s2 * s2;
	float s8 = s4 * s4;
	float s16 = s8 * s8;
	float s48 = s16 * s16 * s16;
	float spec = s48 * (0.12 + reflect_strength * 0.45) * spec_boost * (1.0 - horizon_fade);

	ALBEDO = water_col;
	ROUGHNESS = mix(0.28, 0.14, clamp(reflect_strength, 0.0, 1.0));
	METALLIC = 0.04;
	SPECULAR = 0.48 * (1.0 - horizon_fade);
	EMISSION = sun_glint_color * spec * 0.26;
}
