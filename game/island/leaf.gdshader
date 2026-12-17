shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
uniform sampler2D leaves : filter_linear_mipmap, source_color;
uniform vec3 low : source_color = vec3(0.24, 0.33, 0.14);
uniform vec3 high : source_color = vec3(0.62, 0.70, 0.30);
varying vec3 tint;
varying float h;
void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(0, 0, 0, 1)).xyz;
	float gust = sin(TIME * 0.9 + at.x * 0.12 + at.z * 0.09) * 0.5 + sin(TIME * 2.3 + at.x * 0.4) * 0.2;
	VERTEX.x += (0.08 + gust * 0.09) * max(VERTEX.y - 1.2, 0.0) * 0.4;
	VERTEX += NORMAL * sin(TIME * 3.1 + VERTEX.x * 3.0 + VERTEX.z * 4.0 + at.x) * 0.025;
	tint = COLOR.rgb;
	h = UV2.x;
}
void fragment() {
	vec4 t = texture(leaves, UV);
	ALBEDO = mix(low, high, clamp(h * 0.75 + t.r * 0.35 - 0.05, 0.0, 1.0)) * mix(0.75, 1.15, t.r) * tint;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	BACKLIGHT = vec3(0.22, 0.26, 0.08) * tint;
	AO = mix(0.45, 1.0, h);
}
