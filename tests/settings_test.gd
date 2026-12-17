extends SceneTree
## The settings menu and its saved file. Never touches the owner's real file.
var failed := 0
var scene: Node3D
func check(ok: bool, what: String) -> void:
	print("PASS  " if ok else "FAIL  ", what)
	if not ok: failed += 1
func _initialize() -> void:
	_go()
func key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	scene.menu._input(e)
func _go() -> void:
	scene = load("res://game/first_fight/first_fight.tscn").instantiate()
	scene.bot = true
	root.add_child(scene)
	for i in 5: await process_frame
	var G := GameSettings
	var all := 0
	var right := true
	var acts := {}
	for tab: Dictionary in G.info().tabs:
		for r: Dictionary in tab.rows:
			all += 1
			if G.fix(r.id, r.start) != r.start: right = false
			for junk: Variant in [null, "junk", -999999, 1e12, NAN, [], {}, "mouse:4", "key:", "key:Escape"]:
				var v: Variant = G.fix(r.id, junk)
				if G.fix(r.id, v) != v or typeof(v) != typeof(r.start): right = false
	check(right, "all %d settings start right and turn junk into something safe" % all)
	# the menu
	var m: SettingsMenu = scene.menu
	scene.hero.global_position = Vector3(0, 0.1, 5)
	m.open()
	check(paused and m.visible, "opening stops the fight while you play alone")
	check(m.size.x > 60.0 and m.size.y > 60.0 and m.size == scene.hud.size, "the menu fills the window (%s)" % m.size)
	var moved := true
	for t in G.info().tabs.size():
		m.go_tab(t)
		for i in m.rows().size():
			var r: Dictionary = m.rows()[i]
			if r.kind == "key": continue
			var was: Variant = G.of(r.id)
			m.at = i
			key(KEY_LEFT)
			if G.of(r.id) == was: moved = false; print("  stuck: ", r.id)
			key(KEY_RIGHT)
			if G.of(r.id) != was: moved = false; print("  not back: ", r.id)
	check(moved, "every row changes and goes back with the arrow keys")
	G.put("quality", "low")
	check(G.of("shadows") == "low" and G.of("grass") == 50.0, "a preset sets its parts")
	G.put("shadows", "ultra")
	check(G.of("quality") == "custom", "changing one part makes it Custom")
	G.put("quality", "high")
	G.put("grass", 0.0)
	check(G.of("grass") == 50.0, "grass can't be turned off")
	G.reset(0)
	check(G.of("quality") == "high" and G.of("grass") == 100.0, "reset gives High back")
	# camera changes show while the menu is open
	m.go_tab(1)
	for i in 30: await process_frame
	var near: float = scene.cam.global_position.distance_to(scene.hero.global_position)
	var narrow: float = scene.cam.fov
	G.put("distance", 150.0)
	G.put("fov", 110.0)
	for i in 5: await process_frame
	check(scene.cam.global_position.distance_to(scene.hero.global_position) > near * 1.2, "camera distance works at once (%.1f to %.1f m)" % [near, scene.cam.global_position.distance_to(scene.hero.global_position)])
	check(scene.cam.fov > narrow + 10.0 and absf(narrow - 58.7) < 0.5, "field of view works at once, and 90 looks like before")
	# keys
	m.go_tab(3)
	m.at = 4
	key(KEY_ENTER)
	check(m.waiting == "key_jump", "waits for a new key")
	key(KEY_ESCAPE)
	check(m.waiting == "" and m.is_open and G.of("key_jump") == "key:Space", "Esc keeps the old key")
	key(KEY_ENTER)
	key(KEY_Q)
	check(G.of("key_jump") == "key:Q" and G.of("key_lock") == "key:Space", "taking a used key swaps the two")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_Q
	ev.pressed = true
	check(ev.is_action_pressed("jump") and not ev.is_action_pressed("lock"), "the new key really jumps")
	G.reset(3)
	check(G.of("key_jump") == "key:Space" and G.of("key_lock") == "key:Q", "reset brings the old keys back")
	# mouse on a slider: the far right end is the most
	m.go_tab(1)
	m.size = Vector2(1920, 1080)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = Vector2(m._track(0).y, m._row_rect(5).get_center().y)
	m._input(e)
	check(G.of("distance") == 160.0, "dragging a bead to the end gives the most")
	key(KEY_ESCAPE)
	check(not paused and not m.is_open, "Esc goes back to the game")
	# saving, in a file of its own
	G.path = "user://settings_test.json"
	G.put("fov", 101.0)
	check(not FileAccess.file_exists(G.path), "tests never write the owner's settings")
	G.live = true
	G.save()
	G.live = false
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(G.path))
	check(d.fov == 101.0 and d.size() == all, "saves every setting")
	DirAccess.remove_absolute(G.path)
	print("%d failed" % failed)
	quit(1 if failed else 0)
