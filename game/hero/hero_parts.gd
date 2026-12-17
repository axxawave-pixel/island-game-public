class_name HeroParts
extends RefCounted
## Every mesh of the hero, made in code. Each part is built once and cached by its key, so changing the look while playing is cheap.
## Hero measures: pivots are the same as the old stand-in (hips, chest, head, arms, legs), +Z is the front, +X the hero's left.

const HY := 0.28          # head centre, in the head pivot
const RX := 0.345
const RY := 0.305
const RZ := 0.32
const HE := 2.9           # squareness of the head
static var _cache := {}

static func cached(key: String, f: Callable) -> ArrayMesh:
	if not _cache.has(key): _cache[key] = f.call()
	return _cache[key]

static func _s(a: float, rx: float, ry: float, ao := 1.0, wear := 0.0, mix := 0.0, e := 2.0, fa := 0.0, fk := 0, fph := 0.0, ox := 0.0, oy := 0.0) -> PackedFloat32Array:
	return HeroMesh.sec(a, rx, ry, ox, oy, e, ao, wear, mix, fa, fk, fph)

# ------------------------------------------------------------------ head
static func head_pt(th: float, ph: float, sc := 1.0) -> Vector3:
	var sp := sin(ph)
	var cp := cos(ph)
	# a soft rounded square: widest at eye to cheek height, full jaw, flat front, a slight chin
	var below := clampf((-sp - 0.1) / 0.9, 0.0, 1.0)
	var jaw := 1.0 - 0.15 * pow(below, 1.5)
	var cheek := 1.0 + 0.05 * exp(-pow((sp + 0.15) / 0.3, 2.0))
	var rr := HeroMesh.spow(maxf(cp, 0.0), 2.0 / HE)
	var x := RX * jaw * cheek * rr * HeroMesh.spow(sin(th), 2.0 / HE)
	var z := RZ * (jaw * 0.94 + 0.06) * rr * HeroMesh.spow(cos(th), 2.0 / 3.6)
	var y := HY + RY * HeroMesh.spow(sp, 2.0 / HE)
	if z > 0.0:
		z += 0.05 * exp(-(x * x / 0.0024 + pow(y - 0.118, 2.0) / 0.0030)) + 0.008 * exp(-(x * x / 0.0016 + pow(y - 0.18, 2.0) / 0.003))
		z += 0.016 * exp(-(x * x / 0.006 + pow(y - 0.0, 2.0) / 0.0022))          # chin
	var p := Vector3(x, y, z)
	return Vector3(0, HY, 0) + (p - Vector3(0, HY, 0)) * sc

static func head_normal(p: Vector3) -> Vector3:
	var q := (p - Vector3(0, HY, 0)) / Vector3(RX * RX, RY * RY, RZ * RZ)
	return q.normalized()

## Where the hair starts (an angle up from the middle of the head) for a turn angle around it. 0 = front.
static func hairline(th: float) -> float:
	var a := rad_to_deg(absf(wrapf(th, -PI, PI)))
	var pts := [[0.0, 29.0], [35.0, 27.0], [62.0, 18.0], [95.0, -6.0], [130.0, -16.0], [180.0, -26.0]]
	for i in pts.size() - 1:
		var p0: Array = pts[i]
		var p1: Array = pts[i + 1]
		if a <= float(p1[0]):
			return deg_to_rad(lerpf(float(p0[1]), float(p1[1]), (a - float(p0[0])) / (float(p1[0]) - float(p0[0]))))
	return deg_to_rad(-10.0)

static func head(ears: String) -> ArrayMesh:
	return cached("head:" + ears, func() -> ArrayMesh: return _head(ears))

static func _head(ears: String) -> ArrayMesh:
	var b := HeroMesh.new()
	var cols := 48
	var rows := 27
	var pts := PackedVector3Array()
	var cl := PackedColorArray()
	for j in rows:
		var ph := lerpf(-PI * 0.5, PI * 0.5, float(j) / float(rows - 1))
		for i in cols:
			pts.append(head_pt(TAU * float(i) / float(cols), ph))
			cl.append(Color(lerpf(0.55, 1.0, smoothstep(-1.0, -0.15, sin(ph))), 0.0, 0.0, 1.0))
	b.grid(pts, cols, rows, cl, Vector3(0, HY, 0))
	# neck
	b.loft([_s(0.07, 0.09, 0.086, 0.9), _s(0.0, 0.093, 0.09, 0.7), _s(-0.1, 0.098, 0.094, 0.55), _s(-0.17, 0.1, 0.096, 0.5)], 14, 1, false, true, Transform3D(Basis(), Vector3(0, 0, -0.005)))
	# ears
	var e: Dictionary = HeroLook.entry("ears", ears)
	var w: float = e.w
	var h: float = e.h
	var d: float = e.d
	var back: float = e.back
	var tip: float = e.tip
	for sx: float in [1.0, -1.0]:
		var at := Vector3(sx * (RX * 0.985 + w * 0.2), 0.255, -0.012)
		var bas := Basis(Vector3.UP, -sx * (0.25 + back * 0.55)) * Basis(Vector3.BACK, sx * 0.12 * (1.0 + back))
		b.ball(at, w, h, d, bas, 12, 7, 2.0, 0.85, 1.0, 0.18)
		var out := bas * Vector3(sx, 0, 0)
		b.ball(at + out * w * 0.55, w * 0.55, h * 0.62, d * 0.55, bas, 10, 5, 2.0, 0.6, 0.75, 1.0)
		if tip > 0.0:
			var base_p := at + bas * Vector3(0, h * 0.8, 0)
			b.tube([base_p - bas * Vector3(0, 0.02, 0), base_p + bas * Vector3(sx * 0.012, tip, -0.01)], PackedFloat32Array([d * 0.45, 0.004]), 0.45, 8, bas * Vector3(sx, 0, 0), 2.0, 0.0, 0.9)
	return b.mesh()

# ------------------------------------------------------------------ hair
static func _cap(b: HeroMesh, sc_top := 1.045, rows := 7, cols := 56, sc0 := 1.028, grow := 0.35, ao_edge := 0.78, tone := 0.5, front_up := 0.0) -> void:
	var pts := PackedVector3Array()
	var cl := PackedColorArray()
	for j in rows:
		var f := float(j) / float(rows - 1)
		for i in cols:
			var th := TAU * float(i) / float(cols)
			var ph0 := hairline(th)
			if absf(wrapf(th, -PI, PI)) < 1.0: ph0 += front_up * (1.0 - absf(wrapf(th, -PI, PI)))
			var ph := lerpf(ph0, PI * 0.5, f)
			pts.append(head_pt(th, ph, lerpf(sc0, sc_top, smoothstep(0.0, grow, f))))
			cl.append(Color(lerpf(ao_edge, 1.0, smoothstep(0.0, 0.4, f)), f * 0.35, tone, 1.0))
	b.grid(pts, cols, rows, cl, Vector3(0, HY, 0))

