class_name HeroMesh
extends RefCounted
## Little mesh builder for the hero. Smooth lofts (rings of superellipses along an axis), tubes along a curve
## (hair clumps, fingers), blobs and grids. Everything lands in one ArrayMesh so a part is one draw call.
## Vertex colour: R = soft darkening (1 bright .. 0 dark), G = wear / tip / blush, B = second colour / tone.
## Godot front faces are clockwise, so every triangle is wound by looking at which way "outside" is.

var v := PackedVector3Array()
var col := PackedColorArray()
var idx := PackedInt32Array()

static func spow(x: float, p: float) -> float:
	return signf(x) * pow(absf(x), p)

## One ring of a loft: a = position on the axis, radii rx and ry, offset ox/oy, squareness e (1 diamond, 2 round, 4 boxy),
## ao/wear/mix = vertex colour, fa/fk/fph = vertical folds (amount, count, phase).
static func sec(a: float, rx: float, ry: float, ox := 0.0, oy := 0.0, e := 2.0, ao := 1.0, wear := 0.0, mix := 0.0, fa := 0.0, fk := 0, fph := 0.0) -> PackedFloat32Array:
	return PackedFloat32Array([a, rx, ry, ox, oy, e, ao, wear, mix, fa, float(fk), fph])

func tri_count() -> int:
	return idx.size() / 3

# one triangle, wound clockwise as seen from the side `outward` points to
func _tri(a: int, b: int, c: int, outward: Vector3) -> void:
	var n := (v[b] - v[a]).cross(v[c] - v[a])
	if n.length_squared() < 1e-14: return
	if n.dot(outward) > 0.0:
		idx.append_array([a, c, b])
	else:
		idx.append_array([a, b, c])

## Loft rings along an axis (0 = x, 1 = y, 2 = z). Returns the first vertex index.
func loft(secs: Array, n := 20, axis := 1, cap0 := true, cap1 := true, xf := Transform3D.IDENTITY) -> int:
	var start := v.size()
	var m := secs.size()
	var centers: Array[Vector3] = []
	for j in m:
		var s: PackedFloat32Array = secs[j]
		var a := s[0]
		var ctr := _at(axis, a, s[3], s[4], xf)
		centers.append(ctr)
		for i in n:
			var t := TAU * float(i) / float(n)
			var f := 1.0 + s[9] * sin(s[10] * t + s[11])
			var valley := 0.0
			if s[9] != 0.0: valley = 0.5 - 0.5 * sin(s[10] * t + s[11])
			var u := s[1] * spow(sin(t), 2.0 / s[5]) * f + s[3]
			var w := s[2] * spow(cos(t), 2.0 / s[5]) * f + s[4]
			v.append(_at(axis, a, u, w, xf))
			col.append(Color(s[6] * (1.0 - 0.45 * valley), s[7], s[8], 1.0))
	for j in m - 1:
		for i in n:
			var i2 := (i + 1) % n
			var a0 := start + j * n + i
			var b0 := start + j * n + i2
			var c0 := start + (j + 1) * n + i
			var d0 := start + (j + 1) * n + i2
			var out := v[a0] - centers[j]
			_tri(a0, b0, c0, out)
			_tri(b0, d0, c0, v[b0] - centers[j])
	if cap0: _cap(start, n, centers[0], centers[0] - centers[m - 1])
	if cap1: _cap(start + (m - 1) * n, n, centers[m - 1], centers[m - 1] - centers[0])
	return start

func _at(axis: int, a: float, u: float, w: float, xf: Transform3D) -> Vector3:
	var p: Vector3
	match axis:
		0: p = Vector3(a, w, u)
		2: p = Vector3(u, w, a)
		_: p = Vector3(u, a, w)
	return xf * p

# a crisp flat end: a copy of the ring plus a centre point
func _cap(ring: int, n: int, ctr: Vector3, outward: Vector3) -> void:
	var s0 := v.size()
	for i in n:
		v.append(v[ring + i])
		col.append(col[ring + i])
	v.append(ctr)
	col.append(col[ring])
	for i in n:
		_tri(s0 + i, s0 + (i + 1) % n, s0 + n, outward)

## A lumpy ball: radii rx, ry, rz at `at`, turned by `basis`.
func ball(at: Vector3, rx: float, ry: float, rz: float, basis := Basis.IDENTITY, n := 12, rings := 7, e := 2.0, ao0 := 0.7, ao1 := 1.0, wear := 0.0, mix := 0.0) -> void:
	var secs: Array = []
	for k in rings:
		var f := float(k) / float(rings - 1)
		var ph := lerpf(-PI * 0.5, PI * 0.5, f)
		secs.append(sec(ry * sin(ph), rx * maxf(cos(ph), 0.0), rz * maxf(cos(ph), 0.0), 0.0, 0.0, e, lerpf(ao0, ao1, f), wear, mix))
	loft(secs, n, 1, false, false, Transform3D(basis, at))

