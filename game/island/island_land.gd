class_name IslandLand
extends RefCounted
## The blocks of one island and how they become meshes. No nodes in here, so most of it runs on many threads.
## Same seed, same island. Blocks are bytes in one long list, going up first, then x, then z.

const SIDE := 224                 # blocks across the whole box
const HIGH := 176
const LOW := -120                 # y of the lowest layer
const HALF := SIDE / 2
const C := 16
const COLS := SIDE / C
const FLOORS := HIGH / C
const AIR := 0
const TRUNK := 15                 # solid, but a tree model is drawn instead of a block
const P := 18                     # a chunk with one block of its neighbours around it

var info: Dictionary
var blocks := PackedByteArray()
var light := PackedByteArray()    # 0 to 15, how much sky reaches an air block
var top := PackedInt32Array()     # highest ground per column, before digging
var trees: Array = []             # {at: Vector3i, kind, size, turn}
var houses: Array = []
var _n := FastNoiseLite.new()
var _n2 := FastNoiseLite.new()
var _cave := FastNoiseLite.new()
var _cave2 := FastNoiseLite.new()
var _hall := FastNoiseLite.new()
var _worm: Array = []             # [x, y, z, r] balls cut out of the ground: the way down
var _flat: Array = []
var _roads: Array = []

static func at(x: int, y: int, z: int) -> int:
	return ((z + HALF) * SIDE + x + HALF) * HIGH + y - LOW

static func inside(x: int, y: int, z: int) -> bool:
	return x >= -HALF and x < HALF and z >= -HALF and z < HALF and y >= LOW and y < LOW + HIGH

func block(x: int, y: int, z: int) -> int:
	return blocks[at(x, y, z)] if inside(x, y, z) else AIR

func lit(x: int, y: int, z: int) -> int:
	return light[at(x, y, z)] if inside(x, y, z) else 15

func ground(x: int, z: int) -> int:             # y of the first free spot above the ground
	if absi(x) >= HALF or absi(z) >= HALF: return LOW
	return top[(z + HALF) * SIDE + x + HALF] + 1

