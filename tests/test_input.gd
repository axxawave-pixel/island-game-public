extends TestBase
## Wave's input test: 100 presses of each button at 60, 120, 144, 165 and 240 fps,
## exactly 100 arrive; the same mouse movement turns the camera the same amount.

const FPS := [60, 120, 144, 165, 240]
const BUTTONS := ["attack", "dodge", "jump", "lock_on", "use"]

func test_every_press_arrives_once_at_any_fps() -> void:
	for fps in FPS:
		var inp := InputSteps.new(data)
		var clock := InputSteps.FixedClock.new(data)
		var got := {}
		var t := 0.0
		var sent := 0
		var frame := 0
		while sent < 100 or not inp.queue.is_empty():
			if sent < 100 and frame % 3 == 0:   # a press of every button every 3rd frame
				for b in BUTTONS:
					inp.press(b, t)
				sent += 1
			var steps := clock.advance(1.0 / fps)
			for s in steps:
				for b in BUTTONS:
					if inp.use(b, t):
						got[b] = got.get(b, 0) + 1
			inp.take_frame_presses()
			inp.take_mouse()
			t += 1.0 / fps
			frame += 1
		for b in BUTTONS:
			check(got.get(b, 0) == 100, "%d fps: %s arrived %d times, want 100" % [fps, b, got.get(b, 0)])

func test_mouse_turns_the_same_at_any_fps() -> void:
	var turns := []
	for fps in FPS:
		var inp := InputSteps.new(data)
		var total := Vector2.ZERO
		var frames := int(fps)   # one second
		for f in frames:
			for i in 4:   # the mouse sends 1000 small moves a second, whatever the screen
				inp.mouse_moved(Vector2(0.25 * 240.0 / 1000.0 * 1000.0 / 4.0 / frames, 0))
			total += inp.take_mouse()
		turns.append(total.x)
	for x in turns:
		near(x, turns[0], 1e-4, "same mouse movement, same turn")
	var inp2 := InputSteps.new(data)
	inp2.mouse_moved(Vector2(5, 0))
	check(inp2.take_mouse() == Vector2(5, 0) and inp2.take_mouse() == Vector2.ZERO, "used once per frame, no smoothing")

func test_early_press_waits_and_happens_when_allowed() -> void:
	var inp := InputSteps.new(data)
	var buf := inp.buffer_s
	inp.press("attack", 1.0)   # clicked during the first part of a swing
	check(not inp.use("attack", 1.05, false), "not allowed yet")
	check(inp.use("attack", 1.0 + buf - 0.01, true), "done as soon as it's allowed")
	check(not inp.use("attack", 1.2, true), "only once")
	inp.press("dodge", 2.0)    # pressed while getting hit
	check(not inp.use("dodge", 2.0 + buf + 0.01, true), "too old: dropped")

func test_jump_just_before_landing_and_off_an_edge() -> void:
	var inp := InputSteps.new(data)
	inp.ground(false, 0.0)
	inp.press("jump", 0.9)
	check(not inp.use_jump(0.95), "still in the air")
	inp.ground(true, 1.0)
	check(inp.use_jump(1.0), "pressed just before landing: jumps on landing")
	inp.ground(true, 2.0)
	inp.ground(false, 2.0)   # walked off an edge
	inp.press("jump", 2.0 + inp.coyote_s - 0.01)
	check(inp.use_jump(2.0 + inp.coyote_s - 0.01), "jump just after the edge")
	inp.press("jump", 2.12)
	check(not inp.use_jump(2.12), "no second jump in the air")
	var late := InputSteps.new(data)
	late.ground(false, 0.0)
	late.press("jump", late.coyote_s + 0.05)
	check(not late.use_jump(late.coyote_s + 0.05), "too long after the edge")

func test_instant_feedback_list() -> void:
	var inp := InputSteps.new(data)
	inp.press("attack", 0.0)
	check(inp.take_frame_presses() == ["attack"], "next drawn frame knows about the press")
	check(inp.use("attack", 0.001), "the game step still gets it")

func test_fixed_steps_and_blend_at_any_fps() -> void:
	for fps in FPS:
		var c := InputSteps.FixedClock.new(data)
		var steps := 0
		for f in fps:
			steps += c.advance(1.0 / fps)
			check(c.alpha() >= 0.0 and c.alpha() <= 1.0, "blend in 0..1")
		check(absi(steps - int(data.get_value("input", "stepHz"))) <= 1, "%d fps: %d steps in a second" % [fps, steps])
	var freeze := InputSteps.FixedClock.new(data)
	check(freeze.advance(5.0) == int(data.get_value("input", "maxStepsPerFrame")), "a long freeze doesn't lock up")
	check(InputSteps.blend(Vector3.ZERO, Vector3(2, 0, 0), 0.25) == Vector3(0.5, 0, 0), "blend between steps")

func test_pickup_finishes_at_same_time_at_any_fps() -> void:
	# host rules run on times, not frames
	var need := int(data.num("player.reviveTime") * 1000.0)
	for fps in FPS:
		var g := PlayerLife.GroupLife.new(data)
		g.add_player("a", 100.0); g.add_player("b", 100.0)
		g.on_report({"player_id": "a", "hp": 0.0, "max_hp": 100.0, "down": true, "seq": 1})
		g.start_pickup("b", "a", 0)
		var done_ms := -1
		var f := 0
		while done_ms < 0 and f < 10000:
			var now := int(f * 1000.0 / fps)
			if not g.tick(now)["revived"].is_empty():
				done_ms = now
			f += 1
		check(done_ms >= need and done_ms - need <= int(1000.0 / fps) + 1, "%d fps: pick-up done at %d ms" % [fps, done_ms])

func test_teleports_are_not_blended() -> void:
	var tp := float(data.get_value("input", "blendTeleport_m"))
	check(InputSteps.blend_moved(Vector3.ZERO, Vector3(1, 0, 0), 0.5, tp) == Vector3(0.5, 0, 0), "a step's walk is blended")
	check(InputSteps.blend_moved(Vector3.ZERO, Vector3(50, 0, 0), 0.5, tp) == Vector3(50, 0, 0), "a teleport is drawn at once")
