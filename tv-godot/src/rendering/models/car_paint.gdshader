shader_type spatial;
render_mode cull_back, depth_draw_opaque, unshaded;

// Unified single-pass diecast car shader (paint + accent + dark trim + chrome +
// tinted glass + emissive headlights/taillights + optional sunroof in ONE draw call per chassis).
//
// Per-instance MultiMesh inputs:
//   COLOR.rgb           = linear base paint color
//   COLOR.a             = dynamic brake intensity (0.0 = cruise, 1.0 = braking)
//   INSTANCE_CUSTOM.rgb = linear accent color
//   INSTANCE_CUSTOM.a   = (livery_index + (has_sunroof ? 8 : 0) + tint_bucket * 16) / 256.0
//
// Per-vertex mesh UV2 contract:
//   UV2.x = material id (0=paint, 1=accent, 2=dark_trim, 3=chrome, 4=glass, 5=headlight, 6=taillight)
//   UV2.y = 1.0 for optional sunroof vertices (collapsed when has_sunroof == 0), 0.0 otherwise

uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 sun_color : source_color = vec3(1.0, 0.969, 0.902);
uniform vec3 sky_color : source_color = vec3(0.62, 0.82, 0.98);
uniform vec3 ground_color : source_color = vec3(0.18, 0.34, 0.48);
uniform float sun_energy = 1.0;
uniform float ambient_energy = 0.65;
uniform float clearcoat_strength = 0.85;
uniform float metallic_strength = 0.25;
uniform float roughness_val = 0.26;
uniform float headlight_energy = 1.25;
uniform float taillight_energy = 1.20;
uniform float is_dim_mode = 0.0;
uniform float visual_time = 0.0;
uniform float use_exact_window_tint = 0.0;
uniform vec3 exact_window_tint : source_color = vec3(0.014, 0.036, 0.085);
uniform float ultra_polish = 0.0;
uniform float use_baked_albedo = 0.0;
uniform float use_baked_strobe = 0.0;
uniform float siren_lights_enabled = 1.0;
uniform float siren_peak_energy = 2.2;
uniform float siren_dim_energy = 0.35;

uniform sampler2D matcap_tex : filter_linear, repeat_disable;
uniform sampler2D livery_mask_atlas : filter_linear_mipmap, repeat_disable;
uniform sampler2D livery_color_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D baked_albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D baked_strobe_tex : filter_linear_mipmap, repeat_disable;

// Pack custom varyings into 3 vec4s (reusing built-in COLOR for paint_col/brake_factor)
// so total active varyings stay well below WebGL2/GLES3 MAX_VARYING_VECTORS (15).
varying vec4 v_world_pos_y;
varying vec4 v_world_normal_mat;
varying vec4 v_accent_flags;

vec3 safe_norm(vec3 v, vec3 fb) {
	float l = length(v);
	return l > 0.0001 ? v / l : fb;
}

vec3 lookup_tint_lut(int idx) {
	// Linearized 8-color window tint LUT (WebGL2/GLES3 safe without const array indexing).
	if (idx == 1) return vec3(0.004, 0.044, 0.184); // Cobalt #0C3B78
	if (idx == 2) return vec3(0.112, 0.007, 0.018); // Crimson #5E1324
	if (idx == 3) return vec3(0.004, 0.078, 0.056); // Emerald #0D4F43
	if (idx == 4) return vec3(0.201, 0.068, 0.004); // Amber #7C4A0B
	if (idx == 5) return vec3(0.044, 0.012, 0.156); // Violet #3B1C6E
	if (idx == 6) return vec3(0.392, 0.546, 0.716); // Clear Ice #A8C4DC
	if (idx == 7) return vec3(0.018, 0.022, 0.033); // Smoke #242933
	return vec3(0.005, 0.011, 0.027);               // Midnight #0F1B2E
}

