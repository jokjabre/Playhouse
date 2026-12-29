shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, fog_disabled;

// Stylized layered cumulus clouds drifting smoothly on GPU around the Over Sea sky dome.
//   INSTANCE_CUSTOM.r = drift phase offset (0..1)
//   INSTANCE_CUSTOM.g = drift speed multiplier (0.5..1.5)
//   INSTANCE_CUSTOM.b = gentle vertical bob phase (0..1)

uniform vec3 cloud_top_color : source_color = vec3(1.0, 0.99, 0.97);
uniform vec3 cloud_shadow_color : source_color = vec3(0.66, 0.78, 0.90);
uniform vec3 horizon_color : source_color = vec3(0.84, 0.93, 0.98);
uniform vec3 sun_color : source_color = vec3(1.0, 0.97, 0.90);
uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform float visual_time = 0.0;

varying vec4 v_world_nrm_bob;
varying float v_dist;

void vertex() {
	float phase = INSTANCE_CUSTOM.r * 6.2831853;
	float spd = max(0.3, INSTANCE_CUSTOM.g);
	float bob_phase = INSTANCE_CUSTOM.b * 6.2831853;
	vec3 pos = VERTEX;
	pos.y += sin(visual_time * 0.16 * spd + bob_phase) * 1.4;
	pos.x += sin(visual_time * 0.032 * spd + phase) * 18.0;
	vec3 world_pos = (MODEL_MATRIX * vec4(pos, 1.0)).xyz;
	vec3 world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float dist = length(world_pos.xz - INV_VIEW_MATRIX[3].xz);
	v_world_nrm_bob = vec4(world_nrm, pos.y);
	v_dist = dist;
	VERTEX = pos;
}

void fragment() {
	vec3 N = normalize(v_world_nrm_bob.xyz);
	vec3 L = normalize(sun_dir);
	float up_lit = clamp(N.y * 0.52 + 0.48, 0.0, 1.0);
	float sun_lit = clamp(dot(N, L) * 0.45 + 0.55, 0.0, 1.0);
	vec3 base_c = mix(cloud_shadow_color, cloud_top_color, up_lit * 0.72 + sun_lit * 0.28);
	// Warm/cool sun rim highlight along sunlit edges.
	float rim = pow(clamp(dot(N, L), 0.0, 1.0), 2.5) * 0.26;
	base_c += sun_color * rim;
	float fog_t = smoothstep(480.0, 1060.0, v_dist);
	ALBEDO = mix(base_c, horizon_color, fog_t * 0.88);
}
