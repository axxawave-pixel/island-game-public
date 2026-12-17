shader_type spatial;
render_mode cull_disabled;
// One blade of grass. Same colours and yellow patches as the ground under it. Moves with the wind only, never away from the hero.
varying float tip;
varying float dry;
varying float shade;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float soft(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tip = 1.0 - UV.y;
	float wave = sin(TIME * 1.3 - root.x * 0.35 - root.z * 0.12 + soft(root.xz * 0.2) * 4.0);
	float wind = 0.35 + wave * 0.5 + sin(TIME * 3.7 + root.x * 1.9 + root.z) * 0.12;
	w += vec3(wind * 0.10, -abs(wind) * 0.02, wind * 0.03) * tip * tip;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0));
	dry = smoothstep(0.5, 0.85, soft(root.xz * 0.045 + 7.0));
	shade = hash(root.xz) * 0.25 + soft(root.xz * 0.07 + root.y * 0.05) * 0.3 + max(wave, 0.0) * 0.12;
}
void fragment() {
	if (abs(UV.x - 0.5) > 0.5 * (1.0 - tip * tip * 0.95)) discard;
	vec3 root = vec3(0.115, 0.185, 0.035);
	vec3 top = mix(vec3(0.235, 0.375, 0.085), vec3(0.45, 0.42, 0.14), dry);
	ALBEDO = mix(root, top, tip) * (0.78 + shade);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
	BACKLIGHT = vec3(0.05, 0.07, 0.01) * tip;
}
