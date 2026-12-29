// Shared stylized glossy plastic shading for Hot Wheels track decks & rails.
// Eliminates Godot's PBR lighting, shadow sampling, and fog pipeline overhead.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float use_tex = 0.0;
uniform vec3 albedo_color : source_color = vec3(1.0, 1.0, 1.0);
uniform vec3 emission_color : source_color = vec3(0.91, 0.478, 0.243);
uniform float alpha_val = 1.0;

uniform vec3 sun_dir = vec3(0.498, 0.769, 0.395);
uniform vec3 sun_color : source_color = vec3(1.0, 0.969, 0.902);
uniform vec3 sky_color : source_color = vec3(0.62, 0.82, 0.98);
uniform vec3 ground_color : source_color = vec3(0.18, 0.34, 0.48);
uniform vec3 fog_color : source_color = vec3(0.80, 0.91, 0.98);

uniform float sun_energy = 1.0;
uniform float ambient_energy = 0.65;
uniform float emission_energy = 0.12;
uniform float spec_strength = 0.34;
uniform float fog_begin = 140.0;
uniform float fog_end = 680.0;

vec3 track_safe_norm(vec3 v, vec3 fb) {
	float l = length(v);
	return l > 0.0001 ? v / l : fb;
}

vec4 shade_track_plastic(
	vec3 world_pos,
	vec3 world_normal,
	vec3 vtx_color,
	vec3 tex_col,
	vec3 cam_pos,
	float stress_amount
) {
	vec3 N = track_safe_norm(world_normal, vec3(0.0, 1.0, 0.0));
	vec3 V = track_safe_norm(cam_pos - world_pos, vec3(0.0, 1.0, 0.0));
	vec3 L = track_safe_norm(sun_dir, vec3(0.498, 0.769, 0.395));
	vec3 H = track_safe_norm(L + V, vec3(0.0, 1.0, 0.0));

	vec3 base_col = albedo_color * vtx_color * tex_col;
	if (use_tex > 0.5 && stress_amount > 0.001) {
		base_col = mix(base_col, vec3(0.93, 0.90, 0.87), stress_amount * 0.76);
	}

	float hemi = N.y * 0.5 + 0.5;
	vec3 amb = mix(ground_color, sky_color, hemi) * ambient_energy;
	float ndotl = clamp(dot(N, L) * 0.68 + 0.32, 0.0, 1.0);

	float ndoth = clamp(dot(N, H), 0.0, 1.0);
	float s2 = ndoth * ndoth;
	float s4 = s2 * s2;
	float s8 = s4 * s4;
	float s16 = s8 * s8;
	float s32 = s16 * s16;
	float s64 = s32 * s32;
	float spec_lobe = s32 * 0.45 + s64 * 0.55;

	float f1 = 1.0 - clamp(abs(dot(N, V)), 0.0, 1.0);
	float fresnel = f1 * f1 * f1;

	float eff_sun = min(sun_energy, 1.42);
	vec3 lit = base_col * (amb + sun_color * ndotl * eff_sun * 0.88);
	vec3 spec_tint = mix(sun_color, mix(sun_color, base_col, 0.38), 0.35);
	vec3 spec = spec_tint * min(spec_lobe * spec_strength * eff_sun * 0.28, 0.19);
	vec3 rim = mix(sky_color, emission_color, 0.58) * (fresnel * 0.075);
	vec3 glow = emission_color * emission_energy;

	vec3 col = lit + spec + rim + glow;
	// Soft highlight shoulder prevents chalk-white crest blowouts in both Forward+ and WebGL2.
	vec3 excess = max(col - vec3(0.96), vec3(0.0));
	col = col - excess + excess / (vec3(1.0) + excess * 0.85);
	float dist = length(cam_pos - world_pos);
	float fog_t = clamp((dist - fog_begin) / max(fog_end - fog_begin, 1.0), 0.0, 1.0);
	return vec4(mix(col, fog_color, fog_t), fresnel);
}