static func _strand(b: HeroMesh, rng: RandomNumberGenerator, p: Vector3, nrm: Vector3, dir: Vector3, length: float, r0: float, r1: float, grav := 0.5, curl := 0.0, flat := 0.5, steps := 5, hug := 1.07, ymin := -9.0, blunt := false, nref := Vector3.ZERO, rs := 1.6, ecs := 2.4, nseg := 8) -> void:
	r0 *= rs
	if rs > 1.0: flat *= 0.85
	var c := Vector3(0, HY, 0)
	var rr := Vector3(RX, RY, RZ)
	var pts: Array = [p - nrm * 0.035, p]
	var rad := PackedFloat32Array([r0, r0])
	var d := dir.normalized()
	var seg := length / float(steps)
	var cur := p
	for k in steps:
		d = (d + Vector3.DOWN * grav * 0.3).normalized()
		if curl != 0.0: d = d.rotated(nrm, curl)
		var nx := cur + d * seg
		var q := (nx - c) / rr
		var l := q.length()
		if l < hug: nx = c + q / maxf(l, 0.001) * hug * rr
		if nx.y < ymin: nx.y = ymin
		var mv := nx - cur
		if mv.length() > 0.001: d = mv.normalized()
		cur = nx
		pts.append(cur)
		rad.append(lerpf(r0, r1, pow(float(k + 1) / float(steps), 0.8)))
	b.tube(pts, rad, flat, nseg, nref if nref != Vector3.ZERO else nrm, ecs, rng.randf(), 0.75, not blunt)

# a ring of clumps around the head at one height
static func _ring(b: HeroMesh, rng: RandomNumberGenerator, ph_deg: float, count: int, th0: float, th1: float, len0: float, len1: float, a_out: float, a_down: float, grav: float, r0: float, r1: float, curl := 0.0, ymin := -9.0, side := 0.5, hug := 1.07, flat := 0.5, blunt := false, steps := 5) -> void:
	for i in count:
		var f := (float(i) + 0.5) / float(count)
		var th := deg_to_rad(lerpf(th0, th1, f) + rng.randf_range(-3.0, 3.0))
		var ph := deg_to_rad(ph_deg + rng.randf_range(-3.0, 3.0))
		var p := head_pt(th, ph)
		var nrm := head_normal(p)
		var td := Vector3.DOWN - nrm * Vector3.DOWN.dot(nrm)
		td = td.normalized() if td.length() > 0.01 else Vector3.BACK
		var sd := nrm.cross(td)
		var dir := nrm * a_out + td * a_down + sd * rng.randf_range(-side, side)
		_strand(b, rng, p, nrm, dir, lerpf(len0, len1, rng.randf()), r0 * rng.randf_range(0.85, 1.15), r1, grav, curl, flat, steps, hug, ymin, blunt)

## Big overlapping ribbons that all follow one flow from the crown, with a fringe swept to the left (+X).
## rows: [elevation deg, count, from deg, to deg, length min, length max]
static func _clumps(b: HeroMesh, rng: RandomNumberGenerator, rows: Array, w: float, r1: float, flat := 0.28, out := 0.35, ymin := -9.0, blunt := false, steps := 5, sweep := true, swirl := 0.5, grav := 0.25) -> void:
	for r: Array in rows:
		var cnt: int = r[1]
		for i in cnt:
			var f := (float(i) + 0.5) / float(cnt)
			var thd := lerpf(float(r[2]), float(r[3]), f) + rng.randf_range(-3.0, 3.0)
			var th := deg_to_rad(thd)
			var ph := deg_to_rad(float(r[0]) + rng.randf_range(-2.0, 2.0))
			var p := head_pt(th, ph)
			var nrm := head_normal(p)
			var td := Vector3.DOWN - nrm * Vector3.DOWN.dot(nrm)
			td = td.normalized() if td.length() > 0.01 else Vector3.BACK
			var d := td.rotated(nrm, swirl)
			var fw := 0.0
			if sweep:
				fw = smoothstep(60.0, 15.0, absf(wrapf(thd, -180.0, 180.0))) * smoothstep(78.0, 50.0, float(r[0]))
				d = d.lerp((Vector3.RIGHT * 0.9 + Vector3.DOWN * 0.55).normalized(), fw * 0.85)
			var ym := maxf(ymin, 0.405) if fw > 0.2 else ymin
			_strand(b, rng, p, nrm, d + nrm * out, lerpf(float(r[4]), float(r[5]), rng.randf()), w * rng.randf_range(0.92, 1.08), r1, grav, 0.0, flat, steps, 1.07, ym, blunt, nrm, 1.0, 3.0, 10)

static func hair(style: String) -> ArrayMesh:
	return cached("hair:" + style, func() -> ArrayMesh: return _hair(style)[0])

static func hair_acc(style: String) -> ArrayMesh:
	return cached("hairacc:" + style, func() -> ArrayMesh: return _hair(style)[1])

