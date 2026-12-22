shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never;

// GPU-scrolled booster chevron pad (removes per-frame CPU uv1_offset material writes).

uniform sampler2D chevron_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float scroll_speed = 0.55;
uniform float alpha_scale = 0.80;
uniform float glow_boost = 1.15;
uniform float visual_time = 0.0;

void fragment() {
	vec2 scrolled_uv = vec2(UV.x, fract(UV.y + visual_time * scroll_speed));
	vec4 tex = texture(chevron_tex, scrolled_uv);
	ALBEDO = tex.rgb * glow_boost;
	ALPHA = tex.a * alpha_scale;
}
