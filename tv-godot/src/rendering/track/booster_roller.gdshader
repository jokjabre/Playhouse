shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// GPU-spun booster rollers (eliminates per-frame CPU MultiMesh.set_instance_transform loops).
// INSTANCE_CUSTOM.x = spin direction (+1.0 or -1.0).

uniform vec3 roller_color : source_color = vec3(0.235, 0.514, 0.651);
uniform float spin_speed = 11.0;
uniform float visual_time = 0.0;

void vertex() {
	float dir = INSTANCE_CUSTOM.x < 0.0 ? -1.0 : 1.0;
	float ang = visual_time * spin_speed * dir;
	float c = cos(ang);
	float s = sin(ang);
	vec3 p = VERTEX;
	VERTEX.x = p.x * c + p.z * s;
	VERTEX.z = -p.x * s + p.z * c;
	vec3 n = NORMAL;
	NORMAL.x = n.x * c + n.z * s;
	NORMAL.z = -n.x * s + n.z * c;
}

void fragment() {
	ALBEDO = roller_color;
	ROUGHNESS = 0.42;
	METALLIC = 0.20;
}