static func _hair(style: String) -> Array:
	var b := HeroMesh.new()
	var acc := HeroMesh.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(style)
	match style:
		"messy":
			_cap(b, 1.05)
			_clumps(b, rng, [[78.0, 3, 0, 360, 0.2, 0.26], [60.0, 6, 0, 360, 0.24, 0.3], [42.0, 7, 30, 330, 0.24, 0.3], [52.0, 4, -42, 42, 0.18, 0.24]], 0.088, 0.02)
			_clumps(b, rng, [[8.0, 4, 128, 232, 0.14, 0.2]], 0.07, 0.02, 0.28, 0.3, 0.08, false, 4, false)
		"curls":
			_cap(b, 1.045, 7, 56, 1.012, 0.35, 0.6)
			var rows := [[82.0, 1, 0.0, 360.0], [68.0, 5, 0.0, 360.0], [52.0, 9, 0.0, 360.0], [38.0, 11, 40.0, 320.0], [26.0, 10, 60.0, 300.0], [10.0, 9, 70.0, 290.0]]
			for r: Array in rows:
				var cnt: int = r[1]
				for i in cnt:
					var f := (float(i) + rng.randf_range(0.2, 0.8)) / float(cnt)
					var th := deg_to_rad(lerpf(float(r[2]), float(r[3]), f))
					var ph := deg_to_rad(float(r[0]) + rng.randf_range(-3.0, 3.0))
					var p := head_pt(th, ph, 1.0)
					var nrm := head_normal(p)
					var bas := Basis(nrm.cross(Vector3.UP).normalized() if absf(nrm.y) < 0.95 else Vector3.RIGHT, rng.randf_range(-0.5, 0.5))
					var rad := rng.randf_range(0.066, 0.08)
					b.ball(p + nrm * 0.03, rad, rad * 0.82, rad, Basis(Quaternion(Vector3.UP, nrm) ) * bas, 9, 5, 2.0, 0.55, 1.0, rng.randf())
		"long":
			_cap(b, 1.05)
			_clumps(b, rng, [[78.0, 3, 0, 360, 0.3, 0.36], [62.0, 4, 0, 360, 0.3, 0.36], [52.0, 4, -42, 42, 0.2, 0.26]], 0.09, 0.03)
			_clumps(b, rng, [[44.0, 6, 115, 245, 0.5, 0.58], [22.0, 5, 120, 240, 0.46, 0.52]], 0.12, 0.05, 0.22, 0.3, 0.02, false, 6, false, 0.2, 0.9)
			_clumps(b, rng, [[34.0, 2, 112, 122, 0.4, 0.44], [34.0, 2, 238, 248, 0.4, 0.44]], 0.085, 0.04, 0.22, 0.3, 0.04, false, 5, false, 0.1, 0.9)
		"bob":
			_cap(b, 1.05)
			_clumps(b, rng, [[78.0, 3, 0, 360, 0.24, 0.3], [62.0, 4, 0, 360, 0.26, 0.32], [52.0, 4, -42, 42, 0.18, 0.22]], 0.09, 0.03)
			_clumps(b, rng, [[40.0, 7, 112, 248, 0.34, 0.4], [18.0, 6, 118, 242, 0.32, 0.36]], 0.12, 0.06, 0.24, 0.3, 0.1, false, 6, false, 0.1, 0.8)
			_clumps(b, rng, [[34.0, 2, 110, 120, 0.3, 0.34], [34.0, 2, 240, 250, 0.3, 0.34]], 0.085, 0.045, 0.24, 0.3, 0.12, false, 5, false, 0.1, 0.8)
		"ponytail":
			_cap(b, 1.05)
			_clumps(b, rng, [[78.0, 3, 0, 360, 0.2, 0.26], [60.0, 5, 0, 360, 0.24, 0.3], [42.0, 5, 40, 320, 0.22, 0.28], [52.0, 4, -42, 42, 0.18, 0.24]], 0.088, 0.02)
			var tail: Array = [Vector3(0, 0.46, -0.27), Vector3(0, 0.5, -0.36), Vector3(0, 0.5, -0.45), Vector3(0, 0.42, -0.53), Vector3(0, 0.3, -0.57), Vector3(0, 0.16, -0.55), Vector3(0, 0.05, -0.5)]
			b.tube(tail, PackedFloat32Array([0.07, 0.085, 0.09, 0.085, 0.07, 0.045, 0.012]), 0.4, 12, Vector3.RIGHT, 2.6, 0.5, 0.75, true)
			b.tube([Vector3(0.02, 0.46, -0.27), Vector3(0.05, 0.5, -0.38), Vector3(0.07, 0.42, -0.5), Vector3(0.07, 0.27, -0.56), Vector3(0.06, 0.1, -0.54)], PackedFloat32Array([0.05, 0.06, 0.058, 0.045, 0.008]), 0.4, 10, Vector3.RIGHT, 2.6, 0.8, 0.75, true)
			acc.ball(Vector3(0, 0.485, -0.335), 0.085, 0.03, 0.065, Basis(Vector3.RIGHT, -0.7), 12, 5, 2.0, 0.7, 1.0, 0.0, 1.0)
		"bun":
			_cap(b, 1.05)
			_clumps(b, rng, [[76.0, 3, 0, 360, 0.18, 0.24], [58.0, 6, 0, 360, 0.22, 0.28], [42.0, 5, 40, 320, 0.2, 0.26], [52.0, 4, -42, 42, 0.18, 0.22]], 0.088, 0.02)
			b.ball(Vector3(0, 0.63, -0.06), 0.125, 0.105, 0.125, Basis(), 16, 9, 2.0, 0.65, 1.0, 0.8)
			b.ball(Vector3(0.03, 0.665, -0.07), 0.08, 0.06, 0.08, Basis(Vector3.UP, 0.8), 12, 7, 2.0, 0.8, 1.0, 0.6)
			b.tube([Vector3(0.1, 0.6, -0.1), Vector3(0.03, 0.72, -0.12), Vector3(-0.07, 0.69, -0.06)], PackedFloat32Array([0.03, 0.032, 0.02]), 0.7, 8, Vector3.UP, 2.2, 0.3, 0.8, true)
			acc.ball(Vector3(0, 0.555, -0.06), 0.112, 0.022, 0.112, Basis(), 14, 5, 2.0, 0.75, 1.0, 0.0, 1.0)
		"mohawk":
			_cap(b, 1.014, 6, 56, 1.005, 0.2, 0.55, 0.5)
			for k in 11:
				var s := (float(k) + 0.5) / 11.0
				var th := 0.0 if s < 0.4 else PI
				var ph := deg_to_rad(lerpf(34.0, 90.0, s / 0.4)) if s < 0.4 else deg_to_rad(lerpf(86.0, 12.0, (s - 0.4) / 0.6))
				var p := head_pt(th, ph)
				var nrm := head_normal(p)
				var bk := Vector3.BACK if th == 0.0 else Vector3.FORWARD
				_strand(b, rng, p, nrm, nrm * 1.0 + bk * 0.15 + Vector3.UP * 0.15, 0.2 - absf(s - 0.4) * 0.12, 0.052, 0.014, 0.1, 0.0, 0.55, 4, 1.06, -9.0, false, Vector3.RIGHT)
		"braids":
			_cap(b, 1.05)
			_clumps(b, rng, [[78.0, 3, 0, 360, 0.2, 0.26], [60.0, 6, 0, 360, 0.22, 0.28], [44.0, 6, 50, 310, 0.2, 0.26], [52.0, 4, -42, 42, 0.18, 0.24]], 0.088, 0.03)
			for sx: float in [1.0, -1.0]:
				var top := Vector3(sx * 0.27, 0.2, -0.12)
				var bot := Vector3(sx * 0.22, -0.02, -0.17)
				for k in 8:
					var f := float(k) / 7.0
					var pk := top.lerp(bot, f) + Vector3(0, 0, -sin(f * PI) * 0.03)
					var rad := 0.048 - f * 0.014
					b.ball(pk, rad, rad * 1.1, rad * 0.85, Basis(Vector3.BACK, (0.6 if k % 2 == 0 else -0.6)), 9, 5, 2.0, 0.6, 1.0, f, 0.0)
				b.tube([bot, bot + Vector3(0, -0.07, -0.01)], PackedFloat32Array([0.025, 0.006]), 0.8, 7, Vector3.BACK, 2.2, 0.5, 0.8, true)
				acc.ball(bot + Vector3(0, 0.005, 0), 0.034, 0.016, 0.034, Basis(), 10, 4, 2.0, 0.8, 1.0, 0.0, 1.0)
		"afro":
			_cap(b, 1.5, 10, 56, 1.02, 0.7, 0.6, 0.5, 0.18)
			var rows2 := [[84.0, 1, 0.0, 360.0], [68.0, 7, 0.0, 360.0], [50.0, 11, 0.0, 360.0], [32.0, 14, 45.0, 315.0], [14.0, 12, 70.0, 290.0]]
			for r: Array in rows2:
				var cnt: int = r[1]
				for i in cnt:
					var f := (float(i) + rng.randf_range(0.2, 0.8)) / float(cnt)
					var th := deg_to_rad(lerpf(float(r[2]), float(r[3]), f))
					var ph := deg_to_rad(float(r[0]) + rng.randf_range(-3.0, 3.0))
					var p := head_pt(th, ph, 1.5)
					var nrm := head_normal(p)
					var rad := rng.randf_range(0.085, 0.105)
					b.ball(p, rad, rad * 0.85, rad, Basis(Quaternion(Vector3.UP, nrm)), 9, 5, 2.0, 0.5, 1.0, rng.randf())
		"buzz":
			_cap(b, 1.02, 5, 56, 1.008, 0.4, 0.7, 0.5)
		"spiky":
			_cap(b, 1.05)
			var spikes := [[80.0, 1, 0.0, 360.0], [62.0, 6, 0.0, 360.0], [44.0, 9, 0.0, 360.0], [22.0, 8, 70.0, 290.0]]
			for r: Array in spikes:
				var cnt: int = r[1]
				for i in cnt:
					var f := (float(i) + 0.5) / float(cnt)
					var th := deg_to_rad(lerpf(float(r[2]), float(r[3]), f) + rng.randf_range(-5, 5))
					var ph := deg_to_rad(float(r[0]) + rng.randf_range(-3.0, 3.0))
					var p := head_pt(th, ph, 1.0)
					var nrm := head_normal(p)
					_strand(b, rng, p, nrm, nrm * 1.0 + Vector3.UP * 0.2 + Vector3.BACK * 0.15, rng.randf_range(0.14, 0.2), 0.052, 0.0, 0.0, 0.0, 0.85, 3, 1.06, 0.41 if absf(wrapf(th, -PI, PI)) < 0.9 and float(r[0]) < 60.0 else -9.0)
		"sweep":
			_cap(b, 1.05)
			_clumps(b, rng, [[78.0, 3, 0, 360, 0.2, 0.26], [60.0, 6, 0, 360, 0.24, 0.3], [42.0, 6, 60, 300, 0.22, 0.28]], 0.088, 0.02, 0.28, 0.35, -9.0, false, 5, false)
			for k in 3:
				var th := deg_to_rad(lerpf(-24.0, 20.0, float(k) / 2.0))
				var p := head_pt(th, deg_to_rad(70.0 - float(k) * 3.0))
				var nrm := head_normal(p)
				_strand(b, rng, p, nrm, nrm * 0.2 + Vector3.FORWARD * -1.0 * 0.8 + Vector3.RIGHT * 0.7 + Vector3.DOWN * 0.25, 0.42 - float(k) * 0.03, 0.1, 0.02, 0.45, 0.0, 0.26, 6, 1.075, 0.405, false, nrm, 1.0, 3.0, 10)
			_clumps(b, rng, [[8.0, 4, 128, 232, 0.14, 0.2]], 0.07, 0.02, 0.28, 0.3, 0.08, false, 4, false)
		_:
			_cap(b, 1.03)
	return [b.mesh(), acc.mesh() if acc.tri_count() > 0 else null]

