shader_type spatial;
// Skin of the head with the face painted on it. Everything is drawn from the position on the head (metres),
// so it stays crisp at any size. +Z is the front, +X is the hero's left.
uniform vec3 skin : source_color = vec3(0.83, 0.6, 0.41);
uniform float cheek = 0.5;
// eyes
uniform float eye_x = 0.122;
uniform float eye_y = 0.2;
uniform vec2 eye_size = vec2(0.066, 0.082);
uniform float eye_slant = 0.0;
uniform float eye_lid = 0.0;
uniform float eye_lid_slope = 0.0;
uniform float lash = 0.013;
uniform float wing = 0.0;
uniform float iris_size = 0.82;
uniform float sparkle = 0.0;
uniform vec3 iris_col : source_color = vec3(0.54, 0.42, 0.16);
uniform vec2 look = vec2(0.0, 0.0);
uniform float blink = 0.0;
// brows
uniform vec3 brow_col : source_color = vec3(0.2, 0.12, 0.08);
uniform vec4 brow_a = vec4(0.378, 0.075, 0.2, 0.0085);   // y, x0, x1, thickness
uniform vec4 brow_b = vec4(0.7, 0.0, -0.006, 0.012);    // taper, in_dy, out_dy, arch
// mouth
uniform vec4 mouth_a = vec4(0.06, 0.7, 0.0, 0.0);       // half width, curve, skew, open
uniform vec4 mouth_b = vec4(0.0048, 0.0, 0.0, 0.0);      // thickness, teeth, tongue, round
uniform float mouth_y = 0.042;
uniform float spec_amt = 0.2;
uniform vec3 warm_shadow = vec3(1.0, 0.78, 0.7);
// mood and marks
uniform float hurt = 0.0;
uniform float effort = 0.0;
uniform int mark = 0;
uniform float flash = 0.0;
varying vec3 lp;
varying vec3 ln;

float sd_ellipse(vec2 p, vec2 r) {
	float k = length(p / r);
	return (k - 1.0) * min(r.x, r.y);
}
float sd_seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a, ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}
vec2 rot(vec2 p, float a) {
	float c = cos(a), s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float aa(float d, float w) { return smoothstep(w, -w, d); }

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
}

