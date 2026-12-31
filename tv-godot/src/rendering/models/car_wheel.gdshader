shader_type spatial;
render_mode cull_back, depth_draw_opaque, unshaded;

// Single-draw-call stylized wheel shader for all 4*N pack wheels.
//   COLOR.rgb         = linear rim base color
//   INSTANCE_CUSTOM.r = wheel style id / 8.0 (0=chrome-5spoke, 1=gold-mesh, 2=aero-disc, 3=redline, 4=toy-6spoke)
//   INSTANCE_CUSTOM.g = normalized wheel spin angle in [0..1] (mapped to [0..TAU])
//   INSTANCE_CUSTOM.b = side sign flag (0.0 = left +X, 1.0 = right -X flipped around Y)
//   UV.x < 0.5        = tire rubber (UV2 = local face disc coords on sidewall, len=0 on tread)
//   UV.x >= 0.5       = metallic rim face (UV2 = normalized [-1..1] radial rim coords)

uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 sun_color : source_color = vec3(1.0, 0.969, 0.902);
uniform vec3 sky_color : source_color = vec3(0.62, 0.82, 0.98);
uniform vec3 ground_color : source_color = vec3(0.18, 0.34, 0.48);
uniform float sun_energy = 1.0;
uniform float ambient_energy = 0.65;

uniform sampler2D matcap_tex : filter_linear, repeat_disable;
uniform float use_baked_wheel = 0.0;
uniform sampler2D baked_wheel_tex : source_color, filter_linear_mipmap, repeat_disable;

varying vec4 v_world_pos_style;
varying vec3 v_world_normal;

vec3 safe_norm(vec3 v, vec3 fb) {
	float l = length(v);
	return l > 0.0001 ? v / l : fb;
}

float fast_atan2(float y, float x) {
	float ax = abs(x);
	float ay = abs(y);
	float mx = max(ax, ay);
	if (mx < 0.0001) {
		return 0.0;
	}
	float a = min(ax, ay) / mx;
	float s = a * a;
	float r = ((-0.0464964749 * s + 0.15931422) * s - 0.327622764) * s * a + a;
	if (ay > ax) {
		r = 1.570796327 - r;
	}
	if (x < 0.0) {
		r = 3.141592654 - r;
	}
	return y < 0.0 ? -r : r;
}

