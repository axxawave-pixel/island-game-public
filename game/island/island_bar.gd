class_name IslandBar
extends Control
## The bar at the bottom: sword, pickaxe, blocks. Plus the aim dot and what you just picked up.

var island: Node3D
var _sheet: Texture2D = load("res://game/island/blocks.png")     # kept, or it gets read from disk every frame
var _news: Array = []
var _pop := 0.0
var _last := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func got(b: int, n: int) -> void:
	if n <= 0: return
	for x: Dictionary in _news:
		if x.b == b and x.t < 2.2:
			x.n += n
			x.t = minf(x.t, 0.3)
			return
	_news.append({"b": b, "n": n, "t": 0.0})

func _process(dt: float) -> void:
	for x: Dictionary in _news: x.t += dt
	_news = _news.filter(func(x: Dictionary) -> bool: return x.t < 2.6)
	if island.tool != _last:
		_last = island.tool
		_pop = 1.0
	_pop = move_toward(_pop, 0.0, dt * 6.0)
	queue_redraw()

func _tile(b: int) -> int:
	return int(island.land.info.blocks[str(b)].tiles[1])

func _draw() -> void:
	var s := GameSettings.part("hud_size") * maxf(0.6, size.y / 1440.0)
	var font := ThemeDB.fallback_font
	var n: int = 2 + island.slots.size()
	var w := 84.0
	var page := size / s
	draw_set_transform(Vector2.ZERO, 0, Vector2(s, s))
	if island.tool > 0:
		draw_circle(page * 0.5, 4.5, Color(0.12, 0.08, 0.06, 0.8), true, -1, true)
		draw_circle(page * 0.5, 2.8, Color("f3e3c0"), true, -1, true)
	var x0 := page.x * 0.5 - n * w * 0.5
	var y := page.y - 122.0
	# a wooden shelf with things on it
	draw_rect(Rect2(x0 - 16, y + 70, n * w + 32, 14), Color("3c2817"))
	draw_rect(Rect2(x0 - 18, y + 62, n * w + 36, 14), Color("8d643d"))
	draw_rect(Rect2(x0 - 18, y + 62, n * w + 36, 3), Color("b98d55"))
	for i in n:
		var on: bool = i == island.tool
		var c := Vector2(x0 + (i + 0.5) * w, y + 30 - (10.0 if on else 0.0) - _pop * (8.0 if on else 0.0))
		if on: draw_colored_polygon(PackedVector2Array([Vector2(c.x - 10, y + 92), Vector2(c.x + 10, y + 92), Vector2(c.x, y + 80)]), Color("f3e3c0"))
		if i == 0: _sword(c)
		elif i == 1: _pick(c)
		else:
			var b: int = island.slots[i - 2]
			var r := Rect2(c - Vector2(26, 26), Vector2(52, 52))
			draw_rect(r.grow(3), Color("2b1d13"))
			draw_texture_rect_region(_sheet, r, Rect2(0, _tile(b) * 256, 256, 256))
			draw_string_outline(font, c + Vector2(-26, 24), str(island.bag[b]), HORIZONTAL_ALIGNMENT_RIGHT, 52, 24, 7, Color("2b1d13"))
			draw_string(font, c + Vector2(-26, 24), str(island.bag[b]), HORIZONTAL_ALIGNMENT_RIGHT, 52, 24, Color("fff3d6"))
	for i in _news.size():
		var x: Dictionary = _news[_news.size() - 1 - i]
		var a := clampf((2.6 - x.t) * 2.0, 0, 1)
		var at := Vector2(page.x - 250 + 60.0 * pow(1.0 - minf(x.t * 6.0, 1.0), 2.0), page.y * 0.42 + i * 58)
		draw_texture_rect_region(_sheet, Rect2(at, Vector2(44, 44)), Rect2(0, _tile(x.b) * 256, 256, 256), Color(1, 1, 1, a))
		var name: String = island.land.info.blocks[str(x.b)].id
		draw_string_outline(font, at + Vector2(56, 31), "+%d %s" % [x.n, name.capitalize()], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 7, Color(0.15, 0.1, 0.07, a))
		draw_string(font, at + Vector2(56, 31), "+%d %s" % [x.n, name.capitalize()], HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1, 0.95, 0.84, a))

func _sword(c: Vector2) -> void:
	draw_line(c + Vector2(-20, 24), c + Vector2(22, -24), Color("2b1d13"), 13, true)
	draw_line(c + Vector2(-8, 10), c + Vector2(21, -23), Color("d5dadb"), 7, true)
	draw_line(c + Vector2(-19, 23), c + Vector2(-9, 11), Color("7d4a2a"), 7, true)
	draw_line(c + Vector2(-17, 3), c + Vector2(0, 17), Color("d8a748"), 6, true)

func _pick(c: Vector2) -> void:
	draw_line(c + Vector2(-20, 24), c + Vector2(15, -17), Color("2b1d13"), 12, true)
	draw_line(c + Vector2(-19, 23), c + Vector2(14, -16), Color("94693f"), 6, true)
	draw_arc(c + Vector2(-6, 8), 33, -1.45, -0.05, 14, Color("2b1d13"), 14, true)
	draw_arc(c + Vector2(-6, 8), 33, -1.38, -0.12, 14, Color("9aa1a4"), 8, true)
