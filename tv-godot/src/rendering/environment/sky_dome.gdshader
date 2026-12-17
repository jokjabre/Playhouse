shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque, fog_disabled;

uniform vec3 sky_top_color : source_color = vec3(0.20, 0.56, 0.94);
uniform vec3 sky_mid_color : source_color = vec3(0.55, 0.80, 0.97);
uniform vec3 sky_horizon_color : source_color = vec3(0.84, 0.93, 0.98);
uniform vec3 ground_horizon_color : source_color = vec3(0.72, 0.86, 0.95);
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.90);
uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);

uniform float sky_energy = 1.05;
uniform float sun_disc_strength = 0.55;
uniform float sun_halo_strength = 0.35;
uniform float star_intensity = 0.0;

varying vec3 v_local_pos;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return len > 0.0001 ? v / len : fallback;
}

float hash31(vec3 p) {
	p = fract(p * vec3(443.8975, 397.2973, 491.1871));
	p += dot(p, p.yxz + 19.19);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	v_local_pos = VERTEX;
}

void fragment() {
	vec3 dir = safe_normalize(v_local_pos, vec3(0.0, 1.0, 0.0));
	float y = clamp(dir.y, -1.0, 1.0);

	vec3 col;
	if (y >= 0.0) {
		float low_band = smoothstep(0.0, 0.28, y);
		float cy = clamp(y, 0.0, 1.0);
		float high_band = (cy + sqrt(cy)) * 0.5;
		vec3 horizon_to_mid = mix(sky_horizon_color, sky_mid_color, low_band);
		col = mix(horizon_to_mid, sky_top_color, high_band);
	} else {
		float down_t = smoothstep(0.0, 0.32, -y);
		col = mix(sky_horizon_color, ground_horizon_color, down_t);
	}

	if (sun_disc_strength + sun_halo_strength > 0.001) {
		vec3 s_dir = safe_normalize(sun_dir, vec3(0.498, 0.769, 0.395));
		float sun_dot = clamp(dot(dir, s_dir), 0.0, 1.0);
		float s2 = sun_dot * sun_dot;
		float s8 = s2 * s2 * s2 * s2;
		float s64 = s8 * s8 * s8 * s8;
		float s256 = s64 * s64 * s64 * s64;
		float halo = s8 * (0.45 * sun_halo_strength) + s64 * (0.75 * sun_halo_strength);
		float disc = smoothstep(0.9965, 0.9993, sun_dot) * sun_disc_strength + s256 * (0.35 * sun_disc_strength);
		col += sun_color * (halo + disc) * smoothstep(-0.08, 0.14, y);
	}

	if (star_intensity > 0.01 && y > 0.04) {
		vec3 cell = floor(dir * 165.0);
		float rnd = hash31(cell);
		if (rnd > 0.991) {
			vec3 cell_center = safe_normalize(cell + vec3(0.5), dir);
			float angular = clamp(dot(dir, cell_center), 0.0, 1.0);
			float star_spot = smoothstep(0.99985, 0.99999, angular);
			float height_fade = smoothstep(0.04, 0.30, y);
			float bright = (0.55 + 0.45 * fract(rnd * 97.3)) * star_intensity * height_fade;
			col += vec3(0.86, 0.92, 1.0) * (star_spot * bright * 1.4);
		}
	}

	ALBEDO = col * sky_energy;
}
