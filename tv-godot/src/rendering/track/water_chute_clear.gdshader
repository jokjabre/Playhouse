shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, fog_disabled;

// Crystal-clear wet acrylic channel shader for the transparent final stretch
// of WaterChuteTrackProvider (supports under-track skyward camera framing).
// All scalar uniforms are float for WebGL2/ANGLE compatibility.

uniform vec3 tint_color : source_color = vec3(0.867, 0.957, 1.0);
uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 sun_color : source_color = vec3(1.0, 0.969, 0.902);
uniform vec3 sky_color : source_color = vec3(0.62, 0.82, 0.98);
uniform vec3 fog_color : source_color = vec3(0.80, 0.91, 0.98);

uniform float alpha_val = 0.24;
uniform float sun_energy = 1.05;
uniform float ambient_energy = 0.65;
uniform float visual_time = 0.0;
uniform float fog_begin = 140.0;
uniform float fog_end = 680.0;

varying highp vec4 v_world_pos_edge;
varying vec3 v_world_normal;
varying vec2 v_uv;

vec3 safe_norm(vec3 v, vec3 fb) {
	float l = length(v);
	return l > 0.0001 ? v / l : fb;
}

void vertex() {
	highp vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_pos_edge = vec4(world_pos, COLOR.a);
	v_world_normal = safe_norm((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
	v_uv = UV;
}

void fragment() {
	vec3 world_pos = v_world_pos_edge.xyz;
	float edge_weight = clamp(v_world_pos_edge.w, 0.0, 1.0);
	vec3 N = safe_norm(v_world_normal, vec3(0.0, 1.0, 0.0));
	vec3 V = safe_norm(CAMERA_POSITION_WORLD - world_pos, vec3(0.0, 1.0, 0.0));
	vec3 L = safe_norm(sun_dir, vec3(0.498, 0.769, 0.395));

	// Subtle wet micro-droplet shimmer running along the clear acrylic ramp.
	float flow_v = v_uv.y - visual_time * 3.8;
	float droplet = sin(flow_v * 11.0 + v_uv.x * 19.0) * cos(flow_v * 6.5 - v_uv.x * 13.0);
	vec3 Nw = safe_norm(N + vec3(droplet * 0.035, 0.0, droplet * 0.025), N);
	vec3 H = safe_norm(L + V, vec3(0.0, 1.0, 0.0));

	float ndoth = clamp(dot(Nw, H), 0.0, 1.0);
	float s2 = ndoth * ndoth;
	float s4 = s2 * s2;
	float s8 = s4 * s4;
	float s16 = s8 * s8;
	float s32 = s16 * s16;
	float s64 = s32 * s32;
	float s128 = s64 * s64;
	float spec_glint = s32 * 0.22 + s128 * 0.95;

	float f1 = 1.0 - clamp(abs(dot(Nw, V)), 0.0, 1.0);
	float fresnel = f1 * f1 * f1;

	float eff_sun = min(sun_energy, 1.48);
	vec3 base_glass = tint_color * COLOR.rgb * (0.62 + ambient_energy * 0.38);
	vec3 rim = mix(sky_color, vec3(0.95, 0.99, 1.0), 0.65) * (fresnel * 0.52 + edge_weight * 0.14);
	vec3 spec = sun_color * min(spec_glint * eff_sun * 0.68, 0.75);

	vec3 col = base_glass * 0.55 + rim + spec;
	vec3 excess = max(col - vec3(0.98), vec3(0.0));
	col = col - excess + excess / (vec3(1.0) + excess * 0.75);

	float dist = length(CAMERA_POSITION_WORLD - world_pos);
	float fog_t = clamp((dist - fog_begin) / max(fog_end - fog_begin, 1.0), 0.0, 1.0);
	ALBEDO = mix(col, fog_color, fog_t);

	// Keep center floor ultra-clear for under-track sky view while giving sidewalls crisp acrylic body.
	float out_alpha = alpha_val * mix(0.68, 1.28, edge_weight) + fresnel * 0.28 + spec_glint * 0.18;
	ALPHA = clamp(out_alpha, 0.12, 0.86);
}
