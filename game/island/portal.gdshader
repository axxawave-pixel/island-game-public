shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// A hole torn in the air. Through it you see somewhere else: a burning evening sky that turns slowly around the middle.
uniform float open = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { float s = 0.0; float a = 0.5; for (int i = 0; i < 4; i++) { s += a * noise(p); p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.1 + 9.1; a *= 0.5; } return s; }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	vec2 d = p / max(r, 0.001);
	float rag = fbm(d * 2.6 + TIME * 0.25) * 0.34 + fbm(d * 9.0 - TIME * 0.4) * 0.12;
	float rim = open * (1.22 - rag);
	if (r > rim) discard;
	float turn = a + 2.6 / (r + 0.35) + TIME * 0.35;                // pulled into the middle
	vec2 q = vec2(cos(turn), sin(turn)) * (r * 2.2 + 0.4);
	float n = fbm(q * 1.7 + vec2(TIME * 0.10, 0.0));
	float cut = smoothstep(0.44, 0.50, n) * 0.5 + smoothstep(0.56, 0.60, n) * 0.5;   // brush steps, not fog
	vec3 c = mix(vec3(0.055, 0.045, 0.09), vec3(0.50, 0.11, 0.05), cut);
	c = mix(c, vec3(1.0, 0.50, 0.12), smoothstep(0.62, 0.67, n));
	c = mix(c, vec3(0.015, 0.012, 0.02), smoothstep(0.34, 0.05, r));           // the middle has nothing in it
	float edge = smoothstep(0.16, 0.0, rim - r);
	c = mix(c, vec3(1.0, 0.80, 0.42) * 2.4, edge * edge);
	ALBEDO = c;
}
