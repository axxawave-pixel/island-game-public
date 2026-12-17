shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// The block you point at: a thin pale line, and cracks that grow while you dig.
uniform float done = 0.0;
uniform sampler2DArray tiles : source_color, filter_linear_mipmap, repeat_enable;
uniform float ghost = 0.0;       // 1 shows the block you are about to place, barely there
uniform vec3 pics = vec3(0.0);   // top, side, bottom picture
varying vec3 n;
varying vec3 p;
float hash(vec3 q) { return fract(sin(dot(q, vec3(12.9, 78.2, 37.7))) * 43758.5); }
void vertex() { p = VERTEX + 0.5; n = NORMAL; }
void fragment() {
	vec2 e = min(UV, 1.0 - UV);
	vec3 a = abs(p - 0.5);
	float m1 = max(a.x, max(a.y, a.z));
	float m3 = min(a.x, min(a.y, a.z));
	float m2 = a.x + a.y + a.z - m1 - m3;
	float line = smoothstep(0.475, 0.485, m2);
	// cracks: edges between random cells
	vec3 q = p * 3.2; vec3 c = floor(q); float f1 = 9.0; float f2 = 9.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 o = c + vec3(float(x), float(y), float(z));
		float d = distance(q, o + vec3(hash(o), hash(o + 5.1), hash(o + 9.7)));
		if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) f2 = d;
	}
	float crack = (1.0 - smoothstep(0.03, 0.09, f2 - f1)) * step(distance(p, vec3(0.5)) , done * 0.95) * step(0.01, done);
	ALBEDO = mix(vec3(0.07, 0.05, 0.05), vec3(1.0, 0.95, 0.80), line);
	ALPHA = max(line * 0.85, crack * 0.8);
	if (ghost > 0.0) {
		vec2 uv = abs(n.y) > 0.5 ? p.xz : vec2(abs(n.x) > 0.5 ? p.z : p.x, 1.0 - p.y);
		vec3 pic = texture(tiles, vec3(uv, n.y > 0.5 ? pics.x : (n.y < -0.5 ? pics.z : pics.y))).rgb;
		ALBEDO = mix(pic, vec3(1.0, 0.95, 0.80), line);
		ALPHA = mix(0.42, 0.85, line) * ghost;
	}
}
