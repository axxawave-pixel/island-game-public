class_name IslandBag
extends Control
## The bag, on a wooden board. Click a thing to put it in your hand. Click two with the right button to swap their places on the bar.
## The world keeps going while it is open.

const COLS := 6
const ROWS := 4
const CELL := 104.0
var island: Node3D
var _f := SystemFont.new()
var _over := -1
var _mark := -1
var _sheet: Texture2D = load("res://game/island/blocks.png")

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_f.font_names = ["Palatino Linotype", "Georgia", "serif"]
	_f.font_weight = 600
	hide()

func toggle() -> void:
	visible = not visible
	_mark = -1
	if GameSettings.live: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible else Input.MOUSE_MODE_CAPTURED

func _s() -> float:
	return minf(size.y / 1080.0, size.x / 1100.0)

func _corner() -> Vector2:
	return Vector2(size.x / _s() * 0.5 - COLS * CELL * 0.5, 300)

func _at(p: Vector2) -> int:
	var q := (p / _s() - _corner()) / CELL
	if q.x < 0 or q.y < 0 or q.x >= COLS or q.y >= ROWS: return -1
	return int(q.y) * COLS + int(q.x)

func _input(ev: InputEvent) -> void:
	if not visible: return
	if ev is InputEventMouseMotion:
		_over = _at(ev.position)
		get_viewport().set_input_as_handled()
	elif ev is InputEventMouseButton:
		get_viewport().set_input_as_handled()
		if not ev.pressed or _over < 0 or _over >= island.slots.size(): return
		if ev.button_index == MOUSE_BUTTON_LEFT: island._choose(2 + _over)
		elif ev.button_index == MOUSE_BUTTON_RIGHT:
			if _mark < 0: _mark = _over
			else:
				var b: int = island.slots[_mark]
				island.slots[_mark] = island.slots[_over]
				island.slots[_over] = b
				_mark = -1
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode in [KEY_ESCAPE, KEY_TAB, KEY_I]:
		get_viewport().set_input_as_handled()
		toggle()

func _process(_dt: float) -> void:
	if visible: queue_redraw()

func _draw() -> void:
	var s := _s()
	draw_set_transform(Vector2.ZERO, 0, Vector2(s, s))
	var o := _corner()
	var box := Rect2(o - Vector2(36, 104), Vector2(COLS * CELL + 72, ROWS * CELL + 178))
	draw_rect(Rect2(box.position + Vector2(8, 12), box.size), Color(0, 0, 0, 0.3))
	for i in 5:
		var h := box.size.y / 5.0
		var c: Color = SettingsMenu.WOOD[i]
		var r := Rect2(box.position.x - (i * 7 % 5), box.position.y + i * h, box.size.x + (i * 5 % 7), h - 3)
		draw_rect(r, c)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 3)), c.lightened(0.2))
		for g in 4: draw_line(r.position + Vector2(10, h * (g + 0.7) / 4.4), r.position + Vector2(r.size.x - 12, h * (g + 0.7) / 4.4 + (g % 3) * 2 - 2), c.darkened(0.11), 2.0, true)
	_say("Bag", Vector2(box.get_center().x, o.y - 42), 46)
	for i in COLS * ROWS:
		var r := Rect2(o + Vector2(i % COLS, i / COLS) * CELL + Vector2(6, 6), Vector2(CELL - 12, CELL - 12))
		var full: bool = i < island.slots.size()
		draw_rect(r, Color(0.14, 0.09, 0.05, 0.75))
		if full:
			var b: int = island.slots[i]
			draw_texture_rect_region(_sheet, r.grow(-9), Rect2(0, int(_tile(b)) * 256, 256, 256))
			_say(str(island.bag[b]), Vector2(r.end.x - 22, r.end.y - 11), 25)
			if island.tool == i + 2: draw_rect(r, Color("f3e3c0"), false, 4.0)
		if i == _mark: draw_rect(r, Color("b8402e"), false, 5.0)
		elif i == _over and full: draw_rect(r, Color("e0b65a"), false, 3.0)
	var t := "Left click: hold it    Right click two: swap    Tab: close"
	if island.slots.is_empty(): t = "Nothing yet. Press 2 for the pickaxe and dig something."
	elif _over >= 0 and _over < island.slots.size(): t = String(island.land.info.blocks[str(island.slots[_over])].id).capitalize() + "   x" + str(island.bag[island.slots[_over]])
	_say(t, Vector2(box.get_center().x, o.y + ROWS * CELL + 42), 25)

func _tile(b: int) -> int:
	return int(island.land.info.blocks[str(b)].tiles[1])

func _say(t: String, at: Vector2, px: int) -> void:
	at.x -= _f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5
	draw_string_outline(_f, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6, Color(0.13, 0.08, 0.05, 0.85))
	draw_string(_f, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color("f3e3c0"))
