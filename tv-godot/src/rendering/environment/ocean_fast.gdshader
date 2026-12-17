shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, fog_disabled;

uniform vec3 water_color : source_color = vec3(0.208, 0.682, 0.878);
uniform vec3 deep_color : source_color = vec3(0.043, 0.435, 0.627);
uniform vec3 sky_reflect_color : source_color = vec3(0.796, 0.918, 0.976);
uniform vec3 foam_color : source_color = vec3(0.95, 0.98, 1.0);
uniform vec3 sun_glint_color : source_color = vec3(1.0, 0.98, 0.92);

uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 splash_center = vec3(0.0, 0.0, 0.0);
uniform float splash_radius = 18.0;
uniform float splash_enabled = 0.0;

uniform sampler2D ripple_tex : filter_linear_mipmap, repeat_enable;
uniform float ripple_enabled = 0.0;

uniform float reflect_strength = 0.45;
uniform float spec_boost = 1.0;
uniform float wave_height = 0.14;
uniform float normal_strength = 0.55;
uniform int quality_level = 0;

varying highp vec3 v_world_pos;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return len > 0.0001 ? v / len : fallback;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	highp vec2 p = v_world_pos.xz;
	highp vec3 cam_pos = CAMERA_POSITION_WORLD;
	highp float dist_cam = length(cam_pos.xz - p);
	float detail_fade = 1.0 - smoothstep(38.0, 210.0, dist_cam);

	vec3 base_water = mix(deep_color, water_color, 0.42 + 0.58 * detail_fade);

	vec3 N = vec3(0.0, 1.0, 0.0);
	if (ripple_enabled > 0.5 && detail_fade > 0.01) {
		highp vec2 uv = p * 0.032 + vec2(TIME * 0.022, TIME * 0.015);
		vec3 rip = texture(ripple_tex, uv).rgb;
		vec2 n_xz = (rip.rg - vec2(0.5)) * (normal_strength * 0.82 * detail_fade);
		N = normalize(vec3(n_xz.x, 1.0, n_xz.y));
		float caustic = smoothstep(0.58, 0.94, rip.b) * detail_fade;
		base_water = mix(base_water, mix(water_color * 1.18, foam_color, 0.30), caustic * 0.22);
	}

	if (splash_enabled > 0.5) {
		float d_splash = length(p - splash_center.xz);
		float safe_rad = max(splash_radius, 1.0);
		float zone_t = 1.0 - smoothstep(0.0, safe_rad * 1.28, d_splash);
		if (zone_t > 0.001) {
			float ring_band = smoothstep(0.32, 0.94, sin(d_splash * 0.85 - TIME * 2.2) * 0.5 + 0.5) * zone_t * 0.20;
			base_water = mix(base_water, mix(water_color * 1.16, foam_color, 0.38), zone_t * 0.16 + ring_band);
		}
	}

	vec3 V = safe_normalize(cam_pos - v_world_pos, vec3(0.0, 1.0, 0.0));
	float f1 = 1.0 - clamp(dot(N, V), 0.0, 1.0);
	float fresnel = f1 * f1 * f1;
	float sky_mix = fresnel * clamp(0.12 + reflect_strength * 0.26, 0.10, 0.48);
	float horizon_fade = smoothstep(660.0, 1280.0, dist_cam);
	vec3 water_col = mix(base_water, sky_reflect_color, max(sky_mix, horizon_fade));

	vec3 H = safe_normalize(sun_dir + V, vec3(0.0, 1.0, 0.0));
	float ndoth = clamp(dot(N, H), 0.0, 1.0);
	float s2 = ndoth * ndoth;
	float s4 = s2 * s2;
	float s8 = s4 * s4;
	float s16 = s8 * s8;
	float s32 = s16 * s16;
	float sparkle = (s32 * 0.62 + s8 * 0.08) * (0.14 + reflect_strength * 0.32) * spec_boost * (1.0 - horizon_fade);

	ALBEDO = water_col + sun_glint_color * sparkle;
}