# ------------------------------------------------------------------ beards
static func beard(id: String) -> ArrayMesh:
	return cached("beard:" + id, func() -> ArrayMesh: return _beard(id))

static func _patch(b: HeroMesh, th_max: float, top_front: float, top_side: float, sc: float, ph_bottom := -88.0, cols := 24, rows := 8, ao := 0.85) -> void:
	# a skin-tight shell on the jaw. Left to right, bottom to the line where it stops.
	var pts := PackedVector3Array()
	var cl := PackedColorArray()
	var tm := deg_to_rad(th_max)
	for j in rows:
		var f := float(j) / float(rows - 1)
		for i in cols:
			var th := lerpf(-tm, tm, float(i) / float(cols - 1))
			var top := lerpf(top_front, top_side, smoothstep(55.0, 100.0, absf(rad_to_deg(th))))
			var ph := deg_to_rad(lerpf(ph_bottom, top, f))
			var s2 := sc + (0.0 if j > 0 else -0.03)
			pts.append(head_pt(th, ph, s2))
			var edge := minf(minf(f, 1.0 - f) * 4.0, minf(float(i), float(cols - 1 - i)) / 3.0)
			cl.append(Color(lerpf(0.7, 1.0, clampf(edge, 0.0, 1.0)) * ao, f * 0.6, 0.5, 1.0))
	# a patch has two open sides, so it needs no wrap: use grid with cols+? -> build quads by hand
	var start := b.v.size()
	b.v.append_array(pts)
	b.col.append_array(cl)
	for j in rows - 1:
		for i in cols - 1:
			var a0 := start + j * cols + i
			b._tri(a0, a0 + 1, a0 + cols, b.v[a0] - Vector3(0, HY, 0))
			b._tri(a0 + 1, a0 + cols + 1, a0 + cols, b.v[a0] - Vector3(0, HY, 0))

static func _jaw_sheet(b: HeroMesh, rng: RandomNumberGenerator, sx: float, w: float, length: float) -> void:
	# a solid carved shape from the sideburn along the jaw to the chin
	var p := head_pt(sx * deg_to_rad(86.0), deg_to_rad(-4.0))
	var nrm := head_normal(p)
	_strand(b, rng, p, nrm, Vector3(-sx * 0.35, -0.8, 0.75), length, w, 0.035, 0.0, 0.0, 0.3, 6, 1.06, -9.0, false, nrm, 1.0, 3.0, 10)

