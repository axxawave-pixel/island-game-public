extends SceneTree
## Plays the real scene without a window. Run: godot --headless --path . --fixed-fps 120 -s res://tests/play_first_fight.gd
var scene: Node3D
var steps := 0
var phase := 0
var hits := 0
var hurt := 0
var dodged := 0
var fails := 0
var fails_before := 0
var top := 0.0
var dummy: Hopper

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: fails += 1

## The careful player: roll out of every warning, hit what is tired, walk round to a crab's side.
func bot_fight(h: Hero, live: Array) -> void:
	var near: Node3D = live[0]
	for e in live:
		if e.global_position.distance_to(h.global_position) < near.global_position.distance_to(h.global_position): near = e
	# 1. threats: roll sideways out of anything that is about to hit
	for e in live:
		var to: Vector3 = e.global_position - h.global_position
		to.y = 0
		var roll := false
		if e is Hopper:
			if e.state == Hopper.S.LEAP and e.st > 0.30: roll = true
			elif e.state == Hopper.S.KICK_WARN and e.st > 0.30: roll = true
			elif e.state == Hopper.S.DIG_HOLD and e.st > 0.25 and to.length() < 2.6: roll = true
		elif e is Crab:
			if e.state == Crab.C.CLAP and e.st > 0.40 and to.length() < 5.0: roll = true
		if roll and h.state != Hero.S.DODGE:
			h.wish = to.normalized().rotated(Vector3.UP, PI / 2)
			h.input.press("dodge", h.now)
			return
	# 2. offence on the nearest one that is not about to do something
	var e: Node3D = near
	var to2: Vector3 = e.global_position - h.global_position
	to2.y = 0
	if e is Hopper:
		var busy: bool = e.state in [Hopper.S.LEAP, Hopper.S.SQUAT, Hopper.S.KICK_WARN, Hopper.S.DIG_IN, Hopper.S.DIG, Hopper.S.DIG_HOLD, Hopper.S.DISGUISE, Hopper.S.WAKE] or (e.state == Hopper.S.KICK and e.st < 0.2)
		if busy:
			if to2.length() < 2.6 and e.state in [Hopper.S.SQUAT, Hopper.S.KICK_WARN]: h.wish = -to2.normalized()
			return
		if to2.length() > 2.0: h.wish = to2.normalized()
		elif h.state != Hero.S.SWING or h.st > 0.3: h.input.press("attack", h.now)
	elif e is Crab:
		if e.state == Crab.C.CLAP or e.state == Crab.C.PINCH:
			return
		var fwd := Vector3(sin(e.facing), 0, cos(e.facing))
		var open: bool = e.state == Crab.C.TIRED or e.state == Crab.C.BROKEN
		var behind: Vector3 = e.global_position - fwd.rotated(Vector3.UP, 1.9) * 1.7     # beside and behind it
		var want: Vector3 = to2 if open else behind - h.global_position
		want.y = 0
		var ang := fwd.angle_to(-to2.normalized())       # 0 = I am straight in front
		if to2.length() < 2.1 and (open or ang > 1.5):
			if h.state != Hero.S.SWING or h.st > 0.3: h.input.press("attack", h.now)
		elif want.length() > 0.4:
			h.wish = want.normalized()
			if not open and to2.length() < 3.0 and ang < 1.2 and h.state != Hero.S.DODGE and randf() < 0.05: h.input.press("dodge", h.now)

func _initialize() -> void:
	seed(7)
	scene = load("res://game/first_fight/first_fight.tscn").instantiate()
	scene.bot = true
	root.add_child(scene)

