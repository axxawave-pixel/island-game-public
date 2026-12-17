extends SceneTree
## The enemies of the first fight, played without a window.
## Run: godot --headless --path . --fixed-fps 120 -s res://tests/play_mobs.gd
var scene: Node3D
var steps := 0
var phase := 0
var fails := 0
var strikes: Array = []          # [time, enemy]
var warns := {}                  # enemy -> time of last warning
var warn_to_hit: Array = []
var sfx_ids := {}
var downs := 0
var hurts := 0
var far_warns := 0
var far_sounds := 0
var a: Mob
var b: Mob
var c: Mob
var best := 99.0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: fails += 1

func _initialize() -> void:
	seed(11)
	scene = load("res://game/first_fight/first_fight.tscn").instantiate()
	scene.bot = true
	scene.rounds_on = false
	root.add_child(scene)

func track(e: Mob) -> void:
	e.struck.connect(func(_at: Vector3) -> void:
		strikes.append([Mob.clock(), e])
		if warns.has(e): warn_to_hit.append(Mob.clock() - float(warns[e])))
	e.warned.connect(func(_at: Vector3, seen: bool) -> void:
		warns[e] = Mob.clock()
		if not seen: far_warns += 1)
	e.sfx.connect(func(id: String, _at: Vector3) -> void:
		sfx_ids[id] = int(sfx_ids.get(id, 0)) + 1
		if id == "warn_far": far_sounds += 1)

func _physics_process(_dt: float) -> bool:
	steps += 1
	var h: Hero = scene.hero
	if steps == 1:
		h.was_hit.connect(func(_d: int) -> void: hurts += 1)
		h.went_down.connect(func() -> void: downs += 1)
	if phase == 0:                                   # two hoppers and a crab, hero stands still: they take turns
		if steps == 2:
			a = scene.spawn("hopper"); b = scene.spawn("hopper"); c = scene.spawn("crab")
			a.global_position = Vector3(-4, 0.2, -3); b.global_position = Vector3(4, 0.2, -3); c.global_position = Vector3(0, 0.2, -5)
			for e: Mob in [a, b, c]: track(e)
		if h.state == Hero.S.DOWN: h.get_up()
		h.safe_until = 0.0
		if steps > 120 * 60:
			var gap := 99.0
			var s2: Array = strikes.duplicate()
			s2.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
			for i in range(1, s2.size()):
				if s2[i][1] != s2[i - 1][1]: gap = minf(gap, float(s2[i][0]) - float(s2[i - 1][0]))
			check(strikes.size() >= 6, "three enemies attack a player who stands still (%d strikes, %d hurt, %d downs)" % [strikes.size(), hurts, downs])
			check(gap >= 0.3, "two enemies never hit within 0.3 s of each other (closest %.2f s)" % gap)
			var shortest := 99.0
			for w: float in warn_to_hit: shortest = minf(shortest, w)
			check(shortest >= 0.45, "every warning lasts at least 0.45 s (shortest %.2f s)" % shortest)
			check(far_warns == far_sounds, "every attack from out of sight has its own loud sound (%d of %d)" % [far_sounds, far_warns])
			check(int(sfx_ids.get("rumble", 0)) + int(sfx_ids.get("warn", 0)) + int(sfx_ids.get("bump_warn", 0)) + int(sfx_ids.get("clack", 0)) > 0, "attacks make sounds: %s" % str(sfx_ids))
			for e in get_nodes_in_group("enemies"): e.queue_free()
			phase = 1; steps = 1
			h.get_up(); h.global_position = Vector3(11, 0.1, -10.5); h.velocity = Vector3.ZERO; h.safe_until = 1e9
	elif phase == 1:                                 # a 2 m block wall between them: nobody gets stuck
		if steps == 2:
			a = scene.spawn("hopper"); c = scene.spawn("crab")
			a.global_position = Vector3(11, 0.2, -3.2); c.global_position = Vector3(9.6, 0.2, -3.0)
		h.safe_until = 1e9
		if is_instance_valid(a): best = minf(best, a.global_position.distance_to(h.global_position))
		if steps > 120 * 25:
			var d1 := a.global_position.distance_to(h.global_position) if is_instance_valid(a) else 0.0
			var d2 := c.global_position.distance_to(h.global_position) if is_instance_valid(c) else 0.0
			check(best < 3.5, "the hopper gets round or under a block wall (closest %.1f m)" % best)
			check(d2 < 8.0, "the crab gets to you round a block wall (%.1f m away)" % d2)
			for e in get_nodes_in_group("enemies"): e.queue_free()
			phase = 2; steps = 1
			h.global_position = Vector3(0, 0.1, 5); h.velocity = Vector3.ZERO; h.safe_until = 0.0
	elif phase == 2:                                 # shield: front hits bounce, side hits count
		if steps == 2:
			c = scene.spawn("crab")
			c.global_position = Vector3(0, 0.2, 2)
			c.set_physics_process(false)
			c.facing = 0.0                           # claw toward +z, toward the hero at z=5
			h.global_position = Vector3(0, 0.1, 3.4); h.facing = PI
		var hp0 := c.hp
		if steps == 6:
			c.take_hit(10, Vector3(0, 0, -2), false, 0.0)       # hero in front pushes toward -z
			check(is_equal_approx(c.hp, hp0), "a hit on the shield side does no damage")
			c.take_hit(10, Vector3(2, 0, 0), false, 0.0)        # hero on its +x... from the side
			check(c.hp < hp0, "a hit from the side hurts")
			c.take_hit(10, Vector3(0, 0, 2), false, 0.0)        # from behind
			check(c.hp < hp0 - 10.0, "a hit from behind hurts")
			c.queue_free()
			phase = 3; steps = 1
			h.global_position = Vector3(0, 0.1, 5); h.safe_until = 0.0
	elif phase == 3:                                 # a hopper below a third of its health gets angry and keeps attacking until dead
		if steps == 2:
			a = scene.spawn("hopper")
			a.global_position = Vector3(0, 0.2, -2)
			a.hp = a.hp_max * 0.3
			a.take_hit(1, Vector3.ZERO, false, 0.0)
			track(a)
		h.safe_until = 1e9
		if steps > 120 * 12:
			check(a.angry, "below a third of its health it gets angry")
			check(a.hp > 0.0, "angry hopper is still fighting")
			a.take_hit(9999, Vector3.ZERO, true, 0.0)
			phase = 4; steps = 1
	elif phase == 4:
		if steps > 120:
			check(not is_instance_valid(a) or a.is_dead(), "it dies")
			print("%d failed" % fails)
			quit(1 if fails else 0)
	return false
