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

uniform sampler2D matcap_tex : filter_linear, repeat_disable;
uniform sampler2D livery_mask_atlas : filter_linear_mipmap, repeat_disable;
uniform sampler2D livery_color_atlas : source_color, filter_linear_mipmap, repeat_disable;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_local_y;
varying vec3 v_paint_col;
varying vec3 v_accent_col;
varying float v_livery_id;
varying float v_tint_bucket;
varying float v_brake_factor;
varying float v_mat_id;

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

vec3 sample_studio_env(vec3 N, vec3 V, mat4 view_mat, float ao, float gloss_boost) {
	vec3 R = reflect(-V, N);
	vec3 vR = (view_mat * vec4(R, 0.0)).xyz;
	vec2 env_uv = vec2(
		clamp(vR.x * 0.46 + 0.5, 0.02, 0.98),
		clamp(0.5 - R.y * 0.46, 0.02, 0.98)
	);
	vec3 lut = texture(matcap_tex, env_uv).rgb;
	vec3 sky_env = mix(ground_color, sky_color, lut.b);
	vec3 softbox = (sky_color * 0.45 + sun_color * 0.55) * (lut.r * 0.55 + lut.g * (0.65 + gloss_boost * 0.55));
	return (sky_env * (0.45 + ambient_energy * 0.45) + softbox * (0.55 + sun_energy * 0.45)) * ao;
}