static func _beard(id: String) -> ArrayMesh:
	var b := HeroMesh.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("beard" + id)
	match id:
		"stubble":
			_patch(b, 105.0, -50.0, -12.0, 1.012, -88.0, 28, 8, 0.95)
		"moustache":
			_moustache(b, rng, 1.0)
		"goatee":
			_patch(b, 34.0, -56.0, -60.0, 1.04, -88.0, 12, 5)
			var p := head_pt(0.0, deg_to_rad(-74.0))
			_strand(b, rng, p, head_normal(p), Vector3(0, -1, 0.25), 0.11, 0.06, 0.012, 0.0, 0.0, 0.3, 4, 1.04, -9.0, false, head_normal(p), 1.0, 3.0, 10)
			_moustache(b, rng, 0.85)
		"full":
			_patch(b, 112.0, -50.0, 4.0, 1.045, -88.0, 32, 9)
			for sx: float in [-1.0, 1.0]: _jaw_sheet(b, rng, sx, 0.05, 0.3)
			var p := head_pt(0.0, deg_to_rad(-76.0))
			_strand(b, rng, p, head_normal(p), Vector3(0, -1, 0.3), 0.1, 0.07, 0.02, 0.0, 0.0, 0.3, 4, 1.05, -9.0, false, head_normal(p), 1.0, 3.0, 10)
			_moustache(b, rng, 1.0)
		"long":
			_patch(b, 112.0, -50.0, 4.0, 1.045, -88.0, 32, 9)
			for sx: float in [-1.0, 1.0]: _jaw_sheet(b, rng, sx, 0.05, 0.3)
			for k in 3:
				var th := deg_to_rad(lerpf(-20.0, 20.0, float(k) / 2.0))
				var p := head_pt(th, deg_to_rad(-72.0))
				_strand(b, rng, p, head_normal(p), Vector3(th * 0.4, -0.7, 0.8), 0.22 + (0.05 if k == 1 else 0.0), 0.07, 0.015, 0.2, 0.0, 0.25, 5, 1.05, -9.0, false, head_normal(p), 1.0, 3.0, 10)
			_moustache(b, rng, 1.1)
	return b.mesh()

static func _moustache(b: HeroMesh, rng: RandomNumberGenerator, k: float) -> void:
	for sx: float in [-1.0, 1.0]:
		var p := head_pt(sx * deg_to_rad(5.0), deg_to_rad(-31.0), 1.0)
		var nrm := head_normal(p)
		var pts: Array = [p - nrm * 0.02 + Vector3(sx * 0.0, 0, 0), p + nrm * 0.012]
		pts.append(p + nrm * 0.024 + Vector3(sx * 0.05, -0.006, -0.012) * k)
		pts.append(p + nrm * 0.02 + Vector3(sx * 0.1, -0.026, -0.04) * k)
		pts.append(p + nrm * 0.012 + Vector3(sx * 0.135, -0.056, -0.075) * k)
		b.tube(pts, PackedFloat32Array([0.034, 0.034, 0.03, 0.022, 0.006]), 0.6, 8, Vector3.UP, 2.4, rng.randf(), 0.8, true)

# ------------------------------------------------------------------ body
static func _body(id: String) -> Dictionary:
	return HeroLook.entry("bodies", id)

static func tunic(body: String) -> ArrayMesh:
	return cached("tunic:" + body, func() -> ArrayMesh: return _tunic(body))

static func _tunic(body: String) -> ArrayMesh:
	var bd := _body(body)
	var sw: float = bd.shoulder
	var wk: float = bd.waist
	var hk: float = bd.hem
	var cz: float = bd.chest_z
	var hip: float = bd.hip
	var b := HeroMesh.new()
	var hem := func(a: float) -> float: return lerpf(1.0, hk, smoothstep(-0.02, -0.2, a))
	var rows := [
		[-0.2, 0.2 * hip, 0.158, 0.7, 0.0, 1.0, 0.09, 9],
		[-0.162, 0.198 * hip, 0.157, 0.9, 1.0, 1.0, 0.07, 9],
		[-0.15, 0.196 * hip, 0.156, 0.92, 0.0, 0.0, 0.05, 9],
		[-0.1, 0.182 * hip, 0.148, 0.9, 0.0, 0.0, 0.03, 8],
		[-0.065, 0.17 * wk, 0.138 * cz, 0.72, 0.0, 0.0, 0.0, 0],
		[-0.02, 0.165 * wk, 0.135 * cz, 0.92, 0.0, 0.0, 0.0, 0],
		[0.1, 0.185 * sw, 0.14 * cz, 1.0, 0.0, 0.0, 0.0, 0],
		[0.24, 0.202 * sw, 0.146 * cz, 1.0, 0.0, 0.0, 0.0, 0],
		[0.33, 0.205 * sw, 0.135 * cz, 1.0, 0.0, 0.0, 0.0, 0],
		[0.37, 0.17 * sw, 0.12, 0.8, 0.0, 0.0, 0.0, 0],
		[0.4, 0.118, 0.098, 0.7, 0.0, 0.0, 0.0, 0],
		[0.41, 0.105, 0.09, 0.9, 1.0, 1.0, 0.0, 0],
		[0.425, 0.1, 0.086, 0.9, 1.0, 1.0, 0.0, 0],
	]
	var secs: Array = []
	for r: Array in rows:
		var a: float = r[0]
		var hm: float = hem.call(a)
		secs.append(_s(a, float(r[1]) * hm, float(r[2]) * hm, float(r[3]), float(r[4]), float(r[5]), 2.3, float(r[6]), int(r[7]), a * 9.0))
	b.loft(secs, 26, 1, true, true)
	return b.mesh()

static func leather(body: String) -> ArrayMesh:
	return cached("leather:" + body, func() -> ArrayMesh: return _leather(body))