vec3 eval_studio_env(vec3 lut, float ao, float gloss_boost) {
	vec3 sky_env = mix(ground_color, sky_color, lut.b);
	vec3 softbox = (sky_color * 0.45 + sun_color * 0.55) * (lut.r * 0.55 + lut.g * (0.65 + gloss_boost * 0.55));
	return (sky_env * (0.45 + ambient_energy * 0.45) + softbox * (0.55 + sun_energy * 0.45)) * ao;
}

void vertex() {
	float pf = floor(clamp(INSTANCE_CUSTOM.a, 0.0, 1.0) * 256.0 + 0.5);
	float tint_f = clamp(floor(pf * 0.0625), 0.0, 7.0);
	float rem = pf - tint_f * 16.0;
	float has_sunroof = rem >= 7.5 ? 1.0 : 0.0;
	float lid = rem - has_sunroof * 8.0;

	// Collapse optional sunroof triangles to a degenerate interior point when disabled.
	vec3 pos = VERTEX;
	if (UV2.y > 0.5 && has_sunroof < 0.5) {
		pos = vec3(0.0, 0.25, 0.0);
		VERTEX = pos;
	}

	vec3 world_pos = (MODEL_MATRIX * vec4(pos, 1.0)).xyz;
	vec3 world_nrm = safe_norm((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
	v_world_pos_y = vec4(world_pos, pos.y);
	v_world_normal_mat = vec4(world_nrm, UV2.x);
	v_accent_flags = vec4(INSTANCE_CUSTOM.rgb, lid + tint_f * 8.0);
}

void fragment() {
	vec3 world_pos = v_world_pos_y.xyz;
	float local_y = v_world_pos_y.w;
	vec3 N = safe_norm(v_world_normal_mat.xyz, vec3(0.0, 1.0, 0.0));
	vec3 V = safe_norm(CAMERA_POSITION_WORLD - world_pos, vec3(0.0, 1.0, 0.0));

	float packed_lt = clamp(floor(v_accent_flags.w + 0.5), 0.0, 63.0);
	float tidx_f = floor(packed_lt * 0.125);
	float lid_f = clamp(packed_lt - tidx_f * 8.0, 0.0, 6.0);

	// Sample matcap and livery atlases in uniform control flow (outside divergent mid branches)
	// for strict ANGLE D3D11/Metal HLSL/MSL compliance.
	vec3 R = reflect(-V, N);
	vec3 vR = (VIEW_MATRIX * vec4(R, 0.0)).xyz;
	vec2 env_uv = vec2(
		clamp(vR.x * 0.46 + 0.5, 0.02, 0.98),
		clamp(0.5 - R.y * 0.46, 0.02, 0.98)
	);
	vec3 matcap_lut = texture(matcap_tex, env_uv).rgb;

	float tile_u = (lid_f + mix(0.033203125, 0.966796875, clamp(UV.x, 0.0, 1.0))) * 0.125;
	float tile_v = mix(0.033203125, 0.966796875, clamp(UV.y, 0.0, 1.0));
	vec2 atlas_uv = vec2(tile_u, tile_v);
	vec3 l_mask = texture(livery_mask_atlas, atlas_uv).rgb;
	vec3 l_fixed = texture(livery_color_atlas, atlas_uv).rgb;
	vec3 baked_col = texture(baked_albedo_tex, UV).rgb;
	vec3 strobe_raw = texture(baked_strobe_tex, UV).rgb;

	int mid = int(floor(v_world_normal_mat.w + 0.5));
	float strobe_l = max(strobe_raw.r * use_baked_strobe, mid == 7 ? 1.0 : 0.0);
	float strobe_r = max(strobe_raw.g * use_baked_strobe, mid == 8 ? 1.0 : 0.0);
	float strobe_w = clamp(max(strobe_l, strobe_r), 0.0, 1.0);

	// Fast path for emissive headlights (5) and taillights (6).
	if (mid == 5) {
		float pulse = 1.0 + sin(visual_time * 3.0) * 0.06;
		vec3 hl_col = mix(vec3(1.0, 0.96, 0.82), baked_col, use_baked_albedo * 0.35);
		ALBEDO = hl_col * (headlight_energy * pulse);
	} else if (mid == 6) {
		float brake_v = clamp(COLOR.a, 0.0, 1.0);
		float base_lum = mix(0.88, 1.12, is_dim_mode);
		float brake_boost = mix(0.92, 2.35, brake_v);
		vec3 tl_col = mix(vec3(1.0, 0.07, 0.11), vec3(1.0, 0.20, 0.07), brake_v * 0.38);
		ALBEDO = mix(tl_col, baked_col, use_baked_albedo * 0.30) * (taillight_energy * base_lum * brake_boost);
	} else {
		vec3 L = safe_norm(sun_dir, vec3(0.498, 0.769, 0.395));
		vec3 H = safe_norm(L + V, vec3(0.0, 1.0, 0.0));
		vec3 accent_col = v_accent_flags.rgb;

		float ao = mix(0.72, 1.0, smoothstep(0.11, 0.34, local_y));
		float hemi = N.y * 0.5 + 0.5;
		vec3 amb = mix(ground_color, sky_color, hemi) * ambient_energy;
		float ndotl = clamp(dot(N, L) * 0.82 + 0.18, 0.0, 1.0);
		float ndoth = clamp(dot(N, H), 0.0, 1.0);
		float ndotv = clamp(dot(N, V), 0.0, 1.0);
		float f1 = 1.0 - ndotv;
		float fresnel = f1 * f1 * f1;

		float s2 = ndoth * ndoth;
		float s4 = s2 * s2;
		float s16 = s4 * s4 * s4 * s4;
		float s48 = s16 * s16 * s16;

		if (mid == 2) {
			// Matte/satin dark trim (splitters, B-pillars, grilles, bumpers).
			vec3 base_col = mix(vec3(0.016, 0.020, 0.032), baked_col, use_baked_albedo);
			vec3 diff = base_col * (amb + sun_color * ndotl * sun_energy) * ao;
			vec3 env = eval_studio_env(matcap_lut, ao, 0.0);
			vec3 spec = sun_color * (s4 * 0.09 * sun_energy) + env * (0.06 + fresnel * 0.10);
			ALBEDO = diff + spec;
		} else if (mid == 3) {
			// Polished chrome hardware (exhausts, underbody, bumpers, blowers, ladders).
			vec3 chrome_tint = mix(vec3(0.84, 0.88, 0.94), baked_col, use_baked_albedo * 0.5);
			vec3 env = eval_studio_env(matcap_lut, ao, 1.0);
			vec3 diff = chrome_tint * (amb * 0.38 + sun_color * ndotl * sun_energy * 0.28) * ao;
			vec3 refl = chrome_tint * env * (0.58 + fresnel * 0.38);
			vec3 spec = sun_color * (s16 * 0.42 + s48 * 0.85) * sun_energy;
			ALBEDO = diff + refl + spec;
		} else if (mid == 4) {
			// Deep tinted polycarbonate cabin & sunroof glass with crisp studio glint.
			vec3 lut_tint = lookup_tint_lut(int(tidx_f));
			vec3 glass_tint = mix(mix(lut_tint, exact_window_tint, clamp(use_exact_window_tint, 0.0, 1.0)), baked_col, use_baked_albedo);
			vec3 env = eval_studio_env(matcap_lut, 0.92, 0.85);
			vec3 diff = glass_tint * (amb + sun_color * ndotl * sun_energy * 0.65);
			vec3 refl = env * (0.20 + fresnel * 0.62);
			vec3 spec = sun_color * (s48 * 1.05 * sun_energy);
			ALBEDO = diff + refl + spec;
		} else {
			// Glossy clearcoat diecast paint (0 = livery paint, 1 = solid accent hardware).
			vec3 base_col = accent_col;
			float decal_gloss = 1.0;
			if (mid == 0) {
				if (use_baked_albedo > 0.5) {
					base_col = baked_col;
					decal_gloss = 1.0;
				} else {
					base_col = mix(COLOR.rgb, accent_col, l_mask.r);
					base_col = mix(base_col, l_fixed, l_mask.g);
					decal_gloss = mix(1.0, 0.82, clamp(l_mask.b, 0.0, 1.0));
				}
			}

			float gloss = clamp(1.0 - roughness_val, 0.2, 0.95) * decal_gloss;
			vec3 env = eval_studio_env(matcap_lut, ao, clearcoat_strength * decal_gloss);
			vec3 diff = base_col * (amb + sun_color * ndotl * sun_energy) * ao;
			float side_bounce = clamp(0.45 - N.y * 0.55, 0.0, 1.0) * smoothstep(0.05, 0.34, local_y);
			vec3 warm_bounce = mix(ground_color, vec3(0.96, 0.62, 0.38), 0.35 * (1.0 - is_dim_mode * 0.65));
			vec3 bounce_fill = base_col * warm_bounce * (side_bounce * 0.18 * ambient_energy * ao);

			float coat_boost = mix(1.0, 1.28, clamp(ultra_polish, 0.0, 1.0));
			float fres_boost = mix(1.0, 1.22, clamp(ultra_polish, 0.0, 1.0));
			vec3 metal_tint = mix(vec3(1.0), base_col * 1.18, clamp(metallic_strength, 0.0, 0.85));
			vec3 broad_spec = metal_tint * sun_color * (s4 * (0.16 + 0.22 * gloss) * sun_energy);
			vec3 coat_spec = sun_color * (s48 * (0.42 + 0.68 * clearcoat_strength * decal_gloss) * coat_boost * sun_energy);
			vec3 env_refl = mix(metal_tint, vec3(1.0), 0.55) * env * ((0.10 + 0.14 * metallic_strength) + fresnel * fres_boost * (0.22 + 0.30 * clearcoat_strength * decal_gloss));

			// Subtle Spectraflame micro-flake glint on metallic glossy finishes.
			float flake_mask = clamp(metallic_strength, 0.0, 1.0) * clamp(clearcoat_strength, 0.0, 1.0) * decal_gloss * clamp(1.0 - roughness_val * 1.1, 0.0, 1.0);
			vec3 fp = floor(world_pos * 180.0 + V * 2.5);
			float f_raw = fract(sin(dot(fp, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
			vec3 flake_glint = mix(base_col, vec3(1.0), 0.5) * (smoothstep(0.90, 0.995, f_raw) * flake_mask * 0.10 * sun_energy);

			ALBEDO = diff + bounce_fill + broad_spec + coat_spec + env_refl + flake_glint;
		}
	}

	if (strobe_w > 0.02) {
		float s_phase = (use_baked_albedo > 0.5 || mid >= 7) ? v_accent_flags.r * 6.2831853 : 0.0;
		float s_car_on = use_baked_albedo > 0.5 ? step(0.5, v_accent_flags.g) : 1.0;
		float s_dbl = use_baked_albedo > 0.5 ? step(0.5, v_accent_flags.b) : 0.0;
		float s_active = siren_lights_enabled * s_car_on;
		float p_l = 0.0;
		float p_r = 0.0;
		if (s_dbl > 0.5) {
			float p = smoothstep(0.02, 0.32, sin(visual_time * 16.0 + s_phase));
			p_l = p;
			p_r = p;
		} else {
			float s = sin(visual_time * 18.0 + s_phase);
			p_l = smoothstep(-0.08, 0.22, s);
			p_r = smoothstep(-0.08, 0.22, -s);
		}
		float e_l = s_active > 0.5 ? mix(siren_dim_energy, siren_peak_energy, p_l) : 0.14;
		float e_r = s_active > 0.5 ? mix(siren_dim_energy, siren_peak_energy, p_r) : 0.14;
		vec3 col_l = vec3(1.0, 0.014, 0.040);
		vec3 col_r = vec3(0.013, 0.200, 1.0);
		float sum_lr = max(0.001, strobe_l + strobe_r);
		vec3 lens_col = (col_l * strobe_l + col_r * strobe_r) / sum_lr;
		float lens_energy = (e_l * strobe_l + e_r * strobe_r) / sum_lr;
		ALBEDO = mix(ALBEDO, lens_col * (0.22 + lens_energy), strobe_w);
	}
}
