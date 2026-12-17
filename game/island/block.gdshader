shader_type spatial;
// Blocks: painted pictures, soft worn edges, dark corners, and daylight that fades into caves.
uniform sampler2DArray tiles : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 w;
varying vec3 wn;
varying float day;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float soft(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
	day = COLOR.g;
}
void fragment() {
	float tile = floor(UV2.x + 0.5);
	int free = int(UV2.y + 0.5);
	vec3 along = abs(wn.y) > 0.5 ? vec3(1, 0, 0) : vec3(wn.z, 0, -wn.x);
	vec3 up = abs(wn.y) > 0.5 ? vec3(0, 0, -wn.y) : vec3(0, 1, 0);
	vec2 uv = UV;
	// nature doesn't stop at a block: those pictures run on over two blocks, so you don't see them repeat
	bool nature = tile < 0.5 || (tile > 1.5 && tile < 6.5) || tile > 13.5;
	if (nature) uv = vec2(dot(w, along), -dot(w, up)) * 0.5;
	vec3 c = texture(tiles, vec3(uv, tile)).rgb;
	float big = soft(w.xz * 0.07 + w.y * 0.05) * 0.6 + soft(w.zx * 0.23 + w.y * 0.11) * 0.4;
	c *= mix(0.84, 1.14, big);
	if (tile < 0.5) c = mix(c, c * vec3(1.18, 1.04, 0.62), smoothstep(0.5, 0.85, soft(w.xz * 0.045 + 7.0)));   // dry yellow patches
	// free edges are worn round: the light bends and the colour gets paler there
	float b = 0.075 + 0.03 * soft(w.xz * 3.0 + w.y * 3.0);
	float l = (free & 1) != 0 ? smoothstep(b, 0.0, UV.x) : 0.0;
	float r = (free & 2) != 0 ? smoothstep(b, 0.0, 1.0 - UV.x) : 0.0;
	float d = (free & 4) != 0 ? smoothstep(b, 0.0, 1.0 - UV.y) : 0.0;
	float t = (free & 8) != 0 ? smoothstep(b, 0.0, UV.y) : 0.0;
	vec3 n = normalize(wn + along * (r - l) * 0.75 + up * (t - d) * 0.75);
	c *= 1.0 + 0.22 * max(max(l, r), t) - 0.15 * d;
	ALBEDO = c * mix(vec3(0.50, 0.47, 0.56), vec3(1.0), COLOR.r);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	AO = mix(0.6, 1.0, COLOR.r) * mix(0.06, 1.0, pow(COLOR.g, 1.8));
}
void light() {
	float n = clamp((dot(NORMAL, LIGHT) + 0.08) / 1.08, 0.0, 1.0);
	float sun = LIGHT_IS_DIRECTIONAL ? smoothstep(0.15, 0.75, day) : 1.0;
	DIFFUSE_LIGHT += n * ATTENUATION * sun * LIGHT_COLOR / PI;
}