static func _leather(body: String) -> ArrayMesh:
	var bd := _body(body)
	var wk: float = bd.waist
	var cz: float = bd.chest_z
	var b := HeroMesh.new()
	var bx := 0.18 * wk
	var bz := 0.15 * cz
	# belt
	b.loft([_s(-0.05, bx - 0.006, bz - 0.006, 0.7, 0.0, 0.0, 2.3), _s(-0.045, bx + 0.008, bz + 0.008, 0.9, 0.5, 0.0, 2.3), _s(0.03, bx + 0.008, bz + 0.008, 0.9, 0.5, 0.0, 2.3), _s(0.036, bx - 0.006, bz - 0.006, 0.7, 0.0, 0.0, 2.3)], 26, 1, true, true)
	# buckle
	b.loft([_s(bz + 0.004, 0.044, 0.033, 0.8, 0.0, 1.0, 3.2), _s(bz + 0.012, 0.044, 0.033, 1.0, 1.0, 1.0, 3.2), _s(bz + 0.02, 0.04, 0.03, 1.0, 1.0, 1.0, 3.2)], 14, 2, true, true, Transform3D(Basis(), Vector3(0, -0.005, 0)))
	b.loft([_s(bz + 0.02, 0.026, 0.019, 0.55, 0.0, 0.0, 3.0), _s(bz + 0.0235, 0.026, 0.019, 0.6, 0.0, 0.0, 3.0)], 12, 2, true, true, Transform3D(Basis(), Vector3(0, -0.005, 0)))
	# belt tail and a small pouch at the front left
	b.ball(Vector3(0.12, -0.085, bz - 0.005), 0.043, 0.05, 0.036, Basis(Vector3.BACK, 0.1), 12, 6, 2.2, 0.6, 1.0, 0.5)
	b.ball(Vector3(0.12, -0.045, bz + 0.002), 0.045, 0.018, 0.038, Basis(), 12, 4, 2.2, 0.8, 1.0, 0.5)
	b.ball(Vector3(0.12, -0.062, bz + 0.03), 0.01, 0.01, 0.006, Basis(), 8, 4, 2.0, 1.0, 1.0, 0.0, 1.0)
	# shoulder straps going over the shoulders to the belt, hugging the tunic
	for sx: float in [-1.0, 1.0]:
		var pts: Array = [Vector3(sx * 0.115, 0.4, -0.065), Vector3(sx * 0.14, 0.395, 0.0), Vector3(sx * 0.135, 0.37, 0.085), Vector3(sx * 0.115, 0.25, 0.125), Vector3(sx * 0.1, 0.1, 0.14), Vector3(sx * 0.09, -0.03, bz + 0.005)]
		b.tube(pts, PackedFloat32Array([0.0, 0.022, 0.022, 0.021, 0.02, 0.02]), 0.22, 8, Vector3.RIGHT * sx, 3.0, 0.0, 0.75, false)
		var pb: Array = [Vector3(sx * 0.115, 0.4, -0.065), Vector3(sx * 0.15, 0.38, -0.1), Vector3(sx * 0.10, 0.3, -0.142), Vector3(sx * 0.02, 0.16, -0.158), Vector3(sx * -0.06, 0.02, -0.15), Vector3(sx * -0.08, -0.04, -0.145)]
		b.tube(pb, PackedFloat32Array([0.021, 0.021, 0.02, 0.02, 0.02, 0.02]), 0.22, 8, Vector3.RIGHT * sx, 3.0, 0.0, 0.75, false)
	return b.mesh()

static func kite_cloth() -> ArrayMesh:
	return cached("kite_cloth", func() -> ArrayMesh:
		var b := HeroMesh.new()
		var kz := -0.285
		var xf := Transform3D(Basis(), Vector3(0, 0.2, kz))
		b.loft([_s(-0.012, 0.22, 0.28, 0.72, 0.0, 0.0, 1.15), _s(-0.004, 0.262, 0.33, 0.95, 0.5, 0.0, 1.15), _s(0.006, 0.262, 0.33, 1.0, 0.3, 0.0, 1.15), _s(0.014, 0.22, 0.28, 0.9, 0.0, 0.0, 1.15)], 32, 2, true, true, xf)
		# the emblem: a smaller red diamond on the outer side, and a long ribbon tail
		b.loft([_s(-0.014, 0.1, 0.13, 0.9, 0.0, 1.0, 1.15), _s(-0.02, 0.1, 0.13, 1.0, 0.0, 1.0, 1.15), _s(-0.022, 0.085, 0.11, 1.0, 0.0, 1.0, 1.15)], 24, 2, true, true, xf)
		b.tube([Vector3(0, -0.12, kz - 0.01), Vector3(0.05, -0.2, kz - 0.03), Vector3(-0.04, -0.28, kz - 0.05), Vector3(0.05, -0.36, kz - 0.06), Vector3(-0.02, -0.44, kz - 0.08)], PackedFloat32Array([0.035, 0.034, 0.03, 0.026, 0.012]), 0.12, 6, Vector3.BACK, 2.0, 0.0, 0.8, true)
		var m := b.mesh()
		return m)

static func scarf_ring() -> ArrayMesh:
	return cached("scarf_ring", func() -> ArrayMesh:
		var b := HeroMesh.new()
		var rows := 36
		var cols := 12
		var pts := PackedVector3Array()
		var cl := PackedColorArray()
		for j in rows:
			var al := TAU * float(j) / float(rows)
			var rad := Vector3(sin(al), 0, cos(al))
			var cen := Vector3(sin(al) * 0.152, 0.375 - 0.025 * maxf(cos(al), 0.0) + 0.012 * maxf(-cos(al), 0.0), cos(al) * 0.128)
			var knot := exp(-pow((al - 0.75) / 0.42, 2.0))
			var r := 0.05 + 0.024 * knot
			for i in cols:
				var t := TAU * float(i) / float(cols)
				var pp := cen + rad * (r * cos(t)) + Vector3.UP * (r * 0.9 * sin(t))
				pts.append(pp)
				cl.append(Color(0.6 + 0.4 * (0.5 + 0.5 * cos(t)) * (0.7 + 0.3 * sin(t + 1.0)), 0.0, 0.0, 1.0))
		b.grid_wrap(pts, cols, rows, cl, func(j: int) -> Vector3:
			var al2 := TAU * float(j) / float(rows)
			return Vector3(sin(al2) * 0.152, 0.37, cos(al2) * 0.128))
		return b.mesh())

static func scarf_tail(i: int) -> ArrayMesh:
	return cached("scarf_tail:%d" % i, func() -> ArrayMesh:
		var b := HeroMesh.new()
		var w0 := 0.062 - 0.007 * float(i)
		var w1 := 0.062 - 0.007 * float(i + 1)
		var last := i == 3
		var secs: Array = [_s(0.045, w0 * 0.7, 0.014, 0.75, 0.0, 0.0, 2.6), _s(0.03, w0, 0.016, 0.9, 0.0, 0.0, 2.6), _s(-0.1, (w0 + w1) * 0.5, 0.012, 1.0, 0.3, 0.0, 2.6, 0.2, 2, i * 1.3), _s(-0.19, w1, 0.011, 0.95, 0.5, 1.0 if last else 0.0, 2.6)]
		if last:
			secs = [_s(0.045, w0 * 0.7, 0.014, 0.75, 0.0, 0.0, 2.6), _s(0.03, w0, 0.016, 0.9, 0.0, 0.0, 2.6), _s(-0.07, (w0 + w1) * 0.5, 0.012, 1.0, 0.3, 0.0, 2.6, 0.2, 2, 1.0), _s(-0.1, w1, 0.011, 0.95, 0.6, 1.0, 2.6), _s(-0.125, w1, 0.011, 0.95, 0.6, 1.0, 2.6), _s(-0.14, w1, 0.011, 0.95, 0.6, 0.0, 2.6), _s(-0.2, w1 * 0.9, 0.01, 0.9, 0.5, 0.0, 2.6), _s(-0.235, w1 * 0.3, 0.008, 0.9, 0.5, 0.0, 2.6)]
		b.loft(secs, 12, 1, true, true)
		return b.mesh())

