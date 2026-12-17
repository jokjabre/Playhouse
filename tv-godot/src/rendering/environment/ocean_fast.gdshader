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
	float detail_fade = 1.0 - smoothstep(45.0, 260.0, dist_cam);

	vec3 base_water = mix(deep_color, water_color, 0.44 + 0.56 * detail_fade);

	if (splash_enabled > 0.5) {
		float d_splash = length(p - splash_center.xz);
		float safe_rad = max(splash_radius, 1.0);
		float zone_t = 1.0 - smoothstep(0.0, safe_rad * 1.25, d_splash);
		if (zone_t > 0.001) {
			float ring_band = smoothstep(0.35, 0.95, sin(d_splash * 0.85) * 0.5 + 0.5) * zone_t * 0.16;
			base_water = mix(base_water, mix(water_color * 1.15, foam_color, 0.34), zone_t * 0.16 + ring_band);
		}
	}

	vec3 V = safe_normalize(cam_pos - v_world_pos, vec3(0.0, 1.0, 0.0));
	float f1 = clamp(1.0 - clamp(V.y, 0.0, 1.0), 0.0, 1.0);
	float fresnel = f1 * f1 * f1;
	float sky_mix = fresnel * clamp(0.10 + reflect_strength * 0.22, 0.08, 0.42);
	float horizon_fade = smoothstep(680.0, 1300.0, dist_cam);
	vec3 water_col = mix(base_water, sky_reflect_color, max(sky_mix, horizon_fade));

	vec3 L = safe_normalize(sun_dir, vec3(0.0, 1.0, 0.0));
	vec3 H = safe_normalize(L + V, vec3(0.0, 1.0, 0.0));
	float ndoth = clamp(H.y, 0.0, 1.0);
	float s2 = ndoth * ndoth;
	float s4 = s2 * s2;
	float s16 = s4 * s4;
	float s32 = s16 * s16;
	float spec = s32 * (0.08 + reflect_strength * 0.24) * spec_boost * (1.0 - horizon_fade);

	ALBEDO = water_col + sun_glint_color * spec;
}
