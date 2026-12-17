shader_type spatial;
// Hair: two tones (dark at the root, lighter at the tip), fine strand streaks, a painted highlight on top.
// Vertex colour: R soft darkening, G root 0 .. tip 1, B random tone per clump.
uniform vec3 root_col : source_color = vec3(0.37, 0.23, 0.13);
uniform vec3 tip_col : source_color = vec3(0.55, 0.36, 0.2);
uniform float streak = 0.16;
uniform float flash = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float tip = smoothstep(0.05, 1.0, COLOR.g);
	vec3 c = mix(root_col, tip_col, tip);
	c *= 0.9 + 0.2 * COLOR.b;
	float ac = COLOR.a * 2.0 - 1.0;                    // -1 .. 1 across a ribbon
	float groove = smoothstep(0.07, 0.0, abs(abs(ac) - 0.5));
	float ridge = smoothstep(0.5, 0.0, abs(ac));
	float s = sin(dot(lp, vec3(61.0, 83.0, 71.0))) * sin(dot(lp, vec3(-47.0, 29.0, 67.0)) + 1.7);
	float fade = 1.0 - smoothstep(2.5, 7.0, -VERTEX.z);
	c *= 1.0 - streak * 0.7 * fade * (0.5 + 0.5 * s);
	c *= 1.0 - 0.28 * groove * step(0.001, 1.0 - COLOR.a + COLOR.a);   // carved lines along the ribbon
	c *= 1.0 + 0.14 * ridge * step(COLOR.a, 0.999);
	c *= mix(0.55, 1.0, COLOR.r);
	vec3 nw = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	c *= mix(0.62, 1.0, smoothstep(-0.7, 0.6, nw.y));                   // darker underneath
	float top = smoothstep(0.35, 0.95, nw.y);
	c = mix(c, c * 1.3 + tip_col * 0.1, top * 0.5);
	ALBEDO = c;
	ROUGHNESS = 0.6;
	SPECULAR = 0.4;
	RIM = 0.3;
	RIM_TINT = 0.7;
	EMISSION = flash * vec3(1.0, 0.96, 0.9);
}
