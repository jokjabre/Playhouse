shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Single-draw-call lit PBR wheel shader for all 4*N pack wheels.
// Receives directional shadows & Sky IBL while keeping the same vertex spin contract
// and 5 procedural rim styles (with lug nuts, brushed rotors, and brake calipers).

uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 sun_color : source_color = vec3(1.0, 0.969, 0.902);
uniform vec3 sky_color : source_color = vec3(0.62, 0.82, 0.98);
uniform vec3 ground_color : source_color = vec3(0.18, 0.34, 0.48);
uniform float sun_energy = 1.0;
uniform float ambient_energy = 0.65;

uniform sampler2D matcap_tex : filter_linear, repeat_disable;
uniform float use_baked_wheel = 0.0;
uniform sampler2D baked_wheel_tex : source_color, filter_linear_mipmap, repeat_disable;

// Keep custom varying count to 1 vec4 for tight WebGL2/GLES3 varying budget.
varying vec4 v_style_info;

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
	v_style_info = vec4(INSTANCE_CUSTOM.r * 8.0, spin_ang, pos_local.z, pos_local.y);
	VERTEX = pos_local;
	NORMAL = nrm_local;
}

void fragment() {
	vec3 baked_w_col = texture(baked_wheel_tex, UV).rgb;
	if (use_baked_wheel > 0.5) {
		float baked_rim = step(0.5, UV2.x);
		ALBEDO = baked_w_col;
		METALLIC = mix(0.02, 0.82, baked_rim);
		ROUGHNESS = mix(0.78, 0.24, baked_rim);
		SPECULAR = mix(0.28, 0.72, baked_rim);
		CLEARCOAT = baked_rim * 0.25;
		CLEARCOAT_ROUGHNESS = 0.14;
	} else {
	float is_rim = step(0.5, UV.x);
	int style = int(floor(v_style_info.x + 0.5));
	vec2 disc = UV2;
	float r = length(disc);

	vec3 tire_col = vec3(0.022, 0.025, 0.032);
	float tire_rough = 0.78;

	if (is_rim < 0.5) {
		if (r > 0.05) {
			float shoulder = smoothstep(0.68, 0.98, r);
			tire_col = mix(vec3(0.018, 0.020, 0.027), vec3(0.036, 0.041, 0.052), shoulder);
			tire_rough = mix(0.76, 0.62, shoulder);
			if (style == 3) {
				float red_ring = 1.0 - smoothstep(0.025, 0.062, abs(r - 0.79));
				tire_col = mix(tire_col, vec3(0.86, 0.05, 0.09), red_ring);
				tire_rough = mix(tire_rough, 0.42, red_ring);
			}
		} else {
			// Subtle molded tire tread variation across the barrel.
			float tread = smoothstep(0.25, 0.75, sin(UV.y * 125.6637) * 0.5 + 0.5);
			tire_col = mix(vec3(0.016, 0.018, 0.024), vec3(0.030, 0.033, 0.042), tread);
			tire_rough = mix(0.86, 0.72, tread);
		}
	}

	vec3 rim_col = COLOR.rgb;
	vec3 rim_shade = rim_col;
	float rim_metal = 0.92;
	float rim_rough = 0.18;
	float rim_clearcoat = 0.28;
	if (is_rim >= 0.5 && r > 0.001) {
		float ang = fast_atan2(disc.y, disc.x);
		float outer_lip = smoothstep(0.80, 0.90, r);
		float center_hub = 1.0 - smoothstep(0.19, 0.28, r);
		float spoke_mask = 1.0;

		if (style == 0) {
			float s5 = cos(ang * 5.0);
			spoke_mask = smoothstep(0.28, 0.56, s5);
		} else if (style == 1) {
			float m1 = abs(sin(ang * 5.0 + r * 5.5));
			float m2 = abs(sin(ang * 5.0 - r * 5.5));
			spoke_mask = 1.0 - smoothstep(0.22, 0.44, min(m1, m2)) * 0.78;
		} else if (style == 2) {
			float blades = smoothstep(-0.2, 0.45, sin(ang * 8.0 + r * 3.8));
			float ring = 1.0 - smoothstep(0.04, 0.09, abs(r - 0.58));
			spoke_mask = clamp(0.42 + blades * 0.58 + ring * 0.4, 0.0, 1.0);
		} else if (style == 3) {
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
		if (style == 4) {
			float dish_ao = mix(0.78, 1.0, smoothstep(0.20, 0.92, r));
			vec3 toy_backing = vec3(0.032, 0.036, 0.048);
			vec3 toy_spoke = mix(rim_col * dish_ao, rim_col * 0.74, lug_mask * 0.40);
			rim_shade = mix(toy_backing, toy_spoke, face_metal);
			rim_metal = mix(0.10, 0.14, face_metal);
			rim_rough = mix(0.46, 0.24, face_metal);
			rim_clearcoat = mix(0.10, 0.65, face_metal);
		} else {
			// Visible brushed metallic brake rotor & sporty caliper glimpse behind open spokes.
			float rotor_ring = smoothstep(0.32, 0.36, r) * (1.0 - smoothstep(0.72, 0.78, r));
			float rotor_sheen = 0.22 + 0.08 * sin(r * 62.0);
			vec3 rotor_col = mix(vec3(0.05, 0.055, 0.07), vec3(rotor_sheen, rotor_sheen * 1.04, rotor_sheen * 1.12), rotor_ring);
			float caliper_arc = rotor_ring * smoothstep(0.70, 0.88, cos(ang - 0.55));
			vec3 caliper_col = (style == 1) ? vec3(0.92, 0.62, 0.08) : vec3(0.84, 0.12, 0.10);
			vec3 backing_col = mix(rotor_col, caliper_col, caliper_arc * 0.9);

			float dish_ao = mix(0.68, 1.0, smoothstep(0.20, 0.92, r));
			vec3 spoke_col = mix(rim_col * dish_ao, vec3(0.92, 0.94, 0.98), lug_mask * 0.45);
			rim_shade = mix(backing_col, spoke_col, face_metal);
			rim_metal = mix(mix(0.65, 0.18, caliper_arc), 0.94, face_metal);
			rim_rough = mix(mix(0.38, 0.30, caliper_arc), mix(0.16, 0.24, dish_ao), face_metal);
		}
	}

	ALBEDO = mix(tire_col, rim_shade, is_rim);
	METALLIC = mix(0.02, rim_metal, is_rim);
	ROUGHNESS = mix(tire_rough, rim_rough, is_rim);
	SPECULAR = mix(0.28, 0.78, is_rim);
	CLEARCOAT = is_rim * rim_clearcoat;
	CLEARCOAT_ROUGHNESS = 0.12;
	}
}
