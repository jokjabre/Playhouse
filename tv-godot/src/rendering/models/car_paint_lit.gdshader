shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Unified single-pass PBR diecast car shader (paint + Spectraflame micro-flake + accent +
// dark trim + chrome + tinted glass + emissive headlights/taillights + optional sunroof
// in ONE draw call per chassis). Receives real directional shadows & Sky/Probe IBL.
//
// Same uniform interface & MultiMesh attribute contract as car_paint.gdshader so
// CarMaterials.set_pbr_car_mode(...) swaps cleanly without rebinding uniforms.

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

// Keep custom varyings tight (2 vec4s + built-in COLOR) for WebGL2/GLES3 safety.
varying vec4 v_local_pos_mat;
varying vec4 v_accent_flags;

vec3 lookup_tint_lut(int idx) {
	if (idx == 1) return vec3(0.004, 0.044, 0.184); // Cobalt
	if (idx == 2) return vec3(0.112, 0.007, 0.018); // Crimson
	if (idx == 3) return vec3(0.004, 0.078, 0.056); // Emerald
	if (idx == 4) return vec3(0.201, 0.068, 0.004); // Amber
	if (idx == 5) return vec3(0.044, 0.012, 0.156); // Violet
	if (idx == 6) return vec3(0.392, 0.546, 0.716); // Clear Ice
	if (idx == 7) return vec3(0.018, 0.022, 0.033); // Smoke
	return vec3(0.005, 0.011, 0.027);               // Midnight
}

float flake_hash(vec3 p) {
	vec3 q = fract(p * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	float pf = floor(clamp(INSTANCE_CUSTOM.a, 0.0, 1.0) * 256.0 + 0.5);
	float tint_f = clamp(floor(pf * 0.0625), 0.0, 7.0);
	float rem = pf - tint_f * 16.0;
	float has_sunroof = rem >= 7.5 ? 1.0 : 0.0;
	float lid = rem - has_sunroof * 8.0;

	vec3 pos = VERTEX;
	if (UV2.y > 0.5 && has_sunroof < 0.5) {
		pos = vec3(0.0, 0.25, 0.0);
		VERTEX = pos;
	}

	v_local_pos_mat = vec4(pos, UV2.x);
	v_accent_flags = vec4(INSTANCE_CUSTOM.rgb, lid + tint_f * 8.0);
}

void fragment() {
	vec3 local_pos = v_local_pos_mat.xyz;
	float local_y = local_pos.y;
	float packed_lt = clamp(floor(v_accent_flags.w + 0.5), 0.0, 63.0);
	float tidx_f = floor(packed_lt * 0.125);
	float lid_f = clamp(packed_lt - tidx_f * 8.0, 0.0, 6.0);

	// Sample livery atlases in uniform control flow for ANGLE D3D11/Metal HLSL/MSL safety.
	// 256px tile with 8px gutter: (8 + 0.5)/256 = 0.033203125, (256 - 8 - 0.5)/256 = 0.966796875.
	float tile_u = (lid_f + mix(0.033203125, 0.966796875, clamp(UV.x, 0.0, 1.0))) * 0.125;
	float tile_v = mix(0.033203125, 0.966796875, clamp(UV.y, 0.0, 1.0));
	vec2 atlas_uv = vec2(tile_u, tile_v);
	vec3 l_mask = texture(livery_mask_atlas, atlas_uv).rgb;
	vec3 l_fixed = texture(livery_color_atlas, atlas_uv).rgb;
	vec3 baked_col = texture(baked_albedo_tex, UV).rgb;
	vec3 strobe_raw = texture(baked_strobe_tex, UV).rgb;

	int mid = int(floor(v_local_pos_mat.w + 0.5));
	float strobe_l = max(strobe_raw.r * use_baked_strobe, mid == 7 ? 1.0 : 0.0);
	float strobe_r = max(strobe_raw.g * use_baked_strobe, mid == 8 ? 1.0 : 0.0);
	float strobe_w = clamp(max(strobe_l, strobe_r), 0.0, 1.0);
	float ao = mix(0.76, 1.0, smoothstep(0.10, 0.34, local_y));

	vec3 n_view = normalize(NORMAL);
	vec3 v_view = normalize(VIEW);
	float f1 = 1.0 - clamp(dot(n_view, v_view), 0.0, 1.0);
	float rim_fres = f1 * f1 * f1;
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(n_view, 0.0)).xyz);
	float side_bounce = clamp(0.45 - world_n.y * 0.55, 0.0, 1.0) * smoothstep(0.05, 0.34, local_y);
	vec3 warm_track_bounce = mix(ground_color, vec3(0.96, 0.62, 0.38), 0.38 * (1.0 - is_dim_mode * 0.65));
	float fill_scale = clamp(ambient_energy * 0.22, 0.04, 0.28) * ao;

	if (mid == 5) {
		float pulse = 1.0 + sin(visual_time * 3.0) * 0.06;
		vec3 hl_col = vec3(1.0, 0.96, 0.84);
		ALBEDO = mix(vec3(1.0, 0.97, 0.88), baked_col, use_baked_albedo * 0.35);
		ROUGHNESS = 0.12;
		METALLIC = 0.0;
		CLEARCOAT = 0.5;
		CLEARCOAT_ROUGHNESS = 0.08;
		EMISSION = hl_col * (headlight_energy * pulse);
	} else if (mid == 6) {
		float brake_v = clamp(COLOR.a, 0.0, 1.0);
		float base_lum = mix(0.86, 1.12, is_dim_mode);
		float brake_boost = mix(0.92, 2.75, brake_v);
		vec3 tl_col = mix(vec3(0.95, 0.05, 0.08), vec3(1.0, 0.18, 0.06), brake_v * 0.45);
		ALBEDO = mix(tl_col * 0.7, baked_col, use_baked_albedo * 0.45);
		ROUGHNESS = 0.14;
		METALLIC = 0.0;
		CLEARCOAT = 0.6;
		CLEARCOAT_ROUGHNESS = 0.08;
		EMISSION = tl_col * (taillight_energy * base_lum * brake_boost);
	} else if (mid == 2) {
		// Satin dark trim (splitters, diffusers, B-pillars, grilles, bullbars).
		ALBEDO = mix(vec3(0.028, 0.033, 0.046), baked_col, use_baked_albedo);
		METALLIC = 0.12;
		ROUGHNESS = 0.56;
		SPECULAR = 0.35;
		CLEARCOAT = 0.0;
		AO = ao;
		EMISSION = (sky_color * rim_fres * 0.10 + warm_track_bounce * side_bounce * 0.08) * fill_scale;
	} else if (mid == 3) {
		// Polished chrome hardware (exhausts, bumpers, twin-mill blowers, ladders, searchlights).
		ALBEDO = mix(vec3(0.88, 0.91, 0.96), baked_col, use_baked_albedo * 0.5);
		METALLIC = 0.96;
		ROUGHNESS = 0.11;
		SPECULAR = 0.85;
		CLEARCOAT = 0.35;
		CLEARCOAT_ROUGHNESS = 0.05;
		AO = ao;
		EMISSION = (sky_color * (0.14 + rim_fres * 0.36) + warm_track_bounce * side_bounce * 0.22) * fill_scale;
	} else if (mid == 4) {
		// Deep tinted polycarbonate cabin & sunroof glass with sharp Fresnel sky reflection.
		vec3 lut_tint = lookup_tint_lut(int(tidx_f));
		vec3 glass_tint = mix(lut_tint, exact_window_tint, clamp(use_exact_window_tint, 0.0, 1.0));
		ALBEDO = mix(glass_tint * 0.65, baked_col, use_baked_albedo);
		METALLIC = 0.08;
		ROUGHNESS = mix(0.05, 0.06, use_baked_albedo);
		SPECULAR = 0.95;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.03;
		AO = 0.95;
	} else {
		// Spectraflame / metallic micro-flake clearcoat paint (0 = livery paint, 1 = accent).
		vec3 accent_col = v_accent_flags.rgb;
		vec3 base_col = accent_col;
		float decal_gloss = 1.0;
		float decal_satin = 0.0;
		if (mid == 0) {
			if (use_baked_albedo > 0.5) {
				base_col = baked_col;
				decal_satin = 0.0;
				decal_gloss = 1.0;
			} else {
				base_col = mix(COLOR.rgb, accent_col, l_mask.r);
				base_col = mix(base_col, l_fixed, l_mask.g);
				decal_satin = clamp(l_mask.b, 0.0, 1.0);
				decal_gloss = mix(1.0, 0.82, decal_satin);
			}
		}

		// Local-space micro-flake sparkle gated by metallic + clearcoat + gloss (0 on matte finishes).
		float flake_mask = clamp(metallic_strength, 0.0, 1.0)
			* clamp(clearcoat_strength, 0.0, 1.0)
			* decal_gloss
			* clamp(1.0 - roughness_val * 1.1, 0.0, 1.0);
		vec3 view_shift = VIEW * 0.32;
		float f_raw = flake_hash(floor(local_pos * 380.0 + view_shift * 3.5));
		float flake = smoothstep(0.90, 0.995, f_raw) * flake_mask;

		float accent_scale = mid == 1 ? 0.85 : 1.0;
		ALBEDO = clamp(base_col * (1.0 + flake * 0.08), vec3(0.0), vec3(1.0));
		METALLIC = clamp(metallic_strength * accent_scale * (1.0 - decal_satin * 0.45), 0.0, 0.92);
		ROUGHNESS = clamp(roughness_val + decal_satin * 0.16 - flake * 0.05, 0.08, 0.95);
		SPECULAR = 0.55;
		CLEARCOAT = clamp(clearcoat_strength * accent_scale * decal_gloss * mix(1.0, 1.15, clamp(ultra_polish, 0.0, 1.0)), 0.0, 1.0);
		CLEARCOAT_ROUGHNESS = mix(0.06, 0.15, clamp(roughness_val, 0.0, 1.0));
		AO = ao;
		vec3 paint_fill = base_col * (warm_track_bounce * side_bounce * 0.42 + sky_color * 0.10) * fill_scale
			+ sky_color * (rim_fres * (0.12 + 0.14 * clearcoat_strength * decal_gloss) * fill_scale);
		EMISSION = paint_fill + mix(base_col, vec3(1.0), 0.45) * (flake * 0.10 * max(0.15, sun_energy * 0.45));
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
		ALBEDO = mix(ALBEDO, lens_col * 0.45, strobe_w);
		ROUGHNESS = mix(ROUGHNESS, 0.12, strobe_w);
		CLEARCOAT = mix(CLEARCOAT, 0.85, strobe_w);
		EMISSION = mix(EMISSION, lens_col * lens_energy, strobe_w);
	}
}
