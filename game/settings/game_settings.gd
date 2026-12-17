class_name GameSettings
extends RefCounted
## The player's settings. Read one anywhere with GameSettings.of("fov"). They save themselves on this PC.
## Tests and picture tools never load or save the owner's file: only the real game calls open().

signal changed(id: String)

static var hub := GameSettings.new()
static var path := "user://settings.json"
static var live := false                    # true only in the real game: then window, sound and keys are really changed
static var _info: Dictionary = {}
static var _rows: Dictionary = {}
static var _now: Dictionary = {}

static func info() -> Dictionary:
	if _info.is_empty():
		_info = JSON.parse_string(FileAccess.get_file_as_string("res://data/settings.json"))
		for tab: Dictionary in _info.tabs:
			for row: Dictionary in tab.rows:
				_rows[row.id] = row
				_now[row.id] = row.start
	return _info

static func row(id: String) -> Dictionary:
	info()
	return _rows[id]

static func of(id: String) -> Variant:
	info()
	return _now[id]

## 100% comes back as 1.0
static func part(id: String) -> float:
	return float(of(id)) / 100.0

static func put(id: String, v: Variant) -> void:
	v = fix(id, v)
	if typeof(v) == typeof(_now[id]) and v == _now[id]: return
	_now[id] = v
	apply(id)
	hub.changed.emit(id)
	if id == "quality" and _info.presets.has(v):
		for part_id: String in _info.presets[v]: put(part_id, _info.presets[v][part_id])
	elif _info.presets.low.has(id):
		_name_preset()

## Changing one graphics setting by hand turns the preset into Custom, or into the preset it now matches.
static func _name_preset() -> void:
	if _info.presets.has(_now.quality) and _info.presets[_now.quality].keys().all(func(k: String) -> bool: return _now[k] == _info.presets[_now.quality][k]): return
	var found := "custom"
	for p: String in _info.presets:
		if _info.presets[p].keys().all(func(k: String) -> bool: return _now[k] == _info.presets[p][k]): found = p
	if _now.quality == found: return
	_now.quality = found
	hub.changed.emit("quality")

## Whatever comes in, something this setting allows comes out.
static func fix(id: String, v: Variant) -> Variant:
	var r := row(id)
	match r.kind:
		"slide":
			if not (v is float or v is int) or not is_finite(float(v)): return r.start
			return clampf(snappedf(float(v), float(r.step)), float(r.min), float(r.max))
		"switch":
			return v if v is bool else r.start
		"pick":
			for p: Array in r.picks:
				if v is String and p[0] == v: return v
			return r.start
		"key":
			return v if v is String and to_event(v) != null else r.start
	return r.start

static func reset(tab: int) -> void:
	for r: Dictionary in info().tabs[tab].rows: put(r.id, r.start)

static func open() -> void:
	info()
	live = true
	if FileAccess.file_exists(path):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Dictionary:
			for id: String in _rows:
				if d.has(id): _now[id] = fix(id, d[id])
	for id: String in _rows: apply(id)

static func save() -> void:
	if not live: return
	# write next to it first, so a crash halfway never eats the old file
	var f := FileAccess.open(path + ".new", FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify(_now, " "))
	f.close()
	DirAccess.rename_absolute(path + ".new", path)

static func apply(id: String) -> void:
	var r := row(id)
	if r.kind == "key":
		_bind(r.action, _now[id])
		return
	if not live: return
	match id:
		"window":
			var modes := {"full": DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN, "borderless": DisplayServer.WINDOW_MODE_FULLSCREEN, "window": DisplayServer.WINDOW_MODE_WINDOWED}
			var mode := DisplayServer.window_get_mode()
			var want: DisplayServer.WindowMode = modes[_now[id]]
			if mode == want or (_now[id] == "window" and mode == DisplayServer.WINDOW_MODE_MAXIMIZED): return
			DisplayServer.window_set_mode(want)
			if _now[id] == "window":
				var area := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
				var size := Vector2i(Vector2(area.size) * 0.75)
				DisplayServer.window_set_size(size)
				DisplayServer.window_set_position(area.position + (area.size - size) / 2)
		"fps_limit": Engine.max_fps = int(_now[id])
		"vsync": DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if _now[id] else DisplayServer.VSYNC_DISABLED)
		"vol_all": _volume("Master", id)
		"vol_effects": _volume("Effects", id)
		"vol_world": _volume("World", id)
		"vol_music": _volume("Music", id)

static func _volume(bus: String, id: String) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus)
		AudioServer.set_bus_send(i, "Master")
	var v := part(id)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v * v, 0.0001)))     # squared, so the slider sounds even
	if bus != "Master": AudioServer.set_bus_mute(i, v <= 0.0)

## Alt-tabbed away or back.
static func looked_away(away: bool) -> void:
	if live: AudioServer.set_bus_mute(0, (away and of("mute_away")) or part("vol_all") <= 0.0)

# ---------- keys ----------
static func to_event(s: String) -> InputEvent:
	if s.begins_with("mouse:"):
		var b := s.trim_prefix("mouse:").to_int()
		if b < 1 or b > 9 or b in [4, 5, 6, 7]: return null               # the wheel can't be held
		var m := InputEventMouseButton.new()
		m.button_index = b as MouseButton
		return m
	var code := OS.find_keycode_from_string(s.trim_prefix("key:"))
	if not s.begins_with("key:") or code == KEY_NONE or code == KEY_ESCAPE: return null
	var k := InputEventKey.new()
	k.physical_keycode = code
	return k

static func from_event(e: InputEvent) -> String:
	var s := ""
	if e is InputEventMouseButton: s = "mouse:%d" % e.button_index
	elif e is InputEventKey: s = "key:" + OS.get_keycode_string(e.physical_keycode if e.physical_keycode != KEY_NONE else e.keycode)
	return s if s != "" and to_event(s) != null else ""

static func key_name(s: String) -> String:
	var mice := {"mouse:1": "Left click", "mouse:2": "Right click", "mouse:3": "Middle click", "mouse:8": "Mouse side 1", "mouse:9": "Mouse side 2"}
	return mice.get(s, s.trim_prefix("key:"))

## Gives a move a new key. If another move had it, that one gets the old key, so nothing is ever left without one.
static func rebind(id: String, to: String) -> void:
	var old: String = of(id)
	for other: String in _rows:
		if other != id and _rows[other].kind == "key" and _now[other] == to: put(other, old)
	put(id, to)

static func _bind(action: String, s: String) -> void:
	if not InputMap.has_action(action): InputMap.add_action(action, 0.2)
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey or e is InputEventMouseButton: InputMap.action_erase_event(action, e)
	InputMap.action_add_event(action, to_event(s))
