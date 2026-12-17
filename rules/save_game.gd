class_name SaveGame
extends RefCounted
## Saves that survive updates (STANDARDS rules 4 and 5).
## - Character and world are separate files, each with saveVersion.
## - The world stores the seed and what players changed, never whole islands.
## - Every island stores the island maker version it was made with. A visited island keeps
##   its version; new versions only for unvisited islands or a reset the player chooses.
## - Old saves are upgraded step by step (migrate_*). Unknown keys and item ids are kept.

var data: RulesData

func _init(d: RulesData) -> void:
	data = d

func current_version() -> int:
	return int(data.get_value("save", "saveVersion"))

func maker_version() -> int:
	return int(data.get_value("save", "islandMakerVersion"))

# --- new saves ---------------------------------------------------------------

func new_character(char_name: String) -> Dictionary:
	return {"kind": "character", "saveVersion": current_version(), "name": char_name, "level": 1, "xp": 0,
		"bag": Bag.new(data).to_dict(), "gear": Bag.Gear.new(data).worn.duplicate(), "lootCounters": {}, "lootOnce": [],
		"kite": (data.get_value("bag", "kiteStart") as Dictionary).duplicate()}

func new_world(seed: int) -> Dictionary:
	return {"kind": "world", "saveVersion": current_version(), "worldSeed": seed, "islands": {}, "openedIslands": []}

## Island entry; created on first visit with the current island maker version.
func visit_island(world: Dictionary, island_id: String) -> Dictionary:
	if not world["islands"].has(island_id):
		world["islands"][island_id] = {"makerVersion": maker_version(), "edits": {}, "portal": PortalRules.new(data).new_state()}
	return world["islands"][island_id]

## Which island maker version to build this island with.
func maker_version_for(world: Dictionary, island_id: String) -> int:
	if world["islands"].has(island_id):
		return int(world["islands"][island_id]["makerVersion"])
	return maker_version()

## The player chose to reset an island: forget edits, use the newest island maker.
func reset_island(world: Dictionary, island_id: String) -> void:
	world["islands"].erase(island_id)
	visit_island(world, island_id)

## Per-island seed from the world seed (our own random numbers, whole numbers only).
static func island_seed(world_seed: int, island_index: int) -> int:
	return OurRandom.hash32(world_seed, island_index, 7)

# --- changes -----------------------------------------------------------------

## Record one block change. block_id "" = dug out (air). Last change to a block wins.
func record_edit(world: Dictionary, island_id: String, x: int, y: int, z: int, block_id: String) -> void:
	var s := int(data.get_value("save", "sectionSize"))
	var key := "%d,%d,%d" % [floori(float(x) / s), floori(float(y) / s), floori(float(z) / s)]
	var edits: Dictionary = visit_island(world, island_id)["edits"]
	var sec: Dictionary = edits.get_or_add(key, {})
	sec["%d,%d,%d" % [x, y, z]] = block_id

func edit_at(world: Dictionary, island_id: String, x: int, y: int, z: int):
	if not world["islands"].has(island_id):
		return null
	var s := int(data.get_value("save", "sectionSize"))
	var key := "%d,%d,%d" % [floori(float(x) / s), floori(float(y) / s), floori(float(z) / s)]
	return world["islands"][island_id]["edits"].get(key, {}).get("%d,%d,%d" % [x, y, z])

# --- fingerprint (join check) ------------------------------------------------

## Fingerprint of a built island: block numbers in a fixed order (x, then z, then y),
## folded with hash32. Same on every PC if the island maker is deterministic.
static func fingerprint(maker_ver: int, blocks: PackedInt32Array) -> String:
	var h := OurRandom.hash32(maker_ver, blocks.size())
	for i in blocks.size():
		h = OurRandom.hash32(h, blocks[i] & 0xFFFFFFFF, i)
	return "v%d-%08x" % [maker_ver, h]

## On join: if the fingerprint differs, the host sends the real island. Never refuse.
static func join_plan(host_fp: String, guest_fp: String) -> String:
	return "use_own_build" if host_fp == guest_fp else "host_sends_island"

# --- upgrade old saves -------------------------------------------------------

## Returns {"ok": bool, "save": dict, "warn": text key or ""}.
func migrate_character(d: Dictionary) -> Dictionary:
	var c := d.duplicate(true)
	var v := int(c.get("saveVersion", 1))
	if v > current_version():
		return {"ok": true, "save": c, "warn": "save_newer"}   # still opens; unknown keys kept
	if v == 1:
		# v1 (first draft): bag was {id: count}, XP was "exp", no gear, no loot counters.
		var bag := Bag.new(data)
		var ids: Array = c.get("bag", {}).keys()
		ids.sort()
		for id in ids:
			bag.add(id, int(c["bag"][id]))
		c["bag"] = bag.to_dict()
		c["xp"] = int(c.get("exp", 0))
		c.erase("exp")
		c["gear"] = Bag.Gear.new(data).worn.duplicate()
		c["lootCounters"] = {}
		c["lootOnce"] = []
		c["kind"] = "character"
		v = 2
	# future: if v == 2: ...; v = 3
	c["saveVersion"] = v
	# JSON reads every number as a float: make counts whole again.
	c["level"] = int(c.get("level", 1))
	c["xp"] = int(c.get("xp", 0))
	c["bag"] = Bag.from_dict(data, c.get("bag", [])).to_dict()
	# Kite (added 16 Dec): older saves get the starting kite.
	if not c.has("kite"):
		c["kite"] = (data.get_value("bag", "kiteStart") as Dictionary).duplicate()
	# New gear slots added later never break an old save.
	for slot in data.get_value("bag", "gearSlots"):
		if not c["gear"].has(slot):
			c["gear"][slot] = ""
	return {"ok": true, "save": c, "warn": ""}

