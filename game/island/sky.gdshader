shader_type sky;
// Late afternoon, painted clouds, and a sea of clouds far under the islands. Nothing moves in here on purpose: that keeps it nearly free.
uniform vec3 high : source_color = vec3(0.22, 0.46, 0.68);
uniform vec3 mid : source_color = vec3(0.55, 0.74, 0.82);
uniform vec3 low : source_color = vec3(0.97, 0.87, 0.68);
uniform vec3 shade : source_color = vec3(0.66, 0.68, 0.76);
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { float a = 0.5; float s = 0.0; for (int i = 0; i < 5; i++) { s += a * noise(p); p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + 17.3; a *= 0.5; } return s; }
void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	vec3 c = mix(low, mid, smoothstep(0.0, 0.22, y));
	c = mix(c, high, smoothstep(0.15, 0.8, y));
	float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
	c += vec3(1.0, 0.78, 0.45) * (pow(s, 6.0) * 0.14 + pow(s, 60.0) * 0.25);
	if (!AT_CUBEMAP_PASS) c += vec3(1.0, 0.92, 0.75) * smoothstep(0.9992, 0.9996, s) * 6.0;
	if (y > 0.02) {
		vec2 p = d.xz / (y + 0.12) * 1.1;
		float n = fbm(p + 3.0);
		float m = smoothstep(0.50, 0.60, n);                                    // clear painted edges, not fog
		float lit = smoothstep(0.0, 0.12, n - fbm(p + 3.0 + LIGHT0_DIRECTION.xz * 0.16) + 0.04);
		vec3 cloud = mix(shade, vec3(1.0, 0.96, 0.88), lit);
		c = mix(c, cloud, m * smoothstep(0.02, 0.14, y) * 0.92);
	} else {
		vec2 p = d.xz / (-y + 0.05) * 1.4;
		float n = fbm(p);
		float lit = smoothstep(-0.02, 0.14, n - fbm(p + LIGHT0_DIRECTION.xz * 0.2) + 0.02);
		vec3 sea = mix(vec3(0.74, 0.76, 0.80), vec3(1.0, 0.95, 0.86), clamp(lit * 0.6 + smoothstep(0.3, 0.65, n) * 0.6, 0.0, 1.0));
		c = mix(low, sea, smoothstep(0.0, -0.12, y));
	}
	COLOR = c;
}