func _physics_process(_dt: float) -> bool:
	steps += 1
	var h: Hero = scene.hero
	if steps == 1:
		h.landed_hit.connect(func(_e, _d, _b): hits += 1)
		h.was_hit.connect(func(_d): hurt += 1)
		h.dodged_hit.connect(func(): dodged += 1)
	var foes := get_nodes_in_group("enemies")
	if phase == 0:                                   # stand still: it must be able to hit you
		if hurt > 0 or steps > 1800:
			check(hurt > 0, "standing still gets you hit (after %.1f s)" % (steps / 120.0))
			h.get_up(); phase = 1; steps = 2
	elif phase == 1:                                 # dodge every landing, hit them while they rest, walk round the shield
		h.wish = Vector3.ZERO
		var live := foes.filter(func(n: Node) -> bool: return not n.is_dead())
		if not live.is_empty():
			bot_fight(h, live)
		if scene.beaten >= 5 or steps > 120 * 90:
			check(scene.beaten >= 5, "a careful player beats 5 (%d in %.0f s, hits %d, hurt %d, dodged through %d)" % [scene.beaten, steps / 120.0, hits, hurt - 1, dodged])
			check(hurt - 1 <= 2, "dodging well keeps you safe")
			phase = 2; steps = 2
			scene.rounds_on = false
			h.get_up(); h.global_position = Vector3(5, 0.1, 13); h.velocity = Vector3.ZERO
	elif phase == 2:                                 # jump onto a 1 m block
		for e in foes: e.queue_free()
		h.wish = Vector3(0, 0, -1) if h.global_position.z > 9.0 else Vector3.ZERO
		if h.global_position.z < 10.6 and h.global_position.y < 0.2: h.input.press("jump", h.now)
		if steps > 360:
			check(h.global_position.y > 0.99, "jumps onto a 1 m block (height %.2f)" % h.global_position.y)
			phase = 3; steps = 2; fails_before = hurt
			h.global_position = Vector3(-6, 0.1, -6); h.velocity = Vector3.ZERO; h.wish = Vector3.ZERO
	elif phase == 3:                                 # roll onto a 1 m block without jumping
		if steps == 20: h.wish = Vector3(0, 0, -1)
		if steps == 70: h.input.press("dodge", h.now)
		if steps == 74: h.wish = Vector3.ZERO
		if steps < 70: top = 0.0
		top = maxf(top, h.global_position.y)
		if steps > 150:
			check(top > 0.95 and top < 1.15, "rolls up a 1 m block (highest %.2f)" % top)
			top = 0.0
			h.global_position = Vector3(15, 0.1, -7); h.velocity = Vector3.ZERO; phase = 4; steps = 2
	elif phase == 4:                                 # two high must stop you
		if steps == 20: h.wish = Vector3(-1, 0, 0)
		top = maxf(top, h.global_position.y)
		if steps == 70: h.input.press("dodge", h.now)
		if steps > 150:
			check(top < 0.3 and h.global_position.x < 12.6, "a 2 m wall stops the roll (highest %.2f, at %.1f)" % [top, h.global_position.x])
			h.wish = Vector3.ZERO
			h.global_position = Vector3(-12.6, 0.1, 5.2); h.velocity = Vector3.ZERO
			phase = 6; steps = 2; top = 0.0
	elif phase == 6:                                 # stairs: one up, then one more up, rolling only
		h.wish = Vector3(0, 0, -1) if h.global_position.z > 1.2 else Vector3.ZERO
		if steps > 20 and h.global_position.z < 4.6: h.input.press("dodge", h.now)
		top = maxf(top, h.global_position.y)
		if steps > 240:
			check(top > 1.9 and top < 2.2, "rolls up stairs, one block at a time (highest %.2f)" % top)
			h.wish = Vector3.ZERO
			h.global_position = Vector3(0, 0.1, 5); h.velocity = Vector3.ZERO
			h._go(Hero.S.MOVE)
			dummy = scene.spawn("hopper")
			dummy.global_position = Vector3(0, 0.1, 2.5)
			dummy.set_physics_process(false)
			phase = 7; steps = 2; top = 0.0
	elif phase == 7:                                 # an enemy is not a step
		h.wish = Vector3(0, 0, -1) if steps > 20 else Vector3.ZERO
		if steps > 40: h.input.press("dodge", h.now)
		top = maxf(top, h.global_position.y)
		if steps > 260:
			check(h.global_position.z < 2.0, "bodies pass through each other, no bumping or sliding off (at %.1f)" % h.global_position.z)
			check(top < 0.3, "never rolls up onto an enemy (highest %.2f)" % top)
			dummy.queue_free()
			for e in get_nodes_in_group("enemies"): e.queue_free()
			h.global_position = Vector3(0, 0.1, 5); h.velocity = Vector3.ZERO
			phase = 5; steps = 2
			scene.round_i = 0; scene._waiting = false; scene.rounds_on = true
	elif phase == 5:                                 # mash attack, never dodge: it must answer
		var live5 := foes.filter(func(n: Node) -> bool: return not n.is_dead())
		if not live5.is_empty():
			var near: Node3D = live5[0]
			for e in live5:
				if e.global_position.distance_to(h.global_position) < near.global_position.distance_to(h.global_position): near = e
			var to2: Vector3 = near.global_position - h.global_position
			to2.y = 0
			h.wish = to2.normalized() if to2.length() > 1.8 else Vector3.ZERO
			if steps % 12 == 0: h.input.press("attack", h.now)
		if steps > 120 * 40:
			check(hurt - fails_before >= 3, "just mashing attack gets you hit (%d times in 40 s)" % (hurt - fails_before))
			print("%d failed" % fails)
			quit(1 if fails else 0)
	return false
