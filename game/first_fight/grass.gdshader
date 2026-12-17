shader_type spatial;
render_mode cull_disabled;
varying float tip;
varying float shade;
varying float patch_tone;
void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tip = 1.0 - UV.y;
	float wind = sin(TIME * 1.7 + root.x * 0.45 + root.z * 0.3) * 0.5 + sin(TIME * 3.1 + root.x * 1.3) * 0.2;
	vec3 move = vec3(wind * 0.09, 0.0, wind * 0.05) * tip * tip;
	w += move;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0));
	patch_tone = 0.5 + 0.25 * sin(root.x * 0.31 + sin(root.z * 0.23) * 2.0) + 0.25 * sin(root.z * 0.37 + root.x * 0.11);
	shade = fract(sin(dot(root.xz, vec2(12.9, 78.2))) * 43758.5);
}
void fragment() {
	if (abs(UV.x - 0.5) > 0.5 * (1.0 - tip * 0.85)) discard;
	vec3 top = mix(vec3(0.25, 0.38, 0.10), vec3(0.50, 0.49, 0.18), patch_tone * 0.75 + shade * 0.25);
	ALBEDO = mix(vec3(0.07, 0.105, 0.017), top, tip);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
