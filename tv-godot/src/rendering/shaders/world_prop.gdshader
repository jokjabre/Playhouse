shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform float use_albedo_tex : hint_range(0.0, 1.0) = 0.0;
uniform float use_vertex_color : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.65;
uniform float metallic_val : hint_range(0.0, 1.0) = 0.05;
uniform float material_style = 0.0;
uniform float clearcoat_val = 0.0;
uniform float u_prop_fade : hint_range(0.0, 1.0) = 1.0;

// 2 tight vec4 varyings for world-space procedural materiality (WebGL2/GLES3 safe).
varying vec4 v_world_pos_style;
varying vec4 v_world_nrm;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_world_pos_style = vec4(wp, material_style);
	v_world_nrm = vec4(wn, 0.0);
}

void fragment() {
	// Keep texture() in uniform control flow for ANGLE D3D11/Metal WebGL2 compliance.
	vec3 sampled_tex = texture(albedo_tex, UV).rgb;

	vec3 base_col = albedo_color.rgb;
	if (use_albedo_tex > 0.5) {
		base_col *= sampled_tex;
	}
	if (use_vertex_color > 0.5) {
		base_col *= COLOR.rgb;
	}

	if (u_prop_fade < 0.995) {
		int bx = int(floor(FRAGCOORD.x)) & 3;
		int by = int(floor(FRAGCOORD.y)) & 3;
		int b_idx = (((bx ^ by) & 1) << 3)
			| ((by & 1) << 2)
			| ((((bx >> 1) ^ (by >> 1)) & 1) << 1)
			| ((by >> 1) & 1);
		float threshold = (float(b_idx) + 0.5) / 16.0;
		if (u_prop_fade < threshold) {
			discard;
		}
	}

	float rough = roughness_val;
	float metal = metallic_val;
	float cc = clearcoat_val;
	float cc_rough = 0.25;

	vec3 wp = v_world_pos_style.xyz;
	vec3 wn = abs(v_world_nrm.xyz);
	float st = floor(v_world_pos_style.w + 0.5);

	if (st > 0.5 && st < 1.5) {
		// Style 1: Honey-oak planked hardwood floor with grain fibers, plank seams & satin varnish.
		float plank_id = floor(wp.z * 0.125);
		float seam_z = abs(fract(wp.z * 0.125) - 0.5);
		float seam_x = abs(fract((wp.x + plank_id * 11.7) * 0.042) - 0.5);
		float groove = 1.0 - smoothstep(0.465, 0.495, max(seam_z, seam_x));
		float grain = sin(wp.z * 3.8 + sin(wp.x * 0.28 + plank_id * 2.1) * 1.6) * 0.5 + 0.5;
		float fine = sin(wp.z * 14.5 + wp.x * 0.5) * 0.5 + 0.5;
		float shade = mix(0.88, 1.08, grain * 0.7 + fine * 0.3);
		base_col = base_col * shade * mix(0.76, 1.0, groove);
		rough = clamp(mix(0.36, 0.54, fine * 0.6 + (1.0 - groove) * 0.4), 0.28, 0.75);
		cc = 0.28 * groove;
		cc_rough = 0.22;
	} else if (st > 1.5 && st < 2.5) {
		// Style 2: Woven play rug cross-hatch micro-texture (ultra-matte fabric).
		float wx = sin(wp.x * 9.5) * 0.5 + 0.5;
		float wz = sin(wp.z * 9.5) * 0.5 + 0.5;
		float weave = mix(wx, wz, step(0.5, fract((wp.x + wp.z) * 1.5)));
		base_col *= mix(0.92, 1.06, weave);
		rough = 0.94;
		metal = 0.0;
		cc = 0.0;
	} else if (st > 2.5 && st < 3.5) {
		// Style 3: Drywall plaster stipple on walls/ceiling vs satin sheen on lower baseboards/trim.
		float stip = sin(wp.x * 6.3 + wp.y * 4.7) * cos(wp.z * 5.9 + wp.y * 3.3) * 0.5 + 0.5;
		float is_trim = step(wp.y, 1.8) + step(0.90, max(base_col.r, max(base_col.g, base_col.b))) * step(0.84, min(base_col.r, min(base_col.g, base_col.b)));
		is_trim = clamp(is_trim, 0.0, 1.0);
		base_col *= mix(mix(0.96, 1.03, stip), 1.0, is_trim * 0.7);
		rough = mix(0.88, 0.44, is_trim);
	} else if (st > 3.5 && st < 4.5) {
		// Style 4: Quilted bed fabric & soft cotton stitching relief.
		float q_a = abs(fract((wp.x + wp.z) * 0.22) - 0.5);
		float q_b = abs(fract((wp.x - wp.z) * 0.22) - 0.5);
		float stitch = 1.0 - smoothstep(0.44, 0.49, max(q_a, q_b));
		float up_mask = step(0.55, wn.y);
		base_col *= mix(1.0, mix(0.86, 1.05, stitch), up_mask);
		rough = 0.86;
		metal = 0.0;
		cc = 0.0;
	} else if (st > 4.5 && st < 5.5) {
		// Style 5: Satin birch furniture wood grain.
		float g_axis = wn.y > 0.6 ? wp.z : wp.y;
		float g_cross = wn.x > 0.6 ? wp.z : wp.x;
		float grain = sin(g_axis * 5.2 + sin(g_cross * 0.45) * 1.4) * 0.5 + 0.5;
		base_col *= mix(0.93, 1.06, grain);
		rough = mix(0.48, 0.58, grain);
		cc = 0.08;
		cc_rough = 0.32;
	} else if (st > 5.5 && st < 6.5) {
		// Style 6: Brushed anodized Collector Shelf.
		float brush = sin(wp.y * 28.0 + wp.z * 1.2) * 0.5 + 0.5;
		base_col *= mix(0.94, 1.06, brush);
		metal = 0.36;
		rough = mix(0.30, 0.40, brush);
		cc = 0.25;
		cc_rough = 0.18;
	}

	ALBEDO = base_col;
	ROUGHNESS = rough;
	METALLIC = metal;
	CLEARCOAT = cc;
	CLEARCOAT_ROUGHNESS = cc_rough;
}