static func pelvis(body: String) -> ArrayMesh:
	return cached("pelvis:" + body, func() -> ArrayMesh:
		var bd := _body(body)
		var hip: float = bd.hip
		var b := HeroMesh.new()
		b.loft([_s(-0.07, 0.15 * hip, 0.11, 0.8, 0.0, 0.0, 2.3), _s(-0.02, 0.185 * hip, 0.13, 0.9, 0.0, 0.0, 2.3), _s(0.06, 0.185 * hip, 0.13, 1.0, 0.0, 0.0, 2.3), _s(0.13, 0.16, 0.115, 0.9, 0.0, 0.0, 2.3)], 20, 1, true, true)
		return b.mesh())

static func arm_up(body: String) -> ArrayMesh:
	return cached("arm_up:" + body, func() -> ArrayMesh:
		var bd := _body(body)
		var sw: float = bd.shoulder
		var b := HeroMesh.new()
		b.loft([_s(0.078, 0.03, 0.03, 0.9, 0.0, 0.0), _s(0.062, 0.066 * sw, 0.066 * sw, 1.0), _s(0.03, 0.077 * sw, 0.077 * sw, 1.0), _s(-0.08, 0.072 * sw, 0.072 * sw, 0.95, 0.0, 0.0, 2.0, 0.04, 4, 0.5), _s(-0.16, 0.064, 0.064, 0.78, 0.0, 0.0, 2.0, 0.09, 5, 1.0), _s(-0.2, 0.06, 0.06, 0.8), _s(-0.222, 0.032, 0.032, 0.7)], 16, 1, true, true)
		return b.mesh())

static func arm_low_sleeve() -> ArrayMesh:
	return cached("arm_low_sleeve", func() -> ArrayMesh:
		var b := HeroMesh.new()
		b.loft([_s(0.05, 0.03, 0.03, 0.75), _s(0.03, 0.056, 0.056, 0.85), _s(0.0, 0.07, 0.07, 0.95, 0.0, 0.0, 2.0, 0.06, 5, 0.3), _s(-0.04, 0.072, 0.072, 0.9, 0.0, 0.0, 2.0, 0.06, 5, 1.3), _s(-0.06, 0.07, 0.07, 0.8), _s(-0.064, 0.082, 0.082, 0.95, 1.0, 1.0), _s(-0.09, 0.083, 0.083, 1.0, 1.0, 1.0), _s(-0.096, 0.07, 0.07, 0.7, 0.0, 1.0)], 16, 1, true, true)
		return b.mesh())

static func forearm() -> ArrayMesh:
	return cached("forearm", func() -> ArrayMesh:
		var b := HeroMesh.new()
		b.loft([_s(-0.06, 0.05, 0.05, 0.7), _s(-0.1, 0.05, 0.048, 1.0), _s(-0.16, 0.044, 0.042, 1.0), _s(-0.2, 0.039, 0.037, 0.85), _s(-0.225, 0.03, 0.03, 0.8)], 12, 1, false, true)
		return b.mesh())

## An open hand hanging at the side. sx = +1 for the left hand (at +X), -1 for the right.
static func hand(sx: float) -> ArrayMesh:
	return cached("hand:%d" % int(sx), func() -> ArrayMesh:
		var b := HeroMesh.new()
		b.loft([_s(0.02, 0.03, 0.032, 0.85), _s(-0.015, 0.024, 0.042, 1.0), _s(-0.06, 0.02, 0.046, 1.0, 0.0, 0.0, 2.6), _s(-0.092, 0.016, 0.044, 0.95, 0.0, 0.0, 2.6), _s(-0.1, 0.008, 0.03, 0.9)], 12, 1, true, true)
		var zk := [0.03, 0.0105, -0.0105, -0.03]
		var ln := [0.88, 1.0, 0.95, 0.78]
		for i in 4:
			var z: float = zk[i]
			var s: float = ln[i]
			var pts: Array = [Vector3(0, -0.085, z), Vector3(-sx * 0.004, -0.115 * s - 0.0, z), Vector3(-sx * 0.016, -0.14 * s - 0.005, z), Vector3(-sx * 0.03, -0.152 * s - 0.01, z)]
			b.tube(pts, PackedFloat32Array([0.0125, 0.0118, 0.0108, 0.0085]), 0.95, 8, Vector3.RIGHT, 2.1, 0.0, 0.8, true)
		var th: Array = [Vector3(0, -0.025, 0.035), Vector3(-sx * 0.008, -0.055, 0.058), Vector3(-sx * 0.016, -0.085, 0.066), Vector3(-sx * 0.024, -0.1, 0.062)]
		b.tube(th, PackedFloat32Array([0.017, 0.0155, 0.0135, 0.0105]), 0.95, 8, Vector3.RIGHT, 2.1, 0.0, 0.8, true)
		return b.mesh())

## A fist around a grip that points along +Z, the same as the sword.
static func fist() -> ArrayMesh:
	return cached("fist", func() -> ArrayMesh:
		var b := HeroMesh.new()
		var cy := -0.055
		var cz := 0.02
		b.ball(Vector3(0, -0.02, 0.0), 0.04, 0.05, 0.045, Basis(), 12, 6, 2.0, 0.85, 1.0)
		# four fingers wrapped around the grip, one beside the other along Z
		var secs: Array = []
		var zs := [-0.036, -0.012, 0.012, 0.036]
		secs.append(_s(cz - 0.05, 0.018, 0.02, 0.8, 0.0, 0.0, 2.0, 0.0, 0, 0.0, 0.0, cy))
		for k in 4:
			var z: float = cz + zs[k] * 0.9
			secs.append(_s(z - 0.0105, 0.039, 0.039, 0.7, 0.0, 0.0, 2.0, 0.0, 0, 0.0, 0.0, cy))
			secs.append(_s(z, 0.046, 0.045, 1.0, 0.0, 0.0, 2.0, 0.0, 0, 0.0, 0.0, cy))
			secs.append(_s(z + 0.0105, 0.039, 0.039, 0.7, 0.0, 0.0, 2.0, 0.0, 0, 0.0, 0.0, cy))
		secs.append(_s(cz + 0.05, 0.018, 0.02, 0.8, 0.0, 0.0, 2.0, 0.0, 0, 0.0, 0.0, cy))
		b.loft(secs, 14, 2, true, true)
		b.tube([Vector3(0.0, -0.02, cz - 0.03), Vector3(0.012, -0.035, cz + 0.0), Vector3(0.02, -0.06, cz + 0.03), Vector3(0.012, -0.085, cz + 0.045)], PackedFloat32Array([0.017, 0.016, 0.0145, 0.012]), 0.95, 8, Vector3.RIGHT, 2.1, 0.0, 0.8, true)
		return b.mesh())

