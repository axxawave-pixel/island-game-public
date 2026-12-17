class_name HeroLook
extends RefCounted
## The hero's look is a small dictionary of text ids (see data/looks.json): easy to save and to send to friends.
## HeroLook.random(rng), HeroLook.fix(look), HeroLook.entry("skins", "honey").

const KEYS := {
	"body": "bodies", "hair": "hair", "hair_color": "hair_colors", "beard": "beards", "skin": "skins", "eye_shape": "eye_shapes",
	"eye_color": "eye_colors", "mouth": "mouths", "brow": "brows", "mark": "marks", "ears": "ears", "outfit": "outfits",
}
static var _data: Dictionary = {}
static var _by_id: Dictionary = {}

static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open("res://data/looks.json", FileAccess.READ)
		var parsed: Variant = JSON.parse_string(f.get_as_text())
		_data = parsed as Dictionary
		for cat: String in KEYS.values():
			var m := {}
			for e: Dictionary in _data[cat]: m[str(e.id)] = e
			_by_id[cat] = m
	return _data

static func default_look() -> Dictionary:
	var d: Dictionary = data()
	return (d["default"] as Dictionary).duplicate()

static func ids(category: String) -> Array:
	var out: Array = []
	for e: Dictionary in data()[category]: out.append(str(e.id))
	return out

## One choice's numbers. Unknown ids give the first entry.
static func entry(category: String, id: String) -> Dictionary:
	data()
	var m: Dictionary = _by_id[category]
	if m.has(id): return m[id]
	return (data()[category] as Array)[0]

static func color(category: String, id: String, key := "c") -> Color:
	return Color.html(str(entry(category, id)[key]))

## Unknown or missing ids become the default. Anything that is not a dictionary becomes the default look.
static func fix(look: Variant) -> Dictionary:
	var def := default_look()
	var out := {}
	var src: Dictionary = look if look is Dictionary else {}
	data()
	for k: String in KEYS:
		var cat: String = KEYS[k]
		var v: Variant = src.get(k, null)
		out[k] = str(v) if (v is String or v is StringName) and (_by_id[cat] as Dictionary).has(str(v)) else def[k]
	return out

const NATURAL_HAIR := ["ink", "soft_black", "dark_brown", "chestnut", "auburn", "copper", "ginger", "honey", "golden", "sand", "platinum", "ash", "snow"]
## Random look: natural hair colours 3 times out of 4, beards mostly on the boy body, eyebrows follow the hair colour (the shader does that).
static func random(rng: RandomNumberGenerator) -> Dictionary:
	var out := {}
	for k: String in KEYS:
		var list := ids(KEYS[k])
		out[k] = list[rng.randi() % list.size()]
	if rng.randf() < 0.75:
		out["hair_color"] = NATURAL_HAIR[rng.randi() % NATURAL_HAIR.size()]
	var beard_chance := 0.33 if out["body"] == "boy" else 0.03
	if rng.randf() >= beard_chance: out["beard"] = "none"
	return out

## Cheap check that two looks are the same
static func same(a: Dictionary, b: Dictionary) -> bool:
	for k: String in KEYS:
		if a.get(k, "") != b.get(k, ""): return false
	return true