void vertex() {
	int packed_flags = int(floor(clamp(INSTANCE_CUSTOM.a, 0.0, 1.0) * 256.0 + 0.5));
	int tint_idx = clamp(packed_flags / 16, 0, 7);
	int rem = packed_flags - tint_idx * 16;
	float has_sunroof = rem >= 8 ? 1.0 : 0.0;
	int lid = rem - (rem >= 8 ? 8 : 0);

	// Collapse optional sunroof triangles to a degenerate interior point when disabled.
	vec3 pos = VERTEX;
	if (UV2.y > 0.5 && has_sunroof < 0.5) {
		pos = vec3(0.0, 0.25, 0.0);
		VERTEX = pos;
	}

	v_local_y = pos.y;
	v_world_pos = (MODEL_MATRIX * vec4(pos, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_paint_col = COLOR.rgb;
	v_brake_factor = COLOR.a;
	v_accent_col = INSTANCE_CUSTOM.rgb;
	v_livery_id = float(lid);
	v_tint_bucket = float(tint_idx);
	v_mat_id = UV2.x;
}

void fragment() {
	int mid = int(floor(v_mat_id + 0.5));

	// Fast path for emissive headlights (5) and taillights (6).
	if (mid == 5) {
		float pulse = 1.0 + sin(visual_time * 3.0) * 0.06;
		vec3 hl_col = vec3(1.0, 0.96, 0.82);
		ALBEDO = hl_col * (headlight_energy * pulse);
	} else if (mid == 6) {
		float base_lum = mix(0.74, 1.0, is_dim_mode);
		float brake_boost = mix(0.85, 1.55, clamp(v_brake_factor, 0.0, 1.0));
		vec3 tl_col = vec3(1.0, 0.07, 0.11);
		ALBEDO = tl_col * (taillight_energy * base_lum * brake_boost);
	} else {
		vec3 N = safe_norm(v_world_normal, vec3(0.0, 1.0, 0.0));
		vec3 V = safe_norm(CAMERA_POSITION_WORLD - v_world_pos, vec3(0.0, 1.0, 0.0));
		vec3 L = safe_norm(sun_dir, vec3(0.498, 0.769, 0.395));
		vec3 H = safe_norm(L + V, vec3(0.0, 1.0, 0.0));

		float ao = mix(0.72, 1.0, smoothstep(0.11, 0.34, v_local_y));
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
			vec3 base_col = vec3(0.016, 0.020, 0.032);
			vec3 diff = base_col * (amb + sun_color * ndotl * sun_energy) * ao;
			vec3 env = sample_studio_env(N, V, VIEW_MATRIX, ao, 0.0);
			vec3 spec = sun_color * (s4 * 0.09 * sun_energy) + env * (0.06 + fresnel * 0.10);
			ALBEDO = diff + spec;
		} else if (mid == 3) {
			// Polished chrome hardware (exhausts, underbody, bumpers, blowers, ladders).
			vec3 chrome_tint = vec3(0.84, 0.88, 0.94);
			vec3 env = sample_studio_env(N, V, VIEW_MATRIX, ao, 1.0);
			vec3 diff = chrome_tint * (amb * 0.38 + sun_color * ndotl * sun_energy * 0.28) * ao;
			vec3 refl = chrome_tint * env * (0.58 + fresnel * 0.38);
			vec3 spec = sun_color * (s16 * 0.42 + s48 * 0.85) * sun_energy;
			ALBEDO = diff + refl + spec;
		} else if (mid == 4) {
			// Deep tinted polycarbonate cabin & sunroof glass with crisp studio glint.
			int tidx = clamp(int(floor(v_tint_bucket + 0.5)), 0, 7);
			vec3 lut_tint = lookup_tint_lut(tidx);
			vec3 glass_tint = mix(lut_tint, exact_window_tint, clamp(use_exact_window_tint, 0.0, 1.0));
			vec3 env = sample_studio_env(N, V, VIEW_MATRIX, 0.92, 0.85);
			vec3 diff = glass_tint * (amb + sun_color * ndotl * sun_energy * 0.65);
			vec3 refl = env * (0.20 + fresnel * 0.62);
			vec3 spec = sun_color * (s48 * 1.05 * sun_energy);
			ALBEDO = diff + refl + spec;
		} else {
			// Glossy clearcoat diecast paint (0 = livery paint, 1 = solid accent hardware).
			vec3 base_col = v_accent_col;
			float decal_gloss = 1.0;
			if (mid == 0) {
				float lid = clamp(floor(v_livery_id + 0.5), 0.0, 6.0);
				float tile_u = (lid + mix(0.03515625, 0.96484375, clamp(UV.x, 0.0, 1.0))) * 0.125;
				float tile_v = mix(0.03515625, 0.96484375, clamp(UV.y, 0.0, 1.0));
				vec2 atlas_uv = vec2(tile_u, tile_v);
				vec3 l_mask = texture(livery_mask_atlas, atlas_uv).rgb;
				vec3 l_fixed = texture(livery_color_atlas, atlas_uv).rgb;
				base_col = mix(v_paint_col, v_accent_col, l_mask.r);
				base_col = mix(base_col, l_fixed, l_mask.g);
				decal_gloss = mix(1.0, 0.82, clamp(l_mask.b, 0.0, 1.0));
			}

			float gloss = clamp(1.0 - roughness_val, 0.2, 0.95) * decal_gloss;
			vec3 env = sample_studio_env(N, V, VIEW_MATRIX, ao, clearcoat_strength * decal_gloss);
			vec3 diff = base_col * (amb + sun_color * ndotl * sun_energy) * ao;

			float coat_boost = mix(1.0, 1.28, clamp(ultra_polish, 0.0, 1.0));
			float fres_boost = mix(1.0, 1.22, clamp(ultra_polish, 0.0, 1.0));
			vec3 metal_tint = mix(vec3(1.0), base_col * 1.18, clamp(metallic_strength, 0.0, 0.85));
			vec3 broad_spec = metal_tint * sun_color * (s4 * (0.16 + 0.22 * gloss) * sun_energy);
			vec3 coat_spec = sun_color * (s48 * (0.42 + 0.68 * clearcoat_strength * decal_gloss) * coat_boost * sun_energy);
			vec3 env_refl = mix(metal_tint, vec3(1.0), 0.55) * env * ((0.10 + 0.14 * metallic_strength) + fresnel * fres_boost * (0.22 + 0.30 * clearcoat_strength * decal_gloss));

			ALBEDO = diff + broad_spec + coat_spec + env_refl;
		}
	}
}