static func thigh(body: String) -> ArrayMesh:
	return cached("thigh:" + body, func() -> ArrayMesh:
		var bd := _body(body)
		var lk: float = bd.leg
		var b := HeroMesh.new()
		b.loft([_s(0.1, 0.05 * lk, 0.05 * lk, 0.8), _s(0.075, 0.105 * lk, 0.1 * lk, 0.9), _s(0.0, 0.112 * lk, 0.105 * lk, 1.0), _s(-0.1, 0.102 * lk, 0.098 * lk, 0.95, 0.0, 0.0, 2.0, 0.05, 5, 0.3), _s(-0.19, 0.094 * lk, 0.092 * lk, 0.78, 0.0, 0.0, 2.0, 0.09, 6, 1.1), _s(-0.25, 0.092 * lk, 0.09 * lk, 0.8), _s(-0.278, 0.06 * lk, 0.06 * lk, 0.7)], 16, 1, true, true)
		return b.mesh())

static func shin_trousers(body: String) -> ArrayMesh:
	return cached("shin_tr:" + body, func() -> ArrayMesh:
		var bd := _body(body)
		var lk: float = bd.leg
		var b := HeroMesh.new()
		b.loft([_s(0.05, 0.05 * lk, 0.05 * lk, 0.75), _s(0.03, 0.09 * lk, 0.09 * lk, 0.85), _s(-0.01, 0.098 * lk, 0.098 * lk, 1.0, 0.0, 0.0, 2.0, 0.05, 5, 0.6), _s(-0.05, 0.107 * lk, 0.107 * lk, 1.0, 0.0, 0.0, 2.0, 0.08, 6, 1.2), _s(-0.085, 0.098 * lk, 0.098 * lk, 0.7), _s(-0.115, 0.08, 0.08, 0.45)], 16, 1, true, true)
		return b.mesh())

static func boot_shaft() -> ArrayMesh:
	return cached("boot_shaft", func() -> ArrayMesh:
		var b := HeroMesh.new()
		# folded top (second colour), then the shaft down to the ankle
		b.loft([_s(-0.07, 0.082, 0.082, 0.7, 0.5), _s(-0.078, 0.093, 0.093, 0.95, 1.0, 1.0), _s(-0.118, 0.095, 0.095, 1.0, 1.0, 1.0), _s(-0.128, 0.086, 0.086, 0.55, 0.3, 1.0), _s(-0.14, 0.078, 0.078, 0.75, 0.6), _s(-0.2, 0.07, 0.072, 0.95, 0.3, 0.0, 2.0, 0.03, 3, 0.7), _s(-0.245, 0.074, 0.078, 0.8)], 16, 1, true, true)
		return b.mesh())

static func foot() -> ArrayMesh:
	return cached("foot", func() -> ArrayMesh:
		var b := HeroMesh.new()
		var bot := -0.115
		var rows := [
			[-0.1, 0.05, 0.05], [-0.085, 0.064, 0.066], [-0.04, 0.072, 0.074], [0.03, 0.076, 0.062], [0.09, 0.076, 0.05], [0.15, 0.066, 0.04], [0.2, 0.048, 0.03], [0.225, 0.028, 0.019],
		]
		var secs: Array = []
		for r: Array in rows:
			var ry: float = r[2]
			secs.append(_s(float(r[0]), float(r[1]), ry, 0.9, 0.35, 0.0, 3.0, 0.0, 0, 0.0, 0.0, bot + ry))
		b.loft(secs, 16, 2, true, true)
		# sole
		var ss: Array = []
		for r: Array in rows:
			var k: float = 0.82 if float(r[0]) > 0.19 else 1.0
			ss.append(_s(float(r[0]) + 0.004, float(r[1]) + 0.008, 0.016, 0.6, 0.4, 1.0, 3.5, 0.0, 0, 0.0, 0.0, bot + 0.012))
		b.loft(ss, 16, 2, true, true)
		return b.mesh())

# ------------------------------------------------------------------ sword
static func blade() -> ArrayMesh:
	return cached("blade", func() -> ArrayMesh:
		var b := HeroMesh.new()
		b.loft([_s(0.15, 0.0095, 0.036, 0.9, 0.0, 0.0, 1.5), _s(0.2, 0.012, 0.045, 1.0, 0.0, 0.0, 1.5), _s(0.85, 0.01, 0.042, 1.0, 0.0, 0.0, 1.5), _s(0.95, 0.0085, 0.032, 1.0, 0.0, 0.0, 1.5), _s(1.02, 0.005, 0.015, 1.0, 0.0, 0.0, 1.5), _s(1.055, 0.001, 0.002, 1.0, 0.0, 0.0, 1.5)], 12, 2, true, true)
		return b.mesh())

static func hilt() -> ArrayMesh:
	return cached("hilt", func() -> ArrayMesh:
		var b := HeroMesh.new()
		# wrapped grip
		var g: Array = []
		for k in 13:
			var a := -0.1 + 0.02 * float(k) + 0.0
			g.append(_s(a, 0.021 + (0.003 if k % 2 == 0 else 0.0), 0.021 + (0.003 if k % 2 == 0 else 0.0), 0.65 if k % 2 == 1 else 1.0, 0.5 if k % 2 == 0 else 0.0, 0.0, 2.0))
		b.loft(g, 10, 2, true, true)
		# guard along Y with curled ends, and a pommel
		b.loft([_s(-0.13, 0.0, 0.0, 1.0, 1.0, 1.0), _s(-0.12, 0.016, 0.022, 1.0, 1.0, 1.0, 2.0), _s(-0.09, 0.013, 0.02, 1.0, 1.0, 1.0), _s(-0.03, 0.017, 0.028, 1.0, 1.0, 1.0), _s(0.03, 0.017, 0.028, 1.0, 1.0, 1.0), _s(0.09, 0.013, 0.02, 1.0, 1.0, 1.0), _s(0.12, 0.016, 0.022, 1.0, 1.0, 1.0), _s(0.13, 0.0, 0.0, 1.0, 1.0, 1.0)], 10, 1, true, true, Transform3D(Basis(), Vector3(0, 0, 0.14)))
		b.ball(Vector3(0, 0, -0.125), 0.03, 0.03, 0.026, Basis(), 12, 6, 2.0, 0.9, 1.0, 1.0, 1.0)
		return b.mesh())
