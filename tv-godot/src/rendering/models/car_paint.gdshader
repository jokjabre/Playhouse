shader_type spatial;
render_mode cull_back, depth_draw_opaque, unshaded;

// Lightweight stylized diecast car paint shader with MatCap-style dual-lobe clearcoat,
// Fresnel sky reflection, baked vertical underbody AO, and GPU vector-sharp liveries.
// Drives all cars of the same chassis in ONE MultiMesh draw call via:
//   COLOR.rgb           = linear base paint color
//   INSTANCE_CUSTOM.rgb = linear accent color
//   INSTANCE_CUSTOM.a   = livery_index / 16.0 (0..6)

uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 sun_color : source_color = vec3(1.0, 0.969, 0.902);
uniform vec3 sky_color : source_color = vec3(0.62, 0.82, 0.98);
uniform vec3 ground_color : source_color = vec3(0.18, 0.34, 0.48);
uniform float sun_energy = 1.0;
uniform float ambient_energy = 0.65;
uniform float clearcoat_strength = 0.85;
uniform float metallic_strength = 0.25;
uniform float roughness_val = 0.26;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_local_y;
varying vec3 v_paint_col;
varying vec3 v_accent_col;
varying float v_livery_id;

vec3 safe_norm(vec3 v, vec3 fb) {
	float l = length(v);
	return l > 0.0001 ? v / l : fb;
}

vec3 compute_livery_color(vec2 uv, vec3 paint, vec3 accent, int lid) {
	// Bottom UV band (v > 0.92) is reserved for accent hardware (wings, scoops, fins).
	if (uv.y > 0.92) {
		return accent;
	}
	float u = uv.x;
	float v = clamp(uv.y / 0.895, 0.0, 1.0);
	vec3 col = paint;

	if (lid == 1) {
		// rally-stripes: twin centered accent stripes with dark pinstripe borders
		float dx = abs(u - 0.5);
		if (dx > 0.020 && dx < 0.080) {
			col = accent;
		} else if (dx >= 0.080 && dx < 0.094) {
			col = mix(paint, vec3(0.015, 0.025, 0.05), 0.55);
		}
	} else if (lid == 2) {
		// flames: smooth front-hood flame tongues fading hot yellow -> accent -> orange
		float dx_c = abs(u - 0.5) * 2.0;
		float tongue = 0.24 + 0.40 * (1.0 - dx_c) + 0.13 * sin(u * 21.991) + 0.07 * cos(u * 40.841);
		if (v <= tongue * 0.86) {
			vec3 tip = vec3(1.0, 0.92, 0.34);
			vec3 tail = vec3(0.82, 0.12, 0.015);
			col = v < 0.36 ? mix(tip, accent, v / 0.36) : mix(accent, tail, clamp((v - 0.36) / 0.50, 0.0, 1.0));
		}
	} else if (lid == 3) {
		// checkered: mid-body racing checkered band + crisp center white stripe
		if (v >= 0.40 && v <= 0.59) {
			float cx = floor(u * 20.0);
			float cy = floor((v - 0.40) * 18.0);
			float parity = mod(cx + cy, 2.0);
			col = parity < 0.5 ? vec3(0.012, 0.020, 0.045) : accent;
		}
		if (abs(u - 0.5) < 0.024) {
			col = vec3(0.95);
		}
	} else if (lid == 4) {
		// police: doors & roof accent panels, gold pinstripes, blue side badges
		if (v >= 0.28 && v <= 0.70) {
			col = accent;
		} else if ((v >= 0.26 && v < 0.28) || (v > 0.70 && v <= 0.72)) {
			col = vec3(0.012, 0.020, 0.042);
		}
		float dx = abs(u - 0.5);
		if (dx < 0.040) {
			col = accent;
		} else if (dx < 0.054) {
			col = vec3(0.92, 0.62, 0.02);
		}
		if (v >= 0.35 && v <= 0.63 && (u < 0.20 || u > 0.80)) {
			col = vec3(0.025, 0.11, 0.68);
		}
	} else if (lid == 5) {
		// fire-rescue: crisp white mid stripe, accent trim, rear diagonal hazard chevrons & hood emblem
		if (v >= 0.41 && v <= 0.57) {
			col = vec3(0.95);
		} else if ((v >= 0.37 && v < 0.41) || (v > 0.57 && v <= 0.61)) {
			col = accent;
		}
		if (v >= 0.66 && v <= 0.96) {
			float ch = fract((u * 9.0) + (v - 0.66) * 5.0);
			if (ch < 0.46) {
				col = accent;
			}
		}
		vec2 d_badge = vec2(u - 0.5, (v - 0.23) * 0.9);
		float r2 = dot(d_badge, d_badge);
		if (r2 < 0.0068) {
			col = r2 < 0.0022 ? vec3(0.55, 0.02, 0.02) : vec3(0.96, 0.68, 0.04);
		}
	} else if (lid == 6) {
		// ambulance: accent & safety-orange side belt + crisp roof/side medical crosses
		if (v >= 0.38 && v <= 0.59) {
			col = accent;
		} else if ((v >= 0.34 && v < 0.38) || (v > 0.59 && v <= 0.63)) {
			col = vec3(0.92, 0.18, 0.02);
		}
		float dx = abs(u - 0.5);
		float dy = abs(v - 0.48);
		if (dx < 0.14 && dy < 0.14) {
			col = vec3(0.96);
			if ((dx < 0.036 && dy < 0.105) || (dx < 0.105 && dy < 0.036)) {
				col = vec3(0.76, 0.025, 0.025);
			}
		}
		if ((u < 0.14 || u > 0.86) && dy < 0.065) {
			float sx = abs((u < 0.5 ? u : 1.0 - u) - 0.085);
			if ((sx < 0.018 && dy < 0.055) || (sx < 0.048 && dy < 0.020)) {
				col = vec3(0.96);
			}
		}
	}

	return col;
}

