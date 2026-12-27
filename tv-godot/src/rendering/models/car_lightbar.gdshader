shader_type spatial;
render_mode cull_back, depth_draw_opaque, unshaded;

// Single-draw-call GPU-strobed emergency lightbar shader (replaces up to 9 PBR batches).
//   COLOR.rgb           = left lens linear color
//   COLOR.a             = per-car strobe phase offset (desynchronized strobes)
//   INSTANCE_CUSTOM.rgb = right lens linear color
//   INSTANCE_CUSTOM.a   = strobe mode (0.0 = alternating L/R, 1.0 = double-pulse hazard)
//   UV.x                = part tag (0.0 = dark base bar, 0.5 = left lens, 1.0 = right lens)

uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 sun_color : source_color = vec3(1.0, 0.969, 0.902);
uniform vec3 sky_color : source_color = vec3(0.62, 0.82, 0.98);
uniform vec3 ground_color : source_color = vec3(0.18, 0.34, 0.48);
uniform float sun_energy = 1.0;
uniform float ambient_energy = 0.65;
uniform float strobe_time = 0.0;
uniform float peak_energy = 2.2;
uniform float dim_energy = 0.35;
uniform float lights_enabled = 1.0;

varying vec4 v_world_pos_phase;
varying vec4 v_world_normal_pulse;
varying vec3 v_right_col;

vec3 safe_norm(vec3 v, vec3 fb) {
	float l = length(v);
	return l > 0.0001 ? v / l : fb;
}

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_nrm = safe_norm((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
	v_world_pos_phase = vec4(world_pos, COLOR.a * 6.2831853);
	v_world_normal_pulse = vec4(world_nrm, INSTANCE_CUSTOM.a);
	v_right_col = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	vec3 N = safe_norm(v_world_normal_pulse.xyz, vec3(0.0, 1.0, 0.0));
	vec3 V = safe_norm(CAMERA_POSITION_WORLD - v_world_pos_phase.xyz, vec3(0.0, 1.0, 0.0));
	vec3 L = safe_norm(sun_dir, vec3(0.498, 0.769, 0.395));
	vec3 H = safe_norm(L + V, vec3(0.0, 1.0, 0.0));

	float hemi = N.y * 0.5 + 0.5;
	vec3 amb = mix(ground_color, sky_color, hemi) * ambient_energy;
	float ndotl = clamp(dot(N, L) * 0.80 + 0.20, 0.0, 1.0);
	float ndoth = clamp(dot(N, H), 0.0, 1.0);
	float s2 = ndoth * ndoth;
	float s16 = s2 * s2 * s2 * s2;
	s16 = s16 * s16;

	if (UV.x < 0.25) {
		// Dark anodized aluminum lightbar housing.
		vec3 base_col = vec3(0.025, 0.030, 0.045);
		ALBEDO = base_col * (amb + sun_color * ndotl * sun_energy) + sun_color * (s16 * 0.22 * sun_energy);
	} else {
		float is_right = step(0.75, UV.x);
		vec3 lens_col = mix(COLOR.rgb, v_right_col, is_right);
		float phase = v_world_pos_phase.w;
		float double_pulse = v_world_normal_pulse.w;

		// Smooth snappy emergency strobe envelope (alternating or double-pulse).
		float energy = 0.14;
		if (lights_enabled > 0.5) {
			if (double_pulse > 0.5) {
				float p = sin(strobe_time * 16.0 + phase);
				float pulse = smoothstep(0.02, 0.32, p);
				energy = mix(dim_energy, peak_energy, pulse);
			} else {
				float s = sin(strobe_time * 18.0 + phase);
				float side_wave = mix(s, -s, is_right);
				float pulse = smoothstep(-0.08, 0.22, side_wave);
				energy = mix(dim_energy, peak_energy, pulse);
			}
		}

		// Glossy translucent dome sheen + HDR emissive flash core.
		vec3 dome_lit = lens_col * (amb * 0.35 + 0.15) + sun_color * (s16 * 0.45 * sun_energy);
		ALBEDO = dome_lit + lens_col * energy;
	}
}
