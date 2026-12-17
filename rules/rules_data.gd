class_name RulesData
extends RefCounted
## Loads every JSON file in data/ once. Code asks for numbers by path ("player.hpBase")
## and never holds a number of its own. A {"v": x} wrapper is unwrapped for you.

var files: Dictionary = {}   # "numbers" -> parsed dict, "items" -> ...
var _cache: Dictionary = {}  # "file:path" -> value, so a hit doesn't split strings and walk dicts each time

static func load_dir(dir_path: String = "res://data") -> RulesData:
	var d := RulesData.new()
	var dir := DirAccess.open(dir_path)
	assert(dir != null, "data folder missing: " + dir_path)
	for f in dir.get_files():
		if f.ends_with(".json"):
			var txt := FileAccess.get_file_as_string(dir_path.path_join(f))
			var parsed = JSON.parse_string(txt)
			assert(parsed is Dictionary, "bad JSON: " + f)
			d.files[f.get_basename()] = parsed
	return d

## num("numbers", "player.hpBase") -> 120.0. Missing path is a loud error, never a silent 0.
## Values are cached on first read; data is read-only while the game runs (duplicate() before changing one).
func get_value(file: String, path: String):
	var ck := file + ":" + path
	if _cache.has(ck):
		return _cache[ck]
	var node = files.get(file)
	for key in path.split("."):
		if node is Dictionary and node.has(key):
			node = node[key]
		else:
			push_error("missing number: %s:%s" % [file, path])
			return null
	if node is Dictionary and node.has("v"):
		node = node["v"]
	_cache[ck] = node
	return node

func num(path: String) -> float:
	return float(get_value("numbers", path))

func numi(path: String) -> int:
	return int(get_value("numbers", path))

func arr(path: String) -> Array:
	return get_value("numbers", path)

func item(id: String) -> Dictionary:
	return files["items"]["items"].get(id, {})

func text(key: String, args: Dictionary = {}) -> String:
	return String(files["text_en"].get(key, key)).format(args)