void vertex() {
	v_local_y = VERTEX.y;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_paint_col = COLOR.rgb;
	v_accent_col = INSTANCE_CUSTOM.rgb;
	v_livery_id = INSTANCE_CUSTOM.a * 16.0;
}

void fragment() {
	vec3 N = safe_norm(v_world_normal, vec3(0.0, 1.0, 0.0));
	vec3 V = safe_norm(CAMERA_POSITION_WORLD - v_world_pos, vec3(0.0, 1.0, 0.0));
	vec3 L = safe_norm(sun_dir, vec3(0.498, 0.769, 0.395));
	vec3 H = safe_norm(L + V, vec3(0.0, 1.0, 0.0));

	int lid = int(floor(v_livery_id + 0.5));
	vec3 base_col = compute_livery_color(UV, v_paint_col, v_accent_col, lid);

	// Subtle baked vertical underbody / rocker AO (free depth without shadow maps).
	float ao = mix(0.72, 1.0, smoothstep(0.11, 0.34, v_local_y));

	// Hemisphere ambient + crisp wrapped sun diffuse.
	float hemi = N.y * 0.5 + 0.5;
	vec3 amb = mix(ground_color, sky_color, hemi) * ambient_energy;
	float ndotl = clamp(dot(N, L) * 0.82 + 0.18, 0.0, 1.0);
	vec3 diffuse = base_col * (amb + sun_color * ndotl * sun_energy) * ao;

	// MatCap-style dual-lobe diecast clearcoat specular + Fresnel sky rim highlight.
	float ndoth = clamp(dot(N, H), 0.0, 1.0);
	float s2 = ndoth * ndoth;
	float s4 = s2 * s2;
	float s8 = s4 * s4;
	float s16 = s8 * s8;
	float s64 = s16 * s16 * s16 * s16;

	float gloss = clamp(1.0 - roughness_val, 0.2, 0.95);
	vec3 metal_tint = mix(vec3(1.0), base_col * 1.15, clamp(metallic_strength, 0.0, 0.85));
	vec3 broad_spec = metal_tint * sun_color * (s8 * (0.22 + 0.28 * gloss) * sun_energy);
	vec3 coat_spec = sun_color * (s64 * (0.45 + 0.65 * clearcoat_strength) * sun_energy);

	float ndotv = clamp(dot(N, V), 0.0, 1.0);
	float f1 = 1.0 - ndotv;
	float fresnel = f1 * f1 * f1;
	vec3 sky_refl = mix(ground_color, sky_color, clamp(reflect(-V, N).y * 0.65 + 0.45, 0.0, 1.0));
	vec3 rim_refl = sky_refl * (fresnel * (0.18 + 0.26 * clearcoat_strength) * ao);

	ALBEDO = diffuse + broad_spec + coat_spec + rim_refl;
}
