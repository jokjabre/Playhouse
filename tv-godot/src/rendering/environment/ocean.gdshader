shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, fog_disabled;

// Propagated unshaded mipmapped ripple ocean for Balanced/High tiers:
// eliminates 14+ per-pixel trig ops, redundant PBR lighting, shadow sampling,
// and distant shimmer aliasing while keeping vertex swells, dual counter-scrolling
// ripple normals, caustics, crests, Fresnel sky reflection, and sun sparkle.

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
uniform float quality_level = 2.0;
uniform float visual_time = 0.0;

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
	if (quality_level > 0.5) {
		highp vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
		highp float cam_dist = length(cam_pos.xz - world_pos.xz);
		float wave_atten = 1.0 - smoothstep(180.0, 520.0, cam_dist);
		if (wave_atten > 0.001) {
			highp float t = visual_time;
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
	highp vec3 cam_pos = CAMERA_POSITION_WORLD;
	highp float dist_cam = length(cam_pos.xz - p);
	float detail_fade = 1.0 - smoothstep(45.0, 260.0, dist_cam);

	vec3 base_water = mix(deep_color * 0.84, water_color, 0.36 + 0.64 * detail_fade);
	vec3 world_normal = vec3(0.0, 1.0, 0.0);

	// Multi-octave counter-scrolling mipmapped ripple lookups:
	// fine detail + rotated cross-swell (High) + low-frequency rotated macro-swell to eliminate visible tiling.
	// Keep texture() inside uniform control flow (ripple_enabled / quality_level) for strict ANGLE D3D11/Metal WebGL2.
	if (ripple_enabled > 0.5) {
		highp float t = visual_time;
		highp vec2 uv_a = p * 0.024 + vec2(t * 0.018, t * 0.012);
		vec3 rip_a = texture(ripple_tex, uv_a).rgb;
		// Low-frequency macro-swell rotated by ~-37 deg (-0.645 rad) to break up periodic grid repetition.
		highp vec2 p_macro = vec2(p.x * 0.7991 + p.y * 0.6012, -p.x * 0.6012 + p.y * 0.7991);
		highp vec2 uv_macro = p_macro * 0.0042 + vec2(t * 0.0031, -t * 0.0024);
		vec3 rip_m = texture(ripple_tex, uv_macro).rgb;
		vec2 grad_m_rot = rip_m.rg - vec2(0.5);
		vec2 grad_m = vec2(
			grad_m_rot.x * 0.7991 - grad_m_rot.y * 0.6012,
			grad_m_rot.x * 0.6012 + grad_m_rot.y * 0.7991
		);
		float macro_fade = 1.0 - smoothstep(160.0, 720.0, dist_cam);

		vec2 n_xz;
		float rip_h;
		float n_boost = quality_level >= 2.5 ? 1.18 : 0.95;
		if (quality_level >= 1.5) {
			highp vec2 p_rot = vec2(p.x * 0.7986 - p.y * 0.6018, p.x * 0.6018 + p.y * 0.7986);
			highp vec2 uv_b = p_rot * 0.039 + vec2(-t * 0.014, t * 0.019);
			vec3 rip_b = texture(ripple_tex, uv_b).rgb;
			vec2 grad_a = rip_a.rg - vec2(0.5);
			vec2 grad_b_rot = rip_b.rg - vec2(0.5);
			vec2 grad_b = vec2(
				grad_b_rot.x * 0.7986 + grad_b_rot.y * 0.6018,
				-grad_b_rot.x * 0.6018 + grad_b_rot.y * 0.7986
			);
			n_xz = (grad_a * 0.60 + grad_b * 0.45) * (normal_strength * n_boost * detail_fade);
			rip_h = rip_a.b * 0.55 + rip_b.b * 0.45;
		} else {
			n_xz = (rip_a.rg - vec2(0.5)) * (normal_strength * 0.85 * detail_fade);
			rip_h = rip_a.b;
		}
		n_xz += grad_m * (normal_strength * 0.42 * macro_fade);
		rip_h = rip_h * 0.80 + rip_m.b * 0.20;
		world_normal = normalize(vec3(n_xz.x, 1.0, n_xz.y));

		float macro_patch = smoothstep(0.18, 0.84, rip_m.b);
		vec3 macro_col = mix(deep_color * 0.86, mix(water_color, vec3(0.08, 0.78, 0.76), 0.34), macro_patch);
		base_water = mix(base_water, macro_col, 0.34 * macro_fade);

		float caustic_mix = quality_level >= 2.5 ? 0.28 : 0.16;
		float crest_mix = quality_level >= 2.5 ? 0.26 : 0.18;
		float subsurface = smoothstep(0.45, 0.85, rip_h) * detail_fade;
		float caustic = smoothstep(0.56, 0.92, rip_h) * detail_fade;
		float crest = smoothstep(0.76, 0.97, rip_h) * detail_fade;
		base_water = mix(base_water, mix(water_color, vec3(0.08, 0.78, 0.76), 0.35), subsurface * 0.22);
		base_water = mix(base_water, water_color * 1.22, caustic * caustic_mix);
		base_water = mix(base_water, foam_color, crest * crest_mix);
	}

	if (splash_enabled > 0.5) {
		float d_splash = length(p - splash_center.xz);
		float safe_rad = max(splash_radius, 1.0);
		float zone_t = 1.0 - smoothstep(0.0, safe_rad * 1.38, d_splash);
		if (zone_t > 0.001) {
			float ring_band = smoothstep(0.32, 0.94, sin(d_splash * 0.92 - visual_time * 2.5) * 0.5 + 0.5) * zone_t * 0.32;
			float inner_glow = (1.0 - smoothstep(0.0, safe_rad * 0.85, d_splash)) * 0.26;
			vec3 froth_col = mix(vec3(0.18, 0.86, 0.92), foam_color, 0.45);
			base_water = mix(base_water, froth_col, clamp(zone_t * 0.20 + inner_glow + ring_band, 0.0, 0.82));
		}
	}

	vec3 V = safe_normalize(cam_pos - v_world_pos, vec3(0.0, 1.0, 0.0));
	float f1 = 1.0 - clamp(dot(world_normal, V), 0.0, 1.0);
	float fresnel = f1 * f1 * f1;
	float sky_mix = fresnel * clamp(0.14 + reflect_strength * 0.28, 0.12, 0.50);
	float horizon_fade = smoothstep(360.0, 1060.0, dist_cam);
	vec3 water_col = mix(base_water, sky_reflect_color, max(sky_mix, horizon_fade));

	vec3 L = safe_normalize(sun_dir, vec3(0.0, 1.0, 0.0));
	vec3 H = safe_normalize(L + V, vec3(0.0, 1.0, 0.0));
	float ndoth = clamp(dot(world_normal, H), 0.0, 1.0);
	float s2 = ndoth * ndoth;
	float s4 = s2 * s2;
	float s8 = s4 * s4;
	float s16 = s8 * s8;
	float s32 = s16 * s16;
	float s64 = s32 * s32;
	float ultra_glint = quality_level >= 2.5 ? 1.55 : 1.05;
	// Crisp sun-path/moon-path glitter column across wave crests + warm shimmer ribbon.
	float sparkle = (s64 * 0.95 * ultra_glint + s16 * 0.22 + s8 * 0.06) * (0.14 + reflect_strength * 0.36) * spec_boost * (1.0 - horizon_fade);

	ALBEDO = water_col + sun_glint_color * sparkle;
}
