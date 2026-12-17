shader_type spatial;
render_mode cull_disabled;
uniform sampler2D depth : hint_depth_texture;
varying vec3 w;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
vec2 cell(vec2 p) { vec2 i = floor(p); float a = 9.0; float b = 9.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) { vec2 o = i + vec2(float(x), float(y)); float h = hash(o);
		float d = distance(p, o + 0.5 + 0.4 * vec2(sin(TIME * 0.6 + h * 40.0), cos(TIME * 0.5 + h * 70.0))); if (d < a) { b = a; a = d; } else if (d < b) b = d; }
	return vec2(a, b); }
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float z = texture(depth, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float deep = clamp((-v.z / v.w) + VERTEX.z, 0.0, 4.0);
	vec2 c = cell(w.xz * 0.55);
	float line = 1.0 - smoothstep(0.03, 0.10, c.y - c.x);
	float shore = 1.0 - smoothstep(0.12, 0.34, deep + 0.08 * sin(TIME * 1.4 + w.x * 2.0 + w.z));
	ALBEDO = mix(mix(vec3(0.30, 0.55, 0.50), vec3(0.09, 0.27, 0.33), clamp(deep * 0.5, 0.0, 1.0)), vec3(0.86, 0.93, 0.86), max(line * 0.35, shore * 0.85));
	ALPHA = clamp(0.55 + deep * 0.3 + shore, 0.0, 0.95);
	ROUGHNESS = 0.12;
	SPECULAR = 0.5;
}
