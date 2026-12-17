extends TestBase
## Our random numbers match job 5's js/rng.js exactly (same island on every PC and after the Godot rebuild).

func test_rng_matches_web() -> void:
	var g := golden()
	for seed in g["rng"]:
		var r := OurRandom.seeded(int(seed))
		var want: Array = g["rng"][seed]
		for i in want.size():
			check(r.next_u32() == int(want[i]), "rng seed %s step %d" % [seed, i])

func test_hash_matches_web() -> void:
	for row in golden()["hash"]:
		var a: Array = row["a"]
		while a.size() < 4:
			a.append(0)
		check(OurRandom.hash32(int(a[0]), int(a[1]), int(a[2]), int(a[3])) == int(row["h"]), "hash32 %s" % [row["a"]])

func test_same_seed_same_numbers() -> void:
	var a := OurRandom.seeded(77)
	var b := OurRandom.seeded(77)
	for i in 1000:
		check(a.next_u32() == b.next_u32(), "repeat %d" % i)
	var r := OurRandom.seeded(5)
	for i in 1000:
		var v := r.int_range(3, 6)
		check(v >= 3 and v <= 6, "int_range bounds")

func test_mul32_exact() -> void:
	check(OurRandom.mul32(0xFFFFFFFF, 0xFFFFFFFF) == 1, "max x max")
	check(OurRandom.mul32(0x6D2B79F5, 3) == (0x6D2B79F5 * 3) & 0xFFFFFFFF, "small")
