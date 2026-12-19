// Shared camera sightline see-through cutout include for world prop & wall shaders.
// Uses a float-only 4x4 Bayer screen-door pattern so geometry remains in the opaque
// depth pass (zero alpha-sorting overhead on Android TV Mobile Vulkan & WebGL2).

global uniform vec3 u_sight_cam_pos;
global uniform vec3 u_sight_focus_pos;
global uniform vec4 u_sight_params; // x=enabled (0/1), y=radius, z=feather, w=stop_before_focus

float sightline_bayer2(float u, float v) {
	return mod(u + v, 2.0) * 2.0 + v;
}

float sightline_bayer4x4(vec2 frag_xy) {
	vec2 p = mod(floor(frag_xy), 4.0);
	float fine = sightline_bayer2(mod(p.x, 2.0), mod(p.y, 2.0));
	float coarse = sightline_bayer2(floor(p.x * 0.5), floor(p.y * 0.5));
	return (4.0 * fine + coarse + 0.5) / 16.0;
}

// Evaluates camera-to-focus sightline cone cutout + per-prop fade.
// Discards occluded fragments via 4x4 Bayer dither and returns a 0..1 rim edge highlight.
float apply_sightline_cutout(vec3 world_pos, vec2 frag_xy, float prop_fade) {
	float vis = clamp(prop_fade, 0.0, 1.0);
	float edge_highlight = 0.0;

	if (u_sight_params.x > 0.5) {
		vec3 seg = u_sight_focus_pos - u_sight_cam_pos;
		float seg_len = length(seg);
		float stop_dist = max(0.0, u_sight_params.w);
		float max_proj = seg_len - stop_dist;

		if (max_proj > 0.15) {
			vec3 seg_dir = seg / max(seg_len, 0.0001);
			vec3 to_frag = world_pos - u_sight_cam_pos;
			float proj = dot(to_frag, seg_dir);

			if (proj > 0.02 && proj < max_proj) {
				vec3 closest = u_sight_cam_pos + seg_dir * proj;
				float perp_dist = length(world_pos - closest);
				float t_norm = clamp(proj / max(seg_len, 0.0001), 0.0, 1.0);
				float cone_radius = max(0.25, u_sight_params.y) * mix(0.65, 1.0, t_norm);
				float feather = max(0.2, u_sight_params.z);

				// Smoothly taper off right before the focus car so props behind the car never vanish.
				float end_fade = smoothstep(max_proj, max(0.02, max_proj - feather), proj);
				float radial_vis = smoothstep(cone_radius, cone_radius + feather, perp_dist);
				float cone_vis = mix(1.0, radial_vis, end_fade);

				vis = min(vis, cone_vis);
				edge_highlight = clamp(
					(1.0 - abs(radial_vis * 2.0 - 1.0)) * end_fade,
					0.0,
					1.0
				);
			}
		}
	}

	if (vis < 0.995) {
		float threshold = sightline_bayer4x4(frag_xy);
		if (vis < threshold) {
			discard;
		}
	}

	return edge_highlight;
}
