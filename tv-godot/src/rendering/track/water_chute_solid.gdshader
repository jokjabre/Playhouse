shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, fog_disabled;

// Wet glossy dark half-pipe gutter shader for WaterChuteTrackProvider.
// All scalar uniforms are float for WebGL2/ANGLE compatibility.

uniform vec3 chute_color : source_color = vec3(0.149, 0.169, 0.192);
uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 sun_color : source_color = vec3(1.0, 0.969, 0.902);
uniform vec3 sky_color : source_color = vec3(0.62, 0.82, 0.98);
uniform vec3 ground_color : source_color = vec3(0.20, 0.34, 0.22);
uniform vec3 fog_color : source_color = vec3(0.80, 0.91, 0.98);

uniform float sun_energy = 1.05;
uniform float ambient_energy = 0.65;
uniform float spec_strength = 0.78;
uniform float wetness_strength = 0.85;
uniform float visual_time = 0.0;
uniform float fog_begin = 140.0;
uniform float fog_end = 680.0;

varying highp vec4 v_world_pos_wet;
varying vec3 v_world_normal;
varying vec2 v_uv;

vec3 safe_norm(vec3 v, vec3 fb) {
	float l = length(v);
	return l > 0.0001 ? v / l : fb;
}

void vertex() {
	highp vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_pos_wet = vec4(world_pos, COLOR.a);
	v_world_normal = safe_norm((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
	v_uv = UV;
}

void fragment() {
	vec3 world_pos = v_world_pos_wet.xyz;
	float wet_mask = clamp(v_world_pos_wet.w * wetness_strength, 0.0, 1.0);
	vec3 N = safe_norm(v_world_normal, vec3(0.0, 1.0, 0.0));
	vec3 V = safe_norm(CAMERA_POSITION_WORLD - world_pos, vec3(0.0, 1.0, 0.0));
	vec3 L = safe_norm(sun_dir, vec3(0.498, 0.769, 0.395));

	// Subtle animated water-film normal shimmer inside the wet inner trough.
	float flow_v = v_uv.y - visual_time * 3.2;
	float ripple_a = sin(flow_v * 5.5 + v_uv.x * 16.0);
	float ripple_b = cos(flow_v * 8.2 - v_uv.x * 22.0);
	float ripple = (ripple_a * 0.55 + ripple_b * 0.45) * wet_mask;
	vec3 Nw = safe_norm(N + vec3(ripple * 0.045, 0.0, ripple_b * wet_mask * 0.035), N);
	vec3 H = safe_norm(L + V, vec3(0.0, 1.0, 0.0));

	// Darken base slightly where wet for authentic glossy wet PVC / culvert look.
	vec3 base_col = chute_color * COLOR.rgb * mix(1.0, 0.84, wet_mask * 0.65);

	float hemi = Nw.y * 0.5 + 0.5;
	vec3 amb = mix(ground_color, sky_color, hemi) * ambient_energy;
	float ndotl = clamp(dot(Nw, L) * 0.72 + 0.28, 0.0, 1.0);

	// Tight wet clearcoat highlight (~roughness 0.14) + broader satin sheen.
	float ndoth = clamp(dot(Nw, H), 0.0, 1.0);
	float s2 = ndoth * ndoth;
	float s4 = s2 * s2;
	float s8 = s4 * s4;
	float s16 = s8 * s8;
	float s32 = s16 * s16;
	float s64 = s32 * s32;
	float s128 = s64 * s64;
	float wet_spec = s32 * 0.25 + s128 * (0.55 + wet_mask * 0.55);

	float f1 = 1.0 - clamp(abs(dot(Nw, V)), 0.0, 1.0);
	float fresnel = f1 * f1 * f1;

	float eff_sun = min(sun_energy, 1.48);
	vec3 lit = base_col * (amb + sun_color * ndotl * eff_sun * 0.92);
	vec3 spec = sun_color * min(wet_spec * spec_strength * eff_sun * (0.34 + wet_mask * 0.36), 0.62);
	vec3 sky_refl = mix(sky_color, vec3(0.86, 0.95, 1.0), 0.45) * fresnel * (0.14 + wet_mask * 0.26);

	vec3 col = lit + spec + sky_refl;
	vec3 excess = max(col - vec3(0.96), vec3(0.0));
	col = col - excess + excess / (vec3(1.0) + excess * 0.85);

	float dist = length(CAMERA_POSITION_WORLD - world_pos);
	float fog_t = clamp((dist - fog_begin) / max(fog_end - fog_begin, 1.0), 0.0, 1.0);
	ALBEDO = mix(col, fog_color, fog_t);
}