# ---------- making it ----------
func make(d: Dictionary) -> void:
	info = d
	var s := int(d.seed)
	for n: Array in [[_n, 0.011, 0], [_n2, 0.045, 1], [_cave, 0.028, 2], [_cave2, 0.028, 3], [_hall, 0.022, 4]]:
		n[0].seed = s * 100 + n[2]
		n[0].frequency = n[1]
		n[0].noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n[0].fractal_type = FastNoiseLite.FRACTAL_NONE
	for k: String in ["spawn", "village", "portal", "cave"]: _flat.append([float(d[k][0]), float(d[k][1]), {"spawn": 7.0, "village": 19.0, "portal": 10.0, "cave": 4.0}[k], 0.0])
	for f: Array in _flat: f[3] = roundf(_raw(f[0], f[1]))
	for r: Array in d.roads:
		# one even slope from end to end, flat near both ends, so every road can be walked
		var long := 0.0
		for i in r.size() - 1: long += Vector2(r[i][0], r[i][1]).distance_to(Vector2(r[i + 1][0], r[i + 1][1]))
		var h0 := _level(Vector2(r[0][0], r[0][1]))
		var h1 := _level(Vector2(r[-1][0], r[-1][1]))
		var gone := 0.0
		var made: Array = []
		for i in r.size() - 1:
			var a := Vector2(r[i][0], r[i][1])
			var b := Vector2(r[i + 1][0], r[i + 1][1])
			var l := a.distance_to(b)
			made.append([a, b, lerpf(h0, h1, clampf((gone - 4.0) / (long - 16.0), 0, 1)), lerpf(h0, h1, clampf((gone + l - 4.0) / (long - 16.0), 0, 1))])
			gone += l
		_roads.append_array(made)
	_dig_the_way_down()
	var rows: Array = []
	rows.resize(SIDE)
	var tops: Array = []
	tops.resize(SIDE)
	var lights: Array = []
	lights.resize(SIDE)
	var lock := Mutex.new()
	var job := WorkerThreadPool.add_group_task(func(i: int) -> void:
		var out := _row(i - HALF)
		lock.lock()
		rows[i] = out[0]
		lights[i] = out[1]
		tops[i] = out[2]
		lock.unlock(), SIDE, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(job)
	for i in SIDE:
		blocks.append_array(rows[i])
		light.append_array(lights[i])
		top.append_array(tops[i])
	_build_village()
	_plant()
	_spread_light()

func _level(p: Vector2) -> float:                # roads start and end on flat places or on another road
	for rd: Array in _roads:
		var q := _road_spot(p, rd)
		if q.x < 0.5: return q.y
	for f: Array in _flat:
		if p.distance_to(Vector2(f[0], f[1])) < f[2]: return f[3]
	return _raw(p.x, p.y)

func _raw(x: float, z: float) -> float:
	var h := 3.0 + _n.get_noise_2d(x, z) * 6.0 + _n2.get_noise_2d(x, z) * 1.2
	for k: Array in info.hills:
		var r := Vector2(x - k[0], z - k[1]).length() / float(k[3])
		h += float(k[2]) * exp(-r * r * 1.6) * (1.0 + 0.25 * _n2.get_noise_2d(x * 0.6, z * 0.6))
	var step := 4.0                                  # plateaus with cliffs and slopes between them
	var f := fposmod(h / step, 1.0)
	return (floorf(h / step) + smoothstep(0.5, 1.0, f)) * step

static func _road_spot(p: Vector2, r: Array) -> Vector2:   # x: how far away, y: height there
	var ab: Vector2 = r[1] - r[0]
	var t := clampf((p - (r[0] as Vector2)).dot(ab) / ab.length_squared(), 0, 1)
	return Vector2(p.distance_to((r[0] as Vector2) + ab * t), lerpf(r[2], r[3], t))

func _dig_the_way_down() -> void:
	# A tunnel you can walk: it winds down from the cave mouth through every level and out of the bottom room.
	var c: Array = info.cave
	var p := Vector3(c[0], float(_flat[3][3]) + 1.5, c[1])
	var turn := 2.6
	var rng := RandomNumberGenerator.new()
	rng.seed = int(info.seed) + 7
	var left := 250
	while p.y > -80.0 and left > 0:
		left -= 1
		_worm.append([p.x, p.y, p.z, rng.randf_range(2.3, 3.1)])
		turn += rng.randf_range(-0.16, 0.30)
		var out := Vector2(p.x, p.z)
		if out.length() > 50.0 * (1.0 + p.y / 125.0): turn = lerp_angle(turn, atan2(-p.z, -p.x), 0.45)     # never out through the side
		var halls := [-18.0, -38.0, -60.0, -78.0]
		for h: float in halls:
			if absf(p.y - h) < 0.6: _worm.append([p.x, p.y + 3.0, p.z, rng.randf_range(8.0, 12.0)])
		p += Vector3(cos(turn) * 1.5, -0.62, sin(turn) * 1.5)

func _row(z: int) -> Array:
	var out := PackedByteArray()
	out.resize(SIDE * HIGH)
	var li := PackedByteArray()
	li.resize(SIDE * HIGH)
	li.fill(15)
	var tops := PackedInt32Array()
	tops.resize(SIDE)
	tops.fill(LOW)
	var near: Array = _worm.filter(func(w: Array) -> bool: return absf(w[2] - z) < w[3])
	var deep := float(info.deep)
	var wide := float(info.across) * 0.5
	for ix in SIDE:
		var x := ix - HALF
		var p := Vector2(x, z)
		var edge := wide - 7.0 + _n.get_noise_2d(x * 1.7 + 500.0, z * 1.7) * 11.0 + _n2.get_noise_2d(x, z) * 2.0
		var r := p.length() / edge
		if r >= 1.0: continue
		var h := _raw(x, z)
		for f: Array in _flat:
			h = lerpf(f[3], h, smoothstep(float(f[2]), float(f[2]) + 9.0, p.distance_to(Vector2(f[0], f[1]))))
		var road := 99.0
		for rd: Array in _roads:
			var q := _road_spot(p, rd)
			if q.x < 10.0: h = lerpf(q.y, h, smoothstep(2.4, 10.0, q.x))
			road = minf(road, q.x)
		var pond := p.distance_to(Vector2(info.pond[0], info.pond[1])) + _n2.get_noise_2d(x * 2.0, z * 2.0) * 2.5
		if pond < 15.0: h = lerpf(0.0, h, smoothstep(8.0, 15.0, pond))
		if pond < 8.0: h = -2.0 if pond < 6.5 else -1.0
		var hi := int(roundf(h))
		var rock := _n2.get_noise_2d(x * 0.7 + 90.0, z * 0.7)
		var teeth := absf(_n2.get_noise_2d(x * 1.5, z * 1.5 + 300.0)) * 13.0 * (1.0 - r * 0.6)
		var lo := maxi(LOW + 2, int(-5.0 - deep * pow(1.0 - r * r, 0.85) * (0.92 + 0.16 * _n.get_noise_2d(x * 2.0, z * 2.0)) - teeth + 8.0))
		lo = mini(lo, hi - 3)
		tops[ix] = hi
		var base := ix * HIGH - LOW
		var skin := 2 + int(2.0 * absf(rock) + 1.5)
		var steep := absf(_raw(x + 1, z) - _raw(x - 1, z)) + absf(_raw(x, z + 1) - _raw(x, z - 1)) > 3.4 and road > 4.0
		for y in range(lo, hi + 1):
			var deepness := hi - y
			var b := 4
			if deepness == 0: b = 4 if steep and rock > 0.0 else 1
			elif deepness <= skin: b = 14 if y < 1 and rock < -0.35 else 2
			elif deepness < 11 and _n2.get_noise_3d(x, y * 2.2, z) > 0.3: b = 3
			elif y < -44 + rock * 6.0: b = 5
			if y - lo < 4 + int(rock * 3.0) and deepness > 4: b = 13
			if pond < 9.5 and deepness < 2: b = 6
			if road < 1.7 and deepness == 0: b = 7
			if deepness > 8 and b != 1:
				var a := _cave.get_noise_3d(x, y * 1.7, z)
				if absf(a) < 0.085 and absf(_cave2.get_noise_3d(x, y * 1.7, z)) < 0.10 and y > lo + 3: b = AIR
				elif y < -42 and y > lo + 6 and _hall.get_noise_3d(x, y * 1.9, z) > 0.52: b = AIR
				elif b != 13 and hash(Vector3i(x >> 1, y >> 1, z >> 1)) % 140 < 2 + (2 if y < -44 else 0): b = 12
			out[base + y] = b
		for w: Array in near:
			var flat: float = (w[0] - x) * (w[0] - x) + (w[2] - z) * (w[2] - z)
			var rr: float = w[3] * w[3] - flat
			if rr <= 0.0: continue
			var up := sqrt(rr)
			var floor_y := maxi(int(ceilf(w[1] - minf(up, w[3] * 0.55))), lo + 3)      # flat floors
			for y in range(floor_y, mini(int(w[1] + up), hi + 8) + 1): out[base + y] = AIR
		var t := hi
		while t > lo and out[base + t] == AIR: t -= 1
		tops[ix] = t
		for y in range(lo, t + 1): li[base + y] = 0
		for y in range(LOW, lo): li[base + y] = 9                   # under the island: light from the clouds
	return [out, li, tops]

func put(x: int, y: int, z: int, b: int) -> void:
	if inside(x, y, z): blocks[at(x, y, z)] = b

func _build_village() -> void:
	var v: Array = info.village
	var rng := RandomNumberGenerator.new()
	rng.seed = int(info.seed) + 3
	for h: Array in [[-12, -9, 7, 6, 0], [-4, -18, 8, 6, 0], [-15, 5, 6, 7, 1], [14, -4, 6, 6, 2], [-3, 13, 6, 6, 2]]:
		_house(int(v[0]) + h[0], int(v[1]) + h[1], h[2], h[3], h[4], int(_flat[1][3]) + 1, rng)
	# a wooden frame and lamp posts show where the caves start
	var my := int(_flat[3][3])
	for dz: int in [-3, 3]:
		for y in range(my + 1, my + 5): put(int(info.cave[0]) - 1, y, int(info.cave[1]) + dz, 9)
	for dz in range(-3, 4): put(int(info.cave[0]) - 1, my + 5, int(info.cave[1]) + dz, 8)
	# an old stone ring of steps around the portal place
	var pc: Array = info.portal
	var py := int(_flat[2][3])
	for x in range(-9, 10):
		for z in range(-9, 10):
			var r := Vector2(x, z).length()
			if r < 9.2: put(int(pc[0]) + x, py, int(pc[1]) + z, 11 if r > 7.4 or int(r) % 3 == 0 else 7)

func _house(x0: int, z0: int, w: int, d: int, side: int, y0: int, rng: RandomNumberGenerator) -> void:
	houses.append([x0, z0, w, d, y0])
	for x in range(-1, w + 1):
		for z in range(-1, d + 1):
			for y in range(0, 9): put(x0 + x, y0 + y, z0 + z, AIR)
			put(x0 + x, y0 - 1, z0 + z, 11 if x >= 0 and x < w and z >= 0 and z < d else 7)
	for y in 4:
		for x in w:
			for z in d:
				if x > 0 and x < w - 1 and z > 0 and z < d - 1: continue
				var corner := (x == 0 or x == w - 1) and (z == 0 or z == d - 1)
				var b := 9 if corner else (11 if y == 0 else 8)
				var mx := w / 2
				var mz := d / 2
				var door := (side == 0 and z == d - 1 and x == mx) or (side == 1 and x == w - 1 and z == mz) or (side == 2 and z == 0 and x == mx)
				if door and y < 3: b = AIR
				elif y == 2 and not corner and not door and (x == mx or z == mz): b = AIR
				put(x0 + x, y0 + y, z0 + z, b)
	var along := w >= d                                  # the roof ridge runs the long way
	var half := (d if along else w) / 2 + 1
	for i in half + 1:
		for a in range(-1, (w if along else d) + 1):
			for b: int in [-1 + i, (d if along else w) - i]:
				var x := a if along else b
				var z := b if along else a
				put(x0 + x, y0 + 3 + i, z0 + z, 10)
				var gable: bool = a == 0 or a == (w if along else d) - 1
				if gable and i > 0:
					for k in range(mini(-1 + i, (d if along else w) - i) + 1, maxi(-1 + i, (d if along else w) - i)):
						put(x0 + (a if along else k), y0 + 3 + i, z0 + (k if along else a), 8)

func _plant() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(info.seed) + 11
	var taken: Array = []
	for i in 5200:
		var x := rng.randi_range(-98, 98)
		var z := rng.randi_range(-98, 98)
		var y := ground(x, z)
		if y < 0 or block(x, y - 1, z) != 1 or block(x, y, z) != AIR: continue
		var p := Vector2(x, z)
		var wood := _n.get_noise_2d(x * 2.2 + 40.0, z * 2.2)
		if rng.randf() > 0.06 + maxf(0.0, wood) * 1.6: continue
		var ok := true
		for f: Array in _flat:
			if p.distance_to(Vector2(f[0], f[1])) < float(f[2]) + (9.0 if f == _flat[2] else 2.0): ok = false
		for rd: Array in _roads:
			if _road_spot(p, rd).x < 4.5: ok = false
		for t: Vector2 in taken:
			if t.distance_squared_to(p) < 17.0: ok = false; break
		if not ok: continue
		taken.append(p)
		var big := rng.randf_range(0.8, 1.35)
		trees.append({"at": Vector3i(x, y, z), "kind": rng.randi() % 3 if wood > 0.2 else rng.randi() % 2, "size": big, "turn": rng.randf() * TAU})
		for k in int(3.0 * big): put(x, y + k, z, TRUNK)

## Daylight walks into caves and gets weaker with every block.
func _spread_light() -> void:
	var todo := PackedInt32Array()
	var steps := [1, -1, HIGH, -HIGH, SIDE * HIGH, -SIDE * HIGH]
	var last := blocks.size()
	for w: Array in _worm:                                # the only ways in at the start are around the tunnel and the houses
		if w[1] < -20.0: continue
		var r := int(w[3]) + 1
		for x in range(int(w[0]) - r, int(w[0]) + r + 1):
			for z in range(int(w[2]) - r, int(w[2]) + r + 1):
				for y in range(int(w[1]) - r, int(w[1]) + r + 1):
					if inside(x, y, z) and light[at(x, y, z)] == 15 and blocks[at(x, y, z)] == AIR: todo.append(at(x, y, z))
	for h: Array in houses:
		for x in range(-2, int(h[2]) + 2):
			for z in range(-2, int(h[3]) + 2):
				var roofed := false
				for y in range(9, -1, -1):
					var i := at(h[0] + x, h[4] + y, h[1] + z)
					if blocks[i] != AIR: roofed = true
					light[i] = 0 if roofed else 15
					if not roofed: todo.append(i)
	_flow(todo, steps, last)

func _flow(todo: PackedInt32Array, steps: Array, last: int) -> void:
	var k := 0
	while k < todo.size():
		var i := todo[k]
		k += 1
		var l := light[i] - 1
		if l <= 0: continue
		for s: int in steps:
			var j := i + s
			if j < 0 or j >= last or light[j] >= l: continue
			var b := blocks[j]
			if b != AIR and b != TRUNK: continue
			light[j] = l
			todo.append(j)

## Changes one block while playing. Returns the chunks that need a new mesh.
func change(x: int, y: int, z: int, b: int) -> Array[Vector3i]:
	blocks[at(x, y, z)] = b
	var i := at(x, y, z)
	if b == AIR:
		var best := 0
		for s: int in [1, -1, HIGH, -HIGH, SIDE * HIGH, -SIDE * HIGH]: best = maxi(best, light[i + s] if blocks[i + s] in [AIR, TRUNK] else 0)
		var open := true
		for k in range(y + 1, LOW + HIGH):
			if blocks[i + k - y] != AIR: open = false; break
		light[i] = 15 if open else maxi(0, best - 1)
		_flow(PackedInt32Array([i]), [1, -1, HIGH, -HIGH, SIDE * HIGH, -SIDE * HIGH], blocks.size())
	else: light[i] = 0
	var out: Array[Vector3i] = []
	for dx: int in [-1, 0, 1]:
		for dy: int in [-1, 0, 1]:
			for dz: int in [-1, 0, 1]:
				var c := chunk_of(x + dx, y + dy, z + dz)
				if not c in out and c.x >= 0 and c.y >= 0 and c.z >= 0 and c.x < COLS and c.z < COLS and c.y < FLOORS: out.append(c)
	return out

static func chunk_of(x: int, y: int, z: int) -> Vector3i:
	return Vector3i((x + HALF) >> 4, (y - LOW) >> 4, (z + HALF) >> 4)

## The ball of blocks hit first along a line, from the camera. {at, next (free spot in front), t} or {}.
func ray(from: Vector3, dir: Vector3, far: float, skip := 0.0) -> Dictionary:
	var p := from + dir * skip
	var c := Vector3i(p.floor())
	var step := Vector3i(dir.sign())
	var t_max := Vector3.ZERO
	var t_add := Vector3.ZERO
	for a in 3:
		t_add[a] = absf(1.0 / dir[a]) if absf(dir[a]) > 1e-6 else 1e9
		t_max[a] = ((c[a] + 1 - p[a]) if dir[a] > 0 else (p[a] - c[a])) * t_add[a]
	var t := 0.0
	var before := c
	while t < far - skip:
		if block(c.x, c.y, c.z) != AIR: return {"at": c, "next": before, "t": t + skip}
		before = c
		var a := 0 if t_max.x < t_max.y and t_max.x < t_max.z else (1 if t_max.y < t_max.z else 2)
		t = t_max[a]
		t_max[a] += t_add[a]
		c[a] += step[a]
	return {}

# ---------- meshes ----------
## The chunk plus one block around it: [blocks, light]. Copied, so a thread can work on it while the game goes on.
func cut(c: Vector3i) -> Array:
	var b := PackedByteArray()
	var l := PackedByteArray()
	var air := PackedByteArray()
	air.resize(P)
	var day := PackedByteArray()
	day.resize(P)
	day.fill(15)
	var y0 := c.y * C - 1
	for z in range(c.z * C - 1, c.z * C + C + 1):
		for x in range(c.x * C - 1, c.x * C + C + 1):
			if x < 0 or z < 0 or x >= SIDE or z >= SIDE:
				b.append_array(air)
				l.append_array(day)
				continue
			var i := (z * SIDE + x) * HIGH + y0
			if y0 < 0:
				b.append(AIR)
				l.append(9)
				b.append_array(blocks.slice(i + 1, i + P))
				l.append_array(light.slice(i + 1, i + P))
			elif y0 + P > HIGH:
				b.append_array(blocks.slice(i, i + P - 1))
				l.append_array(light.slice(i, i + P - 1))
				b.append(AIR)
				l.append(15)
			else:
				b.append_array(blocks.slice(i, i + P))
				l.append_array(light.slice(i, i + P))
	return [b, l]

#            toward,  its step,  one way along the face and its step, the other way and its step
const FACES := [
	[Vector3(0, 1, 0), 1, Vector3(1, 0, 0), P, Vector3(0, 0, -1), -P * P, 0],
	[Vector3(0, -1, 0), -1, Vector3(1, 0, 0), P, Vector3(0, 0, 1), P * P, 2],
	[Vector3(1, 0, 0), P, Vector3(0, 0, -1), -P * P, Vector3(0, 1, 0), 1, 1],
	[Vector3(-1, 0, 0), -P, Vector3(0, 0, 1), P * P, Vector3(0, 1, 0), 1, 1],
	[Vector3(0, 0, 1), P * P, Vector3(1, 0, 0), P, Vector3(0, 1, 0), 1, 1],
	[Vector3(0, 0, -1), -P * P, Vector3(-1, 0, 0), -P, Vector3(0, 1, 0), 1, 1]]

## Draws every block side that touches air. Returns [mesh arrays or empty, collision triangles].
## Colour: r corner shade, g daylight. UV: place on the face. UV2: which picture, which edges are free (1 left, 2 right, 4 bottom, 8 top).
static func mesh(cutout: Array, tiles: Array) -> Array:
	var b: PackedByteArray = cutout[0]
	var l: PackedByteArray = cutout[1]
	var n := b.count(AIR)
	if n == b.size(): return [[], PackedVector3Array()]
	var solid := PackedByteArray()                    # 1 where nothing can be seen through
	solid.resize(b.size())
	for i in b.size(): solid[i] = 1 if b[i] != AIR and b[i] != TRUNK else 0
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var tri := PackedVector3Array()
	for z in range(1, C + 1):
		for x in range(1, C + 1):
			var row := (z * P + x) * P
			for y in range(1, C + 1):
				var i := row + y
				var id := b[i]
				if id == AIR: continue
				var mid := Vector3(x - 0.5, y - 0.5, z - 0.5)
				if id == TRUNK:                           # you bump into trees, but the tree itself is a model
					for f: Array in FACES.slice(2):
						var o: Vector3 = mid + f[0] * 0.32
						var u: Vector3 = f[2] * 0.32
						var v: Vector3 = f[4] * 0.5
						tri.append_array([o - u - v, o - u + v, o + u - v, o + u - v, o - u + v, o + u + v])
					continue
				for f: Array in FACES:
					var j: int = i + f[1]
					if solid[j]: continue
					var su: int = f[3]
					var sv: int = f[5]
					var o: Vector3 = mid + f[0] * 0.5
					var u: Vector3 = f[2] * 0.5
					var v: Vector3 = f[4] * 0.5
					var k := verts.size()
					var a := o - u - v
					var e := o + u - v
					var g := o - u + v
					var h := o + u + v
					verts.append_array([a, e, g, h])
					tri.append_array([a, g, e, e, g, h])
					var nn: Vector3 = f[0]
					norms.append_array([nn, nn, nn, nn])
					uv.append_array([Vector2(0, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 0)])
					var free := (0 if solid[i - su] or solid[j - su] else 1) + (0 if solid[i + su] or solid[j + su] else 2) + (0 if solid[i - sv] or solid[j - sv] else 4) + (0 if solid[i + sv] or solid[j + sv] else 8)
					var t := Vector2(tiles[id][f[6]], free)
					uv2.append_array([t, t, t, t])
					var shade := PackedFloat32Array()
					for s: Array in [[-su, -sv], [su, -sv], [-su, sv], [su, sv]]:
						var s1 := solid[j + s[0]]
						var s2 := solid[j + s[1]]
						var s3 := 1 if s1 and s2 else solid[j + s[0] + s[1]]
						var ao := 1.0 - 0.25 * (s1 + s2 + s3)
						var sum := l[j]
						var cnt := 1
						if not s1: sum += l[j + s[0]]; cnt += 1
						if not s2: sum += l[j + s[1]]; cnt += 1
						if not s3: sum += l[j + s[0] + s[1]]; cnt += 1
						shade.append(ao)
						cols.append(Color(ao, float(sum) / cnt / 15.0, 0, 1))
					if shade[0] + shade[3] > shade[1] + shade[2]: idx.append_array([k, k + 2, k + 3, k, k + 3, k + 1])    # the shade bends the right way
					else: idx.append_array([k, k + 2, k + 1, k + 1, k + 2, k + 3])
	if verts.is_empty(): return [[], tri]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	return [arr, tri]