func migrate_world(d: Dictionary) -> Dictionary:
	var w := d.duplicate(true)
	var v := int(w.get("saveVersion", 1))
	if v > current_version():
		return {"ok": true, "save": w, "warn": "save_newer"}
	if v == 1:
		# v1: "seed", one flat edit list for the home island, no island maker version.
		w["worldSeed"] = int(w.get("seed", 0))
		w.erase("seed")
		var flat: Array = w.get("edits", [])
		w.erase("edits")
		w["islands"] = {}
		w["openedIslands"] = w.get("openedIslands", [])
		w["kind"] = "world"
		var home := visit_island(w, "island_home")
		home["makerVersion"] = 1   # v1 saves were all made with island maker 1
		for e in flat:
			record_edit(w, "island_home", int(e[0]), int(e[1]), int(e[2]), String(e[3]))
		v = 2
	w["saveVersion"] = v
	w["worldSeed"] = int(w["worldSeed"])
	for id in w["islands"]:
		var pst: Dictionary = w["islands"][id].get_or_add("portal", PortalRules.new(data).new_state())
		pst.get_or_add("set_ids", [])
		pst.get_or_add("xp_given", {})
		pst["set_ids"] = pst["set_ids"].map(func(x): return int(x))
		pst["found"] = pst["found"].map(func(x): return int(x))
	for id in w["islands"]:
		w["islands"][id]["makerVersion"] = int(w["islands"][id]["makerVersion"])
	return {"ok": true, "save": w, "warn": ""}

# --- files -------------------------------------------------------------------

## Writes to a temp file first, then swaps, so a crash never leaves half a save.
## Saving that a crash can't break (Wave, 16 Dec):
## - The new save goes to path.tmp, is read back and checked before anything is replaced.
## - The last 3 good saves are kept: path, path.1, path.2.
## - A save that can't be read is never written over or deleted; it is set aside as
##   path.unreadable-<time> so it can still be rescued.
## - Every save carries a check number, so a damaged file is caught even if it still looks like JSON.
static func write_file(path: String, save: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var body := save.duplicate(true)
	body.erase("_check")
	body["_check"] = _check_of(body)
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(body, " ", true))
	f.close()
	if _read_good(tmp).is_empty():
		DirAccess.remove_absolute(tmp)
		return false
	# keep the last 3 good saves; set aside, never delete, any that can't be read
	if FileAccess.file_exists(path + ".2"):
		if _read_good(path + ".2").is_empty():
			_set_aside(path + ".2")
		else:
			DirAccess.remove_absolute(path + ".2")
	if FileAccess.file_exists(path + ".1"):
		_move(path + ".1", path + ".2")
	if FileAccess.file_exists(path):
		if _read_good(path).is_empty():
			_set_aside(path)
		else:
			_move(path, path + ".1")
	return DirAccess.rename_absolute(tmp, path) == OK

## Loads the newest good save. Returns {save, from, message}: save is {} only when there
## was nothing to load (a new game) or nothing could be read. message is a text_en key to
## show the player, or "" when all went well.
static func read_file(path: String) -> Dictionary:
	var any := false
	# path.tmp is good only if a crash came after it was checked: then it is the newest
	for p in [path + ".tmp", path, path + ".1", path + ".2"]:
		if not FileAccess.file_exists(p):
			continue
		var s := _read_good(p)
		if s.is_empty():
			if p != path + ".tmp":
				any = true
			continue
		var msg := "" if (p == path or p == path + ".tmp") and not any else "save_restored"
		s.erase("_check")
		return {"save": s, "from": p, "message": msg}
	return {"save": {}, "from": "", "message": "save_none_good" if any else ""}

static func _read_good(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var j := JSON.new()   # quiet: a broken save is expected here, not an engine error
	if j.parse(FileAccess.get_file_as_string(p)) != OK or not (j.data is Dictionary):
		return {}
	var d: Dictionary = j.data
	if d.has("_check"):
		var want := String(d["_check"])
		var copy := d.duplicate(true)
		copy.erase("_check")
		if _check_of(copy) != want:
			return {}
	return d   # saves from before check numbers have none and still open

static func _check_of(d: Dictionary) -> String:
	# through JSON once, so whole numbers read back as floats give the same text
	var same = JSON.parse_string(JSON.stringify(d, "", true, true))
	return JSON.stringify(same, "", true, true).sha256_text().substr(0, 16)

static func _move(from: String, to: String) -> void:
	if FileAccess.file_exists(to):
		DirAccess.remove_absolute(to)
	DirAccess.rename_absolute(from, to)

static func _set_aside(p: String) -> void:
	var to := "%s.unreadable-%d" % [p, int(Time.get_unix_time_from_system() * 1000.0)]
	while FileAccess.file_exists(to):
		to += "x"
	DirAccess.rename_absolute(p, to)
