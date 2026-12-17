extends SceneTree
## The island: same seed same land, you can walk, dig, place, chop, and go down the cave without digging.
var failed := 0
var s: Node3D
func check(ok: bool, what: String) -> void:
	print("PASS  " if ok else "FAIL  ", what)
	if not ok: failed += 1
func _initialize() -> void: _go()
func steps(n: int) -> void:
	for i in n: await physics_frame
func _go() -> void:
	s = load("res://game/island/island.tscn").instantiate()
	s.bot = true
	root.add_child(s)
	s.mobs_wanted = 0
	await steps(60)
	for e in get_nodes_in_group("enemies"): e.queue_free()
	var l: IslandLand = s.land
	var h: Hero = s.hero
	var twin := IslandLand.new()
	twin.make(s.data.files["island_1"])
	check(twin.blocks == l.blocks and twin.trees.size() == l.trees.size(), "same seed, same island (%d trees)" % l.trees.size())
	check(h.is_on_floor() and h.global_position.distance_to(h.home) < 1.5, "stands at the start")
	# walk every road: corner to corner, jumping like a player would
	for r: Array in s.data.files["island_1"].roads:
		h.global_position = Vector3(r[0][0] + 0.5, l.ground(r[0][0], r[0][1]) + 0.2, r[0][1] + 0.5)
		h.reset_physics_interpolation()
		s._near_bodies(true)
		var there := true
		for i in range(1, r.size()):
			var goal := Vector3(r[i][0] + 0.5, 0, r[i][1] + 0.5)
			var left := 120 * 25
			var stuck := 0
			while left > 0 and Vector2(goal.x - h.global_position.x, goal.z - h.global_position.z).length() > 1.2:
				left -= 1
				var to := goal - h.global_position
				to.y = 0
				h.wish = to.normalized()
				stuck = stuck + 1 if Vector2(h.velocity.x, h.velocity.z).length() < 2.0 else 0
				if stuck > 6: h.input.press("jump", h.now)
				await physics_frame
			if left <= 0: there = false; print("  stuck near ", h.global_position)
		h.wish = Vector3.ZERO
		check(there, "the road to %s can be walked" % str(r[r.size() - 1]))
	# dig
	var at := Vector3i(10, l.ground(10, 50) - 1, 50)
	var top := l.ground(10, 50)
	s.dig(at)
	await steps(30)
	for i in 20: await process_frame
	check(l.block(at.x, at.y, at.z) == 0 and l.ground(10, 50) == top - 1 and s.bag.get(2, 0) == 1, "digging takes the block and gives dirt")
	s.dig(Vector3i(at.x, at.y - 1, at.z))
	check(l.lit(at.x, at.y - 1, at.z) == 15, "daylight falls into the hole")
	h.global_position = Vector3(10.5, at.y + 1.2, 50.5)
	h.velocity = Vector3.ZERO
	s._near_bodies(true)
	await steps(200)
	for i in 10: await process_frame
	check(absf(h.global_position.y - (at.y - 1)) < 0.1, "he falls into the hole (%.2f)" % (h.global_position.y - at.y))
	# mobs live on the hills: nobody falls through, nobody ends up inside a block
	h.global_position = h.home
	h.safe_until = h.now + 999.0
	s._near_bodies(true)
	for i in 4: s.spawn("crab" if i % 2 else "hopper")
	var lost := 0
	var seen := 0
	for i in 1200:
		await physics_frame
		for e: Mob in get_nodes_in_group("enemies"):
			seen += 1
			if e.global_position.y < l.ground(int(floorf(e.global_position.x)), int(floorf(e.global_position.z))) - 3.0: lost += 1
	check(seen > 3000 and lost == 0, "mobs stay on the ground for 10 s (%d looks, %d lost)" % [seen, lost])
	for e in get_nodes_in_group("enemies"): e.queue_free()
	# build up: look straight down, jump, place under your feet
	h.global_position = Vector3(4.5, l.ground(4, 58) + 0.05, 58.5)
	h.velocity = Vector3.ZERO
	s._near_bodies(true)
	s._give(4, 5)
	s.tool = 2 + s.slots.find(4)
	s.cam.yaw = 0.0
	s.cam.pitch = -1.553
	await steps(60)
	var y0: float = h.global_position.y
	for k in 3:
		h.input.press("jump", h.now)
		for i in 90:
			await physics_frame
			if h.velocity.y < 1.0 and h.global_position.y > y0 + k + 1.0 and s.place(): break
		await steps(90)
	check(h.global_position.y > y0 + 2.9, "builds a tower under himself, looking straight down (%.1f up)" % (h.global_position.y - y0))
	# rolling is a way to travel
	h.global_position = h.home
	h.velocity = Vector3.ZERO
	s._near_bodies(true)
	h.wish = Vector3(0, 0, 1)
	await steps(60)
	h.input.press("dodge", h.now)
	await steps(2)
	var from := h.global_position
	await steps(90)
	var fast := Vector2(h.global_position.x - from.x, h.global_position.z - from.z).length() / 0.75
	h.wish = Vector3.ZERO
	check(fast > 5.5 * 1.35, "a roll pushes you on (%.1f blocks a second, running is 5.5)" % fast)
	s.tool = 0
	# chop
	var t: Dictionary = l.trees[0]
	s.dig(t.at + Vector3i(0, 1, 0))
	check(l.block(t.at.x, t.at.y, t.at.z) == 0 and s.bag.get(9, 0) >= 6, "a chopped tree falls and gives logs")
	# the tunnel goes all the way down, with room for him and steps of one
	var ok := true
	var low := 99.0
	for w: Array in l._worm:
		var y := int(ceilf(w[1]))
		low = minf(low, y)
		if l.block(int(floorf(w[0])), y, int(floorf(w[2]))) != 0 or l.block(int(floorf(w[0])), y + 1, int(floorf(w[2]))) != 0:
			ok = false
			print("  blocked at ", w)
	check(ok and low < -70, "the cave is open from the top to %d" % low)
	var n := 0
	for y in range(-118, 3): n += 1 if l.block(0, y, 0) != 0 else 0
	check(n > 70, "deep enough to dig for a long time (%d blocks under the middle)" % n)
	print("%d failed" % failed)
	quit(1 if failed else 0)
