extends TestBase
## Saves: version, seed plus changes, island maker version, old saves still open.

func test_old_saves_still_open() -> void:
	var s := SaveGame.new(data)
	var c := s.migrate_character(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v1_character.json")))
	var ch: Dictionary = c["save"]
	check(c["ok"] and ch["saveVersion"] == s.current_version(), "character upgraded")
	check(ch["level"] == 4 and ch["xp"] == 812 and not ch.has("exp"), "level and XP kept")
	var bag := Bag.from_dict(data, ch["bag"])
	check(bag.count("wood_log") == 120 and bag.count("item_removed_later") == 2, "bag kept, unknown item kept")
	check(ch["gear"].size() == 8 and ch["pet"] == "kept_unknown_key", "gear added, unknown key kept")
	check(ch["kite"]["sail"] == "kite_sail_plain", "old save gets the starting kite")
	var w: Dictionary = s.migrate_world(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/v1_world.json")))["save"]
	check(w["worldSeed"] == 424242 and w["islands"]["island_home"]["makerVersion"] == 1, "world upgraded, old maker version")
	check(s.edit_at(w, "island_home", 10, 21, 30) == "" and s.edit_at(w, "island_home", -5, 3, 17) == "block_peat", "edits moved over")

func test_newer_save_still_opens_with_warning() -> void:
	var r := SaveGame.new(data).migrate_character({"saveVersion": 99, "level": 3, "xp": 0, "bag": [], "gear": {}})
	check(r["ok"] and r["warn"] == "save_newer", "opens, warns")

func test_round_trip_through_file() -> void:
	var s := SaveGame.new(data)
	var ch := s.new_character("Wren")
	var bag := Bag.from_dict(data, ch["bag"])
	bag.add("potion_heal", 4)
	ch["bag"] = bag.to_dict()
	var w := s.new_world(77)
	s.record_edit(w, "island_home", 1, 2, 3, "block_peat")
	s.record_edit(w, "island_home", 1, 2, 3, "")   # last change wins
	var dry := s.visit_island(w, "island_dry")
	var pr := PortalRules.new(data)
	for i in 3:
		pr.find_round(dry["portal"], i)
		pr.set_round(dry["portal"], i, ["a"])
	check(SaveGame.write_file("user://t_char.json", ch) and SaveGame.write_file("user://t_world.json", w), "written")
	var ch2: Dictionary = s.migrate_character(SaveGame.read_file("user://t_char.json")["save"])["save"]
	var w2: Dictionary = s.migrate_world(SaveGame.read_file("user://t_world.json")["save"])["save"]
	check(Bag.from_dict(data, ch2["bag"]).count("potion_heal") == 4 and ch2["level"] == 1, "character back")
	check(s.edit_at(w2, "island_home", 1, 2, 3) == "" and w2["islands"]["island_dry"]["portal"]["open"] and w2["islands"]["island_dry"]["portal"]["set_ids"] == [0, 1, 2], "world back with round ids")
	check(not w2.has("blocks") and w2["worldSeed"] == 77, "seed and changes only")

func test_island_maker_version_rules() -> void:
	var s := SaveGame.new(data)
	var w := s.new_world(1)
	s.visit_island(w, "island_home")
	w["islands"]["island_home"]["makerVersion"] = 0   # pretend it was made by an older maker
	check(s.maker_version_for(w, "island_home") == 0, "visited island keeps its old version")
	check(s.maker_version_for(w, "island_new") == s.maker_version(), "unvisited island uses the newest")
	s.record_edit(w, "island_home", 0, 0, 0, "block_stone")
	s.reset_island(w, "island_home")
	check(s.maker_version_for(w, "island_home") == s.maker_version() and s.edit_at(w, "island_home", 0, 0, 0) == null, "reset uses newest, edits gone")

func test_fingerprint_on_join() -> void:
	var blocks := PackedInt32Array()
	var r := OurRandom.seeded(SaveGame.island_seed(123, 1))
	for i in 4096:
		blocks.append(r.int_range(0, 7))
	var a := SaveGame.fingerprint(1, blocks)
	check(a == SaveGame.fingerprint(1, blocks.duplicate()), "same island, same fingerprint")
	var b := blocks.duplicate()
	b[2000] = (b[2000] + 1) % 8
	check(a != SaveGame.fingerprint(1, b), "one block different")
	check(a != SaveGame.fingerprint(2, blocks), "other maker version")
	check(SaveGame.join_plan(a, a) == "use_own_build" and SaveGame.join_plan(a, "x") == "host_sends_island", "never refuse a friend")

# --- Wave's bug 5: a crash or a broken file must never lose the save ---------

func _fresh(name: String) -> String:
	var p := "user://crash_" + name + ".json"
	for f in DirAccess.get_files_at("user://"):
		if f.begins_with("crash_" + name):
			DirAccess.remove_absolute("user://" + f)
	return p

func _put(p: String, text: String) -> void:
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func test_crash_during_save_keeps_the_game() -> void:
	var p := _fresh("a")
	for lvl in [1, 2, 3, 4]:
		check(SaveGame.write_file(p, {"kind": "character", "level": lvl}), "saved level %d" % lvl)
	check(int(SaveGame.read_file(p)["save"]["level"]) == 4, "newest loads")
	check(int(SaveGame.read_file(p + ".1")["save"]["level"]) == 3 and int(SaveGame.read_file(p + ".2")["save"]["level"]) == 2, "last 3 good saves kept")
	check(not FileAccess.file_exists(p + ".3"), "no more than 3")
	# crash after the old saves moved along but before the new one was renamed:
	# path is gone, path.tmp holds the checked new save
	var other := _fresh("a2")
	SaveGame.write_file(other, {"kind": "character", "level": 5})
	_put(p + ".tmp", FileAccess.get_file_as_string(other))
	DirAccess.remove_absolute(p + ".2")
	DirAccess.rename_absolute(p + ".1", p + ".2")
	DirAccess.rename_absolute(p, p + ".1")
	var r := SaveGame.read_file(p)
	check(int(r["save"]["level"]) == 5 and r["message"] == "", "the checked new save is found")
	# crash while the new file was half written: path.tmp is cut off
	_put(p + ".tmp", "{\"kind\": \"charac")
	check(int(SaveGame.read_file(p)["save"]["level"]) == 4, "half-written file skipped, newest good one loads")

func test_broken_save_falls_back_and_says_so() -> void:
	var p := _fresh("b")
	SaveGame.write_file(p, {"kind": "character", "level": 7})
	SaveGame.write_file(p, {"kind": "character", "level": 8})
	_put(p, "garbage")
	var r := SaveGame.read_file(p)
	check(int(r["save"]["level"]) == 7 and r["message"] == "save_restored", "falls back to last good, tells the player")
	check(data.text(r["message"]) != r["message"], "message has words")
	# damaged but still looks like JSON: the check number catches it
	SaveGame.write_file(p, {"kind": "character", "level": 9})
	var txt := FileAccess.get_file_as_string(p).replace("9", "99")
	_put(p, txt)
	check(int(SaveGame.read_file(p)["save"]["level"]) != 99, "changed file caught by the check number")
	# nothing readable at all: empty save, but the player is told
	var q := _fresh("c")
	_put(q, "garbage")
	var none := SaveGame.read_file(q)
	check(none["save"].is_empty() and none["message"] == "save_none_good", "nothing good: says so")
	var fresh := SaveGame.read_file(_fresh("d"))
	check(fresh["save"].is_empty() and fresh["message"] == "", "new game: no message")

func test_never_write_over_an_unreadable_save() -> void:
	var p := _fresh("e")
	_put(p, "this save is broken but someone may rescue it")
	check(SaveGame.write_file(p, {"kind": "character", "level": 1}), "new save written")
	var kept := false
	for f in DirAccess.get_files_at("user://"):
		if f.begins_with("crash_e.json.unreadable-"):
			kept = FileAccess.get_file_as_string("user://" + f) == "this save is broken but someone may rescue it"
	check(kept, "the unreadable save is set aside, untouched")
	check(int(SaveGame.read_file(p)["save"]["level"]) == 1, "and the new one loads")

func test_old_saves_without_check_still_open() -> void:
	var p := _fresh("f")
	_put(p, JSON.stringify({"kind": "character", "level": 6}))
	check(int(SaveGame.read_file(p)["save"]["level"]) == 6, "no check number: still opens")
