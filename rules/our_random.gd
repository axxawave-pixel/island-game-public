class_name OurRandom
extends RefCounted
## Our own random numbers, whole numbers only, so every PC and the web prototype
## give the same results (STANDARDS rule 4). Same maths as job 5's js/rng.js:
## hash32 and mulberry32. GDScript ints are 64-bit signed, so 32-bit multiplies
## are split in halves to stay exact (this is JavaScript's Math.imul).

const MASK := 0xFFFFFFFF

static func mul32(a: int, b: int) -> int:
	a &= MASK
	b &= MASK
	var lo := (a & 0xFFFF) * b
	var hi := (((a >> 16) * b) & 0xFFFF) << 16
	return (lo + hi) & MASK

## Exact-integer hash32. Matches js/rng.js hash32 when its first line stays under 2^53
## (inputs below about 16 million); see FOR_GODOT/NOT_YET.md for the JS fix.
static func hash32(a: int, b: int = 0, c: int = 0, d: int = 0) -> int:
	var h := (mul32(a, 374761393) + mul32(b, 668265263) + mul32(c, 2246822519) + mul32(d, 3266489917)) & MASK
	h = mul32(h ^ (h >> 13), 1274126177)
	return (h ^ (h >> 16)) & MASK

var state: int = 1

static func seeded(seed: int) -> OurRandom:
	var r := OurRandom.new()
	r.state = hash32(seed & MASK, 99991)
	if r.state == 0:
		r.state = 1
	return r

## Next whole number 0 .. 2^32-1 (mulberry32).
func next_u32() -> int:
	state = (state + 0x6D2B79F5) & MASK
	var t := state
	t = mul32(t ^ (t >> 15), t | 1)
	t = (t ^ ((t + mul32(t ^ (t >> 7), t | 61)) & MASK)) & MASK
	return (t ^ (t >> 14)) & MASK

## 0 <= x < 1, same value as JS next().
func next_float() -> float:
	return float(next_u32()) / 4294967296.0

## Whole number a..b inclusive, same as JS int(a, b).
func int_range(a: int, b: int) -> int:
	return a + int(floor(next_float() * float(b - a + 1)))

func chance(p: float) -> bool:
	return next_float() < p

func pick(list: Array):
	return list[int(floor(next_float() * list.size()))]