## A tube along a path. rad = radius per point, flat = thickness vs width, nref = which way the flat side faces at the start.
## tone goes in blue (hair: random tone per clump). Colours: R = soft dark at the root, G = 0 at the root .. 1 at the tip.
func tube(pts: Array, rad: PackedFloat32Array, flat := 0.6, n := 8, nref := Vector3.UP, e := 2.4, tone := 0.0, ao_root := 0.55, round_tip := true) -> void:
	var m := pts.size()
	if m < 2: return
	var start := v.size()
	var nn: Vector3 = nref
	var tg0: Vector3 = (pts[1] as Vector3 - pts[0] as Vector3).normalized()
	nn = (nn - tg0 * nn.dot(tg0))
	if nn.length() < 0.01: nn = tg0.cross(Vector3.RIGHT)
	nn = nn.normalized()
	var last_t := tg0
	for j in m:
		var tg: Vector3
		if j == 0: tg = tg0
		elif j == m - 1: tg = ((pts[j] as Vector3) - (pts[j - 1] as Vector3)).normalized()
		else: tg = ((pts[j + 1] as Vector3) - (pts[j - 1] as Vector3)).normalized()
		nn = (nn - tg * nn.dot(tg))
		if nn.length() < 0.001: nn = tg.cross(Vector3.RIGHT)
		nn = nn.normalized()
		var bb := tg.cross(nn)
		last_t = tg
		var f := float(j) / float(m - 1)
		var r := rad[j]
		var ao := lerpf(ao_root, 1.0, clampf(f * 2.5, 0.0, 1.0))
		for i in n:
			var t := TAU * float(i) / float(n)
			var p: Vector3 = (pts[j] as Vector3) + bb * (r * spow(cos(t), 2.0 / e)) + nn * (r * flat * spow(sin(t), 2.0 / e))
			v.append(p)
			col.append(Color(ao, f, tone, 0.5 + 0.5 * cos(t)))     # alpha = across the ribbon (0..1), the hair shader carves grooves with it
	for j in m - 1:
		for i in n:
			var i2 := (i + 1) % n
			var a0 := start + j * n + i
			var b0 := start + j * n + i2
			var c0 := start + (j + 1) * n + i
			var d0 := start + (j + 1) * n + i2
			_tri(a0, b0, c0, v[a0] - (pts[j] as Vector3))
			_tri(b0, d0, c0, v[b0] - (pts[j] as Vector3))
	# the root end is closed, the tip is closed with a small round point
	var cs := v.size()
	for i in n:
		v.append(v[start + i])
		col.append(col[start + i])
	v.append(pts[0])
	col.append(col[start])
	for i in n: _tri(cs + i, cs + (i + 1) % n, cs + n, -tg0)
	var ls := start + (m - 1) * n
	var ts := v.size()
	for i in n:
		v.append(v[ls + i])
		col.append(col[ls + i])
	v.append((pts[m - 1] as Vector3) + last_t * rad[m - 1] * (0.55 if round_tip else 0.0))
	col.append(col[ls])
	for i in n: _tri(ts + i, ts + (i + 1) % n, ts + n, last_t)

## A grid of points, cols wrap around. pts is row after row (cols points per row). `ctr` tells where "inside" is.
func grid(pts: PackedVector3Array, cols: int, rows: int, cols_ao: PackedColorArray, ctr: Vector3) -> void:
	var start := v.size()
	v.append_array(pts)
	col.append_array(cols_ao)
	for j in rows - 1:
		for i in cols:
			var i2 := (i + 1) % cols
			var a0 := start + j * cols + i
			var b0 := start + j * cols + i2
			var c0 := start + (j + 1) * cols + i
			var d0 := start + (j + 1) * cols + i2
			_tri(a0, b0, c0, v[a0] - ctr)
			_tri(b0, d0, c0, v[b0] - ctr)

## Same for a torus-like grid that wraps in both directions (rings of a scarf).
func grid_wrap(pts: PackedVector3Array, cols: int, rows: int, cols_ao: PackedColorArray, ctr_of_row: Callable) -> void:
	var start := v.size()
	v.append_array(pts)
	col.append_array(cols_ao)
	for j in rows:
		var j2 := (j + 1) % rows
		var c: Vector3 = ctr_of_row.call(j)
		for i in cols:
			var i2 := (i + 1) % cols
			var a0 := start + j * cols + i
			var b0 := start + j * cols + i2
			var c0 := start + j2 * cols + i
			var d0 := start + j2 * cols + i2
			_tri(a0, b0, c0, v[a0] - c)
			_tri(b0, d0, c0, v[b0] - c)

func mesh() -> ArrayMesh:
	var nrm := PackedVector3Array()
	nrm.resize(v.size())
	for k in range(0, idx.size(), 3):
		var a := idx[k]
		var b := idx[k + 1]
		var c := idx[k + 2]
		var fn := (v[c] - v[a]).cross(v[b] - v[a])        # clockwise triangles: this points out
		nrm[a] += fn
		nrm[b] += fn
		nrm[c] += fn
	for i in nrm.size(): nrm[i] = nrm[i].normalized()
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am