void vertex() {
	float spin_sign = INSTANCE_CUSTOM.b > 0.5 ? -1.0 : 1.0;
	float spin_ang = INSTANCE_CUSTOM.g * 6.28318530718 * spin_sign;
	float sc = cos(spin_ang);
	float ss = sin(spin_ang);
	vec3 pos_local = vec3(
		VERTEX.x,
		VERTEX.y * sc - VERTEX.z * ss,
		VERTEX.y * ss + VERTEX.z * sc
	);
	vec3 nrm_local = vec3(
		NORMAL.x,
		NORMAL.y * sc - NORMAL.z * ss,
		NORMAL.y * ss + NORMAL.z * sc
	);
	vec3 world_pos = (MODEL_MATRIX * vec4(pos_local, 1.0)).xyz;
	v_world_pos_style = vec4(world_pos, INSTANCE_CUSTOM.r * 8.0);
	v_world_normal = safe_norm((MODEL_MATRIX * vec4(nrm_local, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
	VERTEX = pos_local;
	NORMAL = nrm_local;
}

void fragment() {
	vec3 N = safe_norm(v_world_normal, vec3(0.0, 1.0, 0.0));
	vec3 V = safe_norm(CAMERA_POSITION_WORLD - v_world_pos_style.xyz, vec3(0.0, 1.0, 0.0));
	vec3 L = safe_norm(sun_dir, vec3(0.498, 0.769, 0.395));
	vec3 H = safe_norm(L + V, vec3(0.0, 1.0, 0.0));

	vec3 baked_w_col = texture(baked_wheel_tex, UV).rgb;
	float is_rim = step(0.5, UV.x);
	int style = int(floor(v_world_pos_style.w + 0.5));
	vec2 disc = UV2;
	float r = length(disc);

	vec3 tire_col = vec3(0.015, 0.017, 0.025);
	float tire_metallic = 0.0;

	// Subtle tire sidewall shoulder shading + classic diecast redline ring (style 3).
	if (is_rim < 0.5 && r > 0.05) {
		float shoulder = smoothstep(0.66, 0.98, r);
		tire_col = mix(vec3(0.012, 0.014, 0.020), vec3(0.026, 0.030, 0.042), shoulder);
		if (style == 3) {
			float red_ring = 1.0 - smoothstep(0.025, 0.065, abs(r - 0.79));
			tire_col = mix(tire_col, vec3(0.88, 0.05, 0.09), red_ring);
		}
	}

	// Procedural anti-aliased wheel rim face patterns (5 distinct styles in 1 draw call).
	vec3 rim_col = COLOR.rgb;
	vec3 rim_shade = rim_col;
	float rim_metal = 1.0;
	if (is_rim >= 0.5 && r > 0.001) {
		float ang = fast_atan2(disc.y, disc.x);
		float outer_lip = smoothstep(0.80, 0.90, r);
		float center_hub = 1.0 - smoothstep(0.18, 0.27, r);
		float spoke_mask = 1.0;

		if (style == 0) {
			// chrome-5spoke: bold 5-spoke star with dark brake backing
			float s5 = cos(ang * 5.0);
			spoke_mask = smoothstep(0.28, 0.56, s5);
		} else if (style == 1) {
			// gold-mesh: classic cross-lace motorsport mesh
			float m1 = abs(sin(ang * 5.0 + r * 5.5));
			float m2 = abs(sin(ang * 5.0 - r * 5.5));
			spoke_mask = smoothstep(0.22, 0.44, min(m1, m2));
			spoke_mask = 1.0 - spoke_mask * 0.78;
		} else if (style == 2) {
			// aero-disc: sleek turbine blades + inner aero ring
			float blades = smoothstep(-0.2, 0.45, sin(ang * 8.0 + r * 3.8));
			float ring = 1.0 - smoothstep(0.04, 0.09, abs(r - 0.58));
			spoke_mask = clamp(0.42 + blades * 0.58 + ring * 0.4, 0.0, 1.0);
		} else if (style == 3) {
			// redline: deep-dish 5-hole hot-rod mag wheel
			float hole_ring = 1.0 - smoothstep(0.14, 0.22, abs(r - 0.54));
			float holes = smoothstep(0.50, 0.78, cos(ang * 5.0));
			spoke_mask = 1.0 - hole_ring * holes * 0.85;
		} else {
			// toy-6spoke: chunky molded 6-spoke toybox wheel with wide hub and deep rim lip
			float s6 = cos(ang * 6.0);
			spoke_mask = smoothstep(0.16, 0.44, s6);
			outer_lip = smoothstep(0.78, 0.88, r);
			center_hub = 1.0 - smoothstep(0.24, 0.33, r);
		}

		// Lug-nut ring around center hub.
		float lug_r = 1.0 - smoothstep(0.028, 0.052, abs(r - 0.26));
		float lug_ang = smoothstep(0.76, 0.94, cos(ang * ((style == 4) ? 6.0 : 5.0)));
		float lug_mask = lug_r * lug_ang;

		float face_metal = clamp(max(spoke_mask, max(outer_lip, max(center_hub, lug_mask))), 0.0, 1.0);
		float dish_ao = mix((style == 4) ? 0.76 : 0.62, 1.0, smoothstep(0.20, 0.92, r));
		if (style == 4) {
			vec3 toy_backing = vec3(0.028, 0.032, 0.044);
			vec3 hub_accent = mix(rim_col * dish_ao, rim_col * 0.72, lug_mask * 0.42);
			rim_shade = mix(toy_backing, hub_accent, face_metal);
			rim_metal = mix(0.12, 0.48, face_metal);
		} else {
			float rotor_ring = smoothstep(0.32, 0.36, r) * (1.0 - smoothstep(0.72, 0.78, r));
			vec3 rotor_col = mix(vec3(0.03, 0.035, 0.048), vec3(0.14, 0.15, 0.18), rotor_ring);
			float caliper_arc = rotor_ring * smoothstep(0.70, 0.88, cos(ang - 0.55));
			vec3 caliper_col = (style == 1) ? vec3(0.88, 0.58, 0.08) : vec3(0.82, 0.10, 0.10);
			vec3 backing_col = mix(rotor_col, caliper_col, caliper_arc * 0.85);
			vec3 spoke_col = mix(rim_col * dish_ao, vec3(0.92, 0.94, 0.98), lug_mask * 0.45);
			rim_shade = mix(backing_col, spoke_col, face_metal);
			rim_metal = mix(mix(0.45, 0.15, caliper_arc), 1.0, face_metal);
		}
	}

	vec3 base_col = mix(tire_col, rim_shade, is_rim);
	float metal_w = mix(tire_metallic, rim_metal, is_rim);
	if (use_baked_wheel > 0.5) {
		base_col = baked_w_col;
		rim_col = baked_w_col;
		metal_w = step(0.5, UV2.x) * 0.82;
	}

	float hemi = N.y * 0.5 + 0.5;
	vec3 amb = mix(ground_color, sky_color, hemi) * ambient_energy;
	float ndotl = clamp(dot(N, L) * 0.78 + 0.22, 0.0, 1.0);
	float ndoth = clamp(dot(N, H), 0.0, 1.0);
	float s2 = ndoth * ndoth;
	float s4 = s2 * s2;
	float s16 = s4 * s4 * s4 * s4;

	vec3 R = reflect(-V, N);
	vec3 vR = (VIEW_MATRIX * vec4(R, 0.0)).xyz;
	vec2 env_uv = vec2(
		clamp(vR.x * 0.46 + 0.5, 0.02, 0.98),
		clamp(0.5 - R.y * 0.46, 0.02, 0.98)
	);
	vec3 lut = texture(matcap_tex, env_uv).rgb;
	vec3 env = (sky_color * 0.45 + sun_color * 0.55) * (lut.r * 0.45 + lut.g * 0.85);

	vec3 lit = base_col * (amb + sun_color * ndotl * sun_energy);
	vec3 rim_spec = (rim_col * 0.55 + sun_color * 0.45) * (s16 * 0.65 * sun_energy + env * 0.36);
	vec3 tire_spec = sun_color * (s4 * 0.055 * sun_energy);
	ALBEDO = lit + mix(tire_spec, rim_spec, metal_w);
}
