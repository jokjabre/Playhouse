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

varying vec3 v_world_pos;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float cam_dist = length(CAMERA_POSITION_WORLD.xz - world_pos.xz);
	float wave_atten = 1.0 - smoothstep(180.0, 520.0, cam_dist);
	float wave_a = sin(world_pos.x * 0.026 + TIME * 0.95) * cos(world_pos.z * 0.023 - TIME * 0.80);
	float wave_b = sin((world_pos.x * 0.65 + world_pos.z * 0.76) * 0.021 - TIME * 0.70);
	float disp = (wave_a * 0.60 + wave_b * 0.40) * (wave_height * 0.65) * wave_atten;
	VERTEX.y += disp;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world_pos.xz;
	float t = TIME;

	float dist_cam = length(CAMERA_POSITION_WORLD.xz - p);
	float detail_fade = 1.0 - smoothstep(45.0, 260.0, dist_cam);

	// Domain-warped non-collinear wave phases so ripples curve organically with zero straight grid lines.
	vec2 warp = vec2(
		sin(p.y * 0.095 + t * 0.65) * 1.45 + cos(p.x * 0.070 - t * 0.45) * 0.85,
		cos(p.x * 0.088 - t * 0.58) * 1.45 + sin(p.y * 0.065 + t * 0.42) * 0.85
	);
	vec2 pw = p + warp;

	float p1 = pw.x * 0.24 + pw.y * 0.06 + t * 1.20;
	float p2 = pw.x * -0.09 + pw.y * 0.27 - t * 1.05;
	float p3 = pw.x * 0.22 - pw.y * 0.24 + t * 1.45;
	float p4 = pw.x * 0.14 + pw.y * 0.32 - t * 0.88;

	float dx = cos(p1) * 0.036 + cos(p2) * -0.024 + cos(p3) * 0.028 + cos(p4) * 0.022;
	float dz = cos(p1) * 0.020 + cos(p2) * 0.038 + cos(p3) * -0.026 + cos(p4) * 0.030;
	float n_scale = normal_strength * detail_fade * 0.85;
	vec3 world_normal = normalize(vec3(-dx * n_scale, 1.0, -dz * n_scale));

	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);

	// Soft organic caustic shimmer and micro-crests faded smoothly before distant horizon.
	float shimmer = (sin(p1 + cos(p2) * 0.9) + sin(p3 + cos(p4) * 0.9)) * 0.25 + 0.5;
	float caustic = smoothstep(0.56, 0.94, shimmer);
	float crest = smoothstep(0.78, 0.99, (sin(p1 * 1.25 - p3 * 0.7) + cos(p2 * 1.15 + p4 * 0.8)) * 0.25 + 0.5);

	vec3 base_water = mix(deep_color, water_color, 0.44 + 0.56 * detail_fade);
	base_water += water_color * (caustic * 0.07 * detail_fade);
	base_water = mix(base_water, foam_color, crest * 0.08 * detail_fade);

	if (splash_enabled > 0.5) {
		float d_splash = length(p - splash_center.xz);
		float safe_rad = max(splash_radius, 1.0);
		float zone_t = 1.0 - smoothstep(0.0, safe_rad * 1.25, d_splash);
		float ring_wave = sin(d_splash * 0.95 - t * 2.4) * 0.5 + 0.5;
		float zone_foam = smoothstep(0.76, 0.98, ring_wave) * zone_t * 0.24;
		base_water = mix(base_water, mix(water_color * 1.15, foam_color, 0.34), zone_t * 0.16 + zone_foam);
	}

	vec3 V = normalize(CAMERA_POSITION_WORLD - v_world_pos + vec3(0.0, 0.0001, 0.0));
	float ndotv = clamp(dot(world_normal, V), 0.0, 1.0);
	float fresnel = pow(max(1.0 - ndotv, 0.0001), 3.4);
	float sky_mix = fresnel * clamp(0.10 + reflect_strength * 0.22, 0.08, 0.42);
	float horizon_fade = smoothstep(720.0, 1500.0, dist_cam);
	vec3 water_col = mix(base_water, sky_reflect_color, max(sky_mix, horizon_fade));

	vec3 L = normalize(sun_dir + vec3(0.0, 0.0001, 0.0));
	vec3 H = normalize(L + V + vec3(0.0, 0.0001, 0.0));
	float spec = pow(max(dot(world_normal, H), 0.0001), 56.0) * (0.12 + reflect_strength * 0.45) * spec_boost * (1.0 - horizon_fade);

	ALBEDO = water_col;
	ROUGHNESS = mix(0.28, 0.14, clamp(reflect_strength, 0.0, 1.0));
	METALLIC = 0.04;
	SPECULAR = 0.48 * (1.0 - horizon_fade);
	EMISSION = sun_glint_color * spec * 0.26;
}
