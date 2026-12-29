shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Injection-molded plastic PBR shader for Hot Wheels track decks & rails.
// Uses derivative cotangent-frame normal perturbation (zero extra vertex attributes)
// and procedural roughness/normal maps for longitudinal micro-grooves, tire-wear paths,
// glossy rail beads, and modular snap-joint seams.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D normal_detail_tex : filter_linear_mipmap, repeat_enable, hint_normal;
uniform sampler2D roughness_tex : filter_linear_mipmap, repeat_enable, hint_default_white;

uniform float use_tex = 0.0;
uniform float use_detail_maps = 0.0;
uniform vec3 albedo_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 emission_color : source_color = vec3(0.91, 0.478, 0.243);
uniform float emission_energy = 0.05;
uniform float spec_strength = 0.34;
uniform float clearcoat_strength = 0.15;
uniform float backlight_strength = 0.08;
uniform float normal_strength = 0.22;

void fragment() {
	// Keep all texture() lookups in uniform control flow for ANGLE D3D11/Metal WebGL2 compliance.
	vec3 sampled_albedo = texture(albedo_tex, UV).rgb;
	vec3 sampled_normal = texture(normal_detail_tex, UV).rgb * 2.0 - 1.0;
	float sampled_rough = texture(roughness_tex, UV).r;

	vec3 base_col = albedo_color * COLOR.rgb;
	float stress = 0.0;
	if (use_tex > 0.5) {
		base_col *= sampled_albedo;
		stress = (1.0 - COLOR.a) * use_tex;
		if (stress > 0.001) {
			base_col = mix(base_col, vec3(0.94, 0.91, 0.88), stress * 0.78);
		}
	}

	// Use smooth mesh normals; keep subtle micro-groove bump via derivative cotangent frame.
	if (use_detail_maps > 0.5 && normal_strength > 0.001) {
		vec3 n_view = normalize(NORMAL);
		vec3 dp1 = dFdx(VERTEX);
		vec3 dp2 = dFdy(VERTEX);
		vec2 duv1 = dFdx(UV);
		vec2 duv2 = dFdy(UV);
		vec3 dp2perp = cross(dp2, n_view);
		vec3 dp1perp = cross(n_view, dp1);
		vec3 t_vec = dp2perp * duv1.x + dp1perp * duv2.x;
		vec3 b_vec = dp2perp * duv1.y + dp1perp * duv2.y;
		float det = max(dot(t_vec, t_vec), dot(b_vec, b_vec));
		if (det > 1e-6) {
			float invmax = inversesqrt(det);
			vec3 nm = vec3(sampled_normal.xy * normal_strength, 1.0);
			NORMAL = normalize(n_view * nm.z + (t_vec * nm.x + b_vec * nm.y) * invmax);
		}
	}

	float base_rough = clamp(0.60 - spec_strength * 0.12, 0.48, 0.66);
	if (use_tex > 0.5 && use_detail_maps > 0.5) {
		base_rough = clamp(sampled_rough * 0.68 + 0.42, 0.50, 0.80);
	}
	base_rough = mix(base_rough, 0.80, clamp(stress * 0.85, 0.0, 1.0));

	ALBEDO = base_col;
	ROUGHNESS = base_rough;
	METALLIC = 0.02;
	SPECULAR = clamp(0.10 + spec_strength * 0.09, 0.09, 0.18);
	float cc_raw = use_tex > 0.5
		? clamp(clearcoat_strength * 0.18 * (1.0 - stress * 0.9), 0.0, 0.04)
		: clamp(clearcoat_strength * 0.38, 0.0, 0.08);
	CLEARCOAT = cc_raw;
	CLEARCOAT_ROUGHNESS = 0.68;
	BACKLIGHT = base_col * clamp(backlight_strength, 0.0, 0.12);
	EMISSION = emission_color * (emission_energy * 0.25);
}
