shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;

// Glossy iridescent thin-film oil / wax slick puddle rendered flush on track decks.
// UV.x = across puddle [0..1], UV.y = along puddle [0..1], COLOR.r = per-puddle seed.
// WebGL2/ANGLE safe: zero int uniforms, zero divergent texture samples.

uniform float visual_time = 0.0;
uniform vec3 sun_dir = vec3(0.45, 0.80, 0.35);
uniform float sheen_boost = 1.0;

varying float v_seed;
varying vec3 v_world_pos;
varying vec3 v_world_nrm;

void vertex() {
	v_seed = COLOR.r * 6.2831853;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float ang = atan(p.y, p.x);
	float lobe = 0.14 * sin(ang * 3.0 + v_seed)
		+ 0.09 * cos(ang * 5.0 - v_seed * 1.7)
		+ 0.05 * sin(ang * 7.0 + v_seed * 2.3);
	float r = length(vec2(p.x * 1.08, p.y * 0.94)) - lobe;
	float mask = 1.0 - smoothstep(0.68, 0.82, r);
	if (mask < 0.01) {
		discard;
	}
	float meniscus = smoothstep(0.54, 0.72, r) * mask;

	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 nrm = normalize(v_world_nrm);
	float ndotv = clamp(dot(nrm, view_dir), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.6);

	float swirl = sin(p.x * 4.2 + sin(p.y * 3.1 + v_seed) + visual_time * 0.35) * 0.45
		+ cos(p.y * 3.6 - p.x * 2.4 + v_seed * 0.7 - visual_time * 0.22) * 0.35;
	float film_phase = ndotv * 1.85 + swirl * 0.55 + r * 0.65;
	vec3 irid = 0.5 + 0.5 * cos(film_phase * 6.2831853 + vec3(0.15, 2.25, 4.35));
	irid = mix(vec3(0.04, 0.05, 0.08), irid * 0.52, 0.58);

	vec3 l_dir = normalize(sun_dir);
	vec3 half_v = normalize(l_dir + view_dir);
	float spec = pow(max(dot(nrm, half_v), 0.0), 96.0) * 0.95 * sheen_boost;

	vec3 oil_body = vec3(0.016, 0.018, 0.026);
	vec3 col = mix(oil_body, irid, clamp((0.08 + 0.58 * fresnel) * sheen_boost, 0.0, 0.62));
	col = mix(col, oil_body * 0.7, meniscus * 0.35);
	col += vec3(0.95, 0.97, 1.0) * spec;

	ALBEDO = col;
	ALPHA = clamp(mask * 0.90, 0.0, 0.92);
}