void fragment() {
	vec3 sk = skin;
	// vertex colour: R soft shade, G pink (inside of the ears, neck shadow tint)
	sk = mix(sk, sk * vec3(1.08, 0.78, 0.74), COLOR.g);
	float front = smoothstep(0.1, 0.5, ln.z) * step(0.0, lp.z) * smoothstep(-0.02, 0.03, lp.y);
	vec2 p = lp.xy;
	vec2 ap = vec2(abs(p.x), p.y);
	float sx = p.x >= 0.0 ? 1.0 : -1.0;
	vec3 col = sk;

	// warm cheeks, soft nose shadow, a little darker under the brow ridge
	float ch = exp(-pow(length((ap - vec2(0.175, 0.1)) / vec2(0.075, 0.05)), 2.0));
	col = mix(col, col * vec3(1.12, 0.78, 0.74), ch * cheek * front);
	float nose_sh = exp(-pow(length((p - vec2(0.0, 0.088)) / vec2(0.05, 0.02)), 2.0));
	float nose_hi = exp(-pow(length((p - vec2(-0.008, 0.128)) / vec2(0.022, 0.026)), 2.0));
	col *= 1.0 - 0.16 * nose_sh * front;
	col = mix(col, col * 1.12 + 0.02, nose_hi * front * 0.6);
	float crease = exp(-pow((ap.y - (eye_y + eye_size.y * 1.15)) / 0.022, 2.0)) * smoothstep(0.24, 0.08, ap.x - eye_x + 0.12);
	col *= 1.0 - 0.07 * crease * front;

	// ---- freckles, scars and other marks
	float markmask = 0.0;
	vec3 markcol = vec3(0.0);
	if (mark == 3) {
		vec2 g = p / 0.03;
		vec2 id = floor(g);
		vec2 f = fract(g) - 0.5;
		float h = hash21(id);
		vec2 off = (vec2(hash21(id + 7.3), hash21(id + 3.1)) - 0.5) * 0.5;
		float d = length(f - off) * 0.03;
		float rr = 0.0032 + 0.0035 * hash21(id + 1.7);
		float zone = smoothstep(0.24, 0.17, ap.x) * smoothstep(0.02, 0.08, ap.y) * smoothstep(0.2, 0.15, ap.y);
		float noseband = smoothstep(0.045, 0.02, ap.x) * smoothstep(0.08, 0.13, ap.y) * smoothstep(0.22, 0.18, ap.y);
		markmask = aa(d - rr, 0.0012) * step(0.38, h) * max(zone, noseband);
		markcol = sk * vec3(0.72, 0.5, 0.4);
	} else if (mark == 1) {
		vec2 a = vec2(0.085, 0.4), b = vec2(0.17, 0.26);
		float d = sd_seg(p, a, b) - 0.0045;
		float stitches = 0.0;
		for (int i = 0; i < 3; i++) {
			vec2 c = mix(a, b, 0.3 + float(i) * 0.2);
			stitches += aa(sd_seg(p, c - vec2(0.012, 0.007), c + vec2(0.012, 0.007)) - 0.0018, 0.001);
		}
		markmask = max(aa(d, 0.0012), clamp(stitches, 0.0, 1.0));
		markcol = mix(sk * vec3(1.12, 0.92, 0.88), vec3(0.88, 0.58, 0.55), 0.55);
	} else if (mark == 2) {
		vec2 a = vec2(-0.215, 0.16), b = vec2(-0.12, 0.06);
		float d = sd_seg(p, a, b) - 0.0042;
		float stitches = 0.0;
		for (int i = 0; i < 4; i++) {
			vec2 c = mix(a, b, 0.2 + float(i) * 0.2);
			stitches += aa(sd_seg(p, c - vec2(0.008, -0.01), c + vec2(0.008, 0.01)) - 0.0016, 0.001);
		}
		markmask = max(aa(d, 0.0012), clamp(stitches, 0.0, 1.0));
		markcol = mix(sk * vec3(1.1, 0.9, 0.86), vec3(0.85, 0.52, 0.5), 0.6);
	} else if (mark == 4) {
		markmask = aa(length(p - vec2(-0.075, 0.04)) - 0.0065, 0.0012);
		markcol = sk * 0.32;
	} else if (mark == 5) {
		float wv = sin(p.x * 70.0) * 0.003;
		float d = abs(p.y - 0.142 - wv) - 0.019;
		float d2 = abs(p.y - 0.092 - wv) - 0.0075;
		markmask = max(aa(d, 0.0015), aa(d2, 0.0015)) * smoothstep(0.255, 0.23, ap.x);
		markcol = vec3(0.7, 0.36, 0.16);
	} else if (mark == 6) {
		float d = length((p - vec2(0.17, 0.13)) / vec2(0.06, 0.036) ) - 1.0;
		float n = hash21(floor(p * 120.0));
		markmask = smoothstep(0.2, -0.9, d) * (0.5 + 0.4 * n);
		markcol = vec3(0.14, 0.1, 0.09);
	} else if (mark == 7) {
		vec2 q = rot(p - vec2(0.0, 0.132), 0.35);
		float d = max(abs(q.x) - 0.055, abs(q.y) - 0.02);
		float dots = aa(length(vec2(fract(q.x * 70.0) - 0.5, q.y * 70.0)) * 0.014 - 0.0035, 0.001) * step(abs(q.x), 0.04);
		markmask = aa(d, 0.0012);
		markcol = mix(vec3(0.93, 0.82, 0.62), vec3(0.62, 0.46, 0.3), dots * 0.6 + smoothstep(-0.004, 0.0, d) * 0.5);
	}
	col = mix(col, markcol, markmask * front * 0.85);

	// ---- the mood: hurt squeezes the eyes shut, effort narrows them and shows teeth
	float blink_e = max(blink, hurt * 0.9);
	float lid_e = eye_lid + effort * 0.22;

	// ---- eyes (mirrored, the outer side is +x)
	vec2 q = vec2(abs(p.x) - eye_x, p.y - eye_y);
	q = rot(q, -eye_slant);
	vec2 er = vec2(eye_size.x, max(eye_size.y * (1.0 - blink_e) * (1.0 - effort * 0.12), 0.0045));
	float d_e = sd_ellipse(q, er);
	float lid_y = er.y * (1.0 - 2.0 * lid_e) + (eye_lid_slope + effort * 0.12) * q.x;
	float d_lid = q.y - lid_y;
	float eyed = max(d_e, d_lid);
	float eye_in = aa(eyed, 0.0012);
	// white of the eye, a little shaded under the lid
	vec3 white = vec3(0.99, 0.97, 0.94);
	white *= 1.0 - 0.1 * smoothstep(lid_y - er.y * 0.7, lid_y, q.y);
	// iris
	vec2 ic = look * er;
	vec2 ir = vec2(eye_size.y * iris_size * 0.9, eye_size.y * iris_size);
	ir.x = min(ir.x, eye_size.x * 0.62);
	vec2 qi = (q - ic) / ir;
	float r = length(qi);
	vec3 ic1 = iris_col;
	vec3 iris = mix(ic1 * 1.35 + 0.05, ic1 * 0.7, smoothstep(-0.7, 0.6, qi.y));   // lighter at the bottom
	iris = mix(iris, ic1 * 0.38, smoothstep(0.72, 0.98, r));                         // darker ring at the rim
	iris = mix(iris, vec3(0.03, 0.02, 0.02), aa(r - 0.4, 0.06));                       // pupil
	iris *= 1.0 - 0.3 * smoothstep(0.2, 1.0, qi.y);                            // lid shadow on top
	float iris_m = aa(r - 1.0, 0.06);
	vec3 ecol = mix(white, iris, iris_m);
	float hl1 = aa(length((qi - vec2(-0.34, 0.38)) * vec2(1.0, 1.0)) - 0.27, 0.05);
	float hl2 = aa(length(qi - vec2(0.38, -0.42)) - 0.12, 0.05);
	float hl3 = sparkle * aa(length(qi - vec2(0.05, -0.05)) - 0.09, 0.05);
	float hl = max(max(hl1, hl2 * 0.8), hl3 * 0.9) * (1.0 - blink_e) * iris_m;
	ecol = mix(ecol, vec3(1.0), hl);
	// the dark line along the upper lid, thicker towards the outer corner
	float lw = lash * 0.62 * (1.0 + 0.9 * smoothstep(0.0, er.x, q.x));
	float edge = abs(eyed + lw * 0.2) - lw;
	float upper = smoothstep(-0.3, 0.2, q.y / er.y);
	float line = aa(edge, 0.0028) * upper;
	// wing: a little flick past the outer corner
	vec2 wa = vec2(er.x * 0.92, lid_y * 0.5);
	float wg = aa(sd_seg(q, wa, wa + vec2(wing, wing * 0.55)) - lw * 0.55, 0.0012) * step(0.001, wing);
	// lower lash: a thin soft line
	float low = aa(abs(eyed - 0.002) - 0.0011, 0.001) * smoothstep(0.0, -0.03, q.y) * 0.16;
	vec3 lashcol = vec3(0.1, 0.06, 0.05);
	col = mix(col, ecol, eye_in * front);
	col = mix(col, lashcol, max(max(line, wg), low) * front);

	// ---- brows
	vec2 bp = vec2(abs(p.x), p.y);
	float x0 = brow_a.y, x1 = brow_a.z;
	float u = clamp((bp.x - x0) / (x1 - x0), 0.0, 1.0);
	float dy = mix(brow_b.y, brow_b.z, u) + hurt * 0.02 * (1.0 - u) - effort * 0.03 * (1.0 - u) * 1.0;
	float yc = brow_a.x + dy + brow_b.w * 4.0 * u * (1.0 - u) - eye_lid * 0.0;
	float th = brow_a.w * mix(1.0, brow_b.x, u);
	float outside = max(max(x0 - bp.x, bp.x - x1), 0.0);
	float bd = length(vec2(outside, bp.y - yc)) - th;
	float browm = aa(bd, 0.0016);
	col = mix(col, brow_col, browm * front * (1.0 - eye_in));

	// ---- nose: two tiny nostril dots under the tip
	float nos = aa(length((ap - vec2(0.014, 0.106)) / vec2(1.0, 0.8)) - 0.0034, 0.0012);
	col = mix(col, sk * vec3(0.55, 0.36, 0.3), nos * front * 0.7);

	// ---- mouth
	float mw = mouth_a.x;
	float curve = mouth_a.y - hurt * 0.9 + effort * 0.15;
	float open = mouth_a.w + hurt * 0.02 + effort * 0.024;
	float teeth = max(mouth_b.y, effort);
	float roundm = mouth_b.w;
	vec2 mp = vec2(p.x, p.y - mouth_y);
	float mx = mp.x / mw;
	float yc2 = curve * 0.02 * (mx * mx - 0.5) * 2.0 + mouth_a.z * 0.016 * mx;
	float mth = mouth_b.x * 1.35 * (1.0 - 0.55 * min(mx * mx, 1.0));
	float over = max(abs(mx) - 1.0, 0.0) * mw;
	float md = length(vec2(over, mp.y - yc2)) - mth;
	vec3 mline = mix(sk * 0.3, vec3(0.42, 0.1, 0.09), 0.6);
	float mouthm = aa(md, 0.0012) * (1.0 - roundm);
	// open mouth: the dark area below the line
	float depth = open * max(1.0 - mx * mx, 0.0);
	float inopen = step(abs(mx), 1.0) * step(mp.y, yc2) * step(yc2 - depth, mp.y) * (1.0 - roundm);
	float oy = clamp((yc2 - mp.y) / max(depth, 0.0001), 0.0, 1.0);
	vec3 inside = mix(vec3(0.26, 0.05, 0.06), vec3(0.62, 0.2, 0.22), smoothstep(0.55, 1.0, oy) * mouth_b.z);
	inside = mix(inside, vec3(0.97, 0.94, 0.88), teeth * step(oy, 0.4) * step(0.001, depth));
	// small round mouth
	float rd = length(mp / vec2(1.0, 1.1)) - (max(open, 0.001) * 0.9 + 0.004);
	float ring = aa(abs(rd) - mth, 0.0012) * roundm;
	float rin = aa(rd, 0.0012) * roundm;
	col = mix(col, inside, max(inopen, rin) * front);
	col = mix(col, mline, max(mouthm, ring) * front);
	// the tongue sticking out of the cheeky mouth

	// soft shade, like the cloth: darker where the mesh folds in (vertex red)
	col *= mix(0.62, 1.0, COLOR.r);
	ALBEDO = col;
	ROUGHNESS = 0.78;
	SPECULAR = 0.22;
	EMISSION = flash * vec3(1.0, 0.96, 0.9) + vec3(1.0, 0.82, 0.7) * 0.09 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
}

// Soft wrapped light with a warm, slightly red terminator (so shadows on skin stay warm), and a small glossy touch for dark skin.
void light() {
	float d = dot(NORMAL, LIGHT);
	float wrap = clamp((d + 0.3) / 1.3, 0.0, 1.0);
	vec3 tint = mix(warm_shadow, vec3(1.0), smoothstep(0.0, 0.6, wrap));
	DIFFUSE_LIGHT += wrap * tint * ATTENUATION * LIGHT_COLOR / PI;
	vec3 hv = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += spec_amt * pow(max(dot(NORMAL, hv), 0.0), 36.0) * max(d, 0.0) * ATTENUATION * LIGHT_COLOR / PI;
}
