shader_type spatial;
// Worn cloth, leather and metal for the hero. Vertex colour: R soft darkening in folds, G worn lighter edges, B second colour.
uniform vec3 albedo : source_color = vec3(0.5, 0.5, 0.5);
uniform vec3 albedo2 : source_color = vec3(0.85, 0.7, 0.4);
uniform float weave = 0.22;
uniform float weave_scale = 330.0;
uniform float wear = 0.5;
uniform float rough = 0.92;
uniform float spec = 0.12;
uniform float rim = 0.4;
uniform float blade = 0.0;
uniform float flash = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	vec3 base = mix(albedo, albedo2, COLOR.b);
	float depth = -VERTEX.z;
	float pa = lp.x * weave_scale + lp.z * weave_scale * 0.6;
	float pb = lp.y * weave_scale * 1.1 + lp.z * weave_scale * 0.4;
	float fade = (1.0 - smoothstep(2.0, 6.0, depth)) * (1.0 - smoothstep(0.35, 1.0, max(fwidth(pa), fwidth(pb))));
	float w = sin(pa) * sin(pb);
	float coarse = sin(lp.x * 23.0 + lp.y * 17.0) * sin(lp.z * 29.0 - lp.y * 11.0);
	base *= 1.0 - (weave * 0.33 * fade * (0.5 + 0.5 * w) + 0.035 * coarse);
	base *= mix(0.5, 1.0, COLOR.r);
	base = mix(base, base * 1.3 + vec3(0.04, 0.03, 0.012), clamp(COLOR.g * wear, 0.0, 1.0));
	float r = rough;
	float sp = spec;
	if (blade > 0.5) {
		float fuller = smoothstep(0.004, 0.016, abs(lp.y));
		base = mix(vec3(0.5, 0.52, 0.55), vec3(0.88, 0.9, 0.92), fuller);
		base *= mix(0.9, 1.0, COLOR.r);
		r = 0.32;
		sp = 0.8;
	}
	ALBEDO = base;
	ROUGHNESS = r;
	SPECULAR = sp;
	RIM = rim;
	RIM_TINT = 0.5;
	EMISSION = flash * vec3(1.0, 0.96, 0.9);
}
