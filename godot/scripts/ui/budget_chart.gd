class_name BudgetChart
extends Control

## Composition chart for budget lines: bars, a stacked bar or a pie. Fixed size
## (set by its parent), clips to its rect, so changing values never resizes the
## panel. Only positive values are plotted. Every view labels its parts
## directly, and hovering a part reads out its money and share.

enum Mode { BARS, STACKED, PIE }
const MODE_NAMES := ["BARS", "STACKED BAR", "PIE"]

## Four tones when an item brings no colour of its own.

const CELL_PX := 9
## A stacked bar under this height is a strip: labels inside the parts, or none.
const STRIP_HEIGHT := 120.0
const LABEL_GAP := 12.0

var mode: Mode = Mode.BARS:
	set(value):
		mode = value
		queue_redraw()

var _items: Array[Dictionary] = []
var _total := 0.0


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = " "  # any text turns the hover on; _get_tooltip writes the real one


## items: [{name: String, value: float, colour?: Color}]
func set_items(items: Array) -> void:
	_items.clear()
	_total = 0.0
	for item: Dictionary in items:
		var value := float(item.get("value", 0.0))
		if value > 0.0:
			_items.append({"name": String(item.get("name", "")), "value": value,
				"colour": item.get("colour", color_for(_items.size()))})
			_total += value
	queue_redraw()


static func color_for(index: int) -> Color:
	var all := tones()
	return all[index % all.size()]


## Read at call time, so the tones follow the colour scheme.
static func tones() -> Array[Color]:
	return [UiPalette.GOLD, UiPalette.TEXT_DIM, UiPalette.TEXT, UiPalette.EDGE]


## A bar as glyph cells: dense for covered cells, light for empty, and the
## leading cell steps through the ramp by how much of it is covered.
static func cell_row(fraction: float, cells: int) -> String:
	var filled := clampf(fraction, 0.0, 1.0) * cells
	var out := ""
	for i in cells:
		var cover := clampf(filled - i, 0.0, 1.0)
		if cover >= 1.0:
			out += "▓"
		elif cover >= 0.4:
			out += "▒"
		elif cover > 0.0 and i == int(filled):
			out += "░" if cover < 0.2 else "▒"
		else:
			out += "░"
	return out


## Spreads label centres at least `gap` apart inside [lo, hi], keeping order:
## pushed down first, then back up from the bottom.
static func spread(wanted: Array, gap: float, lo: float, hi: float) -> Array:
	var out := wanted.duplicate()
	for i in out.size():
		out[i] = maxf(float(out[i]), lo if i == 0 else float(out[i - 1]) + gap)
	for i in range(out.size() - 1, -1, -1):
		out[i] = minf(float(out[i]), hi if i == out.size() - 1 else float(out[i + 1]) - gap)
	return out


func _draw() -> void:
	if _items.is_empty() or _total <= 0.0:
		_text(Vector2(4, 18), "NO DATA", UiPalette.TEXT_FAINT)
		return
	match mode:
		Mode.BARS:
			_draw_bars()
		Mode.STACKED:
			_draw_strip() if size.y < STRIP_HEIGHT else _draw_column()
		Mode.PIE:
			_draw_pie()


func _draw_bars() -> void:
	var row_h := minf(28.0, size.y / _items.size())
	# Rows shorter than a text line would overlap: draw bars only, the table lists names.
	var labelled := row_h >= _font().get_height(_size()) + 2.0
	var label_w := size.x * 0.42 if labelled else 0.0
	var cells := maxi(4, int((size.x - label_w - (52.0 if labelled else 0.0)) / CELL_PX))
	var largest := 0.0
	for item in _items:
		largest = maxf(largest, float(item["value"]))
	for i in _items.size():
		var y := row_h * i
		if labelled:
			_text(Vector2(0, y + row_h * 0.5 + 5), _clip(String(_items[i]["name"]).to_upper(), label_w), UiPalette.TEXT_DIM)
			_text(Vector2(label_w + cells * CELL_PX + 4.0, y + row_h * 0.5 + 5), "%.1f%%" % _pct(i), UiPalette.TEXT)
		var row := cell_row(float(_items[i]["value"]) / largest, cells)
		var tone: Color = _items[i]["colour"]
		for c in cells:
			var fill := UiPalette.TRACK
			if row[c] == "▓":
				fill = tone
			elif row[c] == "▒":
				fill = Color(tone, 0.55)
			draw_rect(Rect2(label_w + c * CELL_PX, y + row_h * 0.2, CELL_PX - 1, row_h * 0.6), fill)


## A short chart: one bar the full height, a part's name inside it where it fits.
func _draw_strip() -> void:
	var x := 0.0
	for i in _items.size():
		var w := size.x * float(_items[i]["value"]) / _total
		draw_rect(Rect2(x, 0, maxf(1.0, w - 1.0), size.y), _items[i]["colour"])
		var label := String(_items[i]["name"]).to_upper()
		if _width(label) + 8.0 <= w:
			_text(Vector2(x + 4.0, size.y * 0.5 + 5.0), label, UiPalette.PANEL)
		x += w


## A tall chart: one column split top to bottom, labels beside each part.
func _draw_column() -> void:
	var bar_w := minf(160.0, size.x * 0.3)
	var row_h := _font().get_height(_size()) + 2.0
	var wanted: Array = []
	var y := 0.0
	for i in _items.size():
		var h := size.y * float(_items[i]["value"]) / _total
		draw_rect(Rect2(0, y, bar_w, maxf(1.0, h - 1.0)), _items[i]["colour"])
		wanted.append(y + h * 0.5)
		y += h
	var at := spread(wanted, row_h, row_h * 0.5, size.y - row_h * 0.5)
	for i in _items.size():
		var ly := float(at[i])
		draw_line(Vector2(bar_w + 2.0, float(wanted[i])), Vector2(bar_w + LABEL_GAP - 2.0, ly), _items[i]["colour"], 1.0)
		_label_row(bar_w + LABEL_GAP, ly, i)


## Slices from twelve o'clock, centred; each label sits on its slice's side.
func _draw_pie() -> void:
	var row_h := _font().get_height(_size()) + 2.0
	var radius := _pie_radius()
	var centre := size * 0.5
	var mids: Array = []
	var start := -PI * 0.5
	for i in _items.size():
		var sweep := TAU * float(_items[i]["value"]) / _total
		var points := PackedVector2Array([centre])
		var steps := maxi(2, ceili(sweep / 0.05))
		for s in steps + 1:
			points.append(centre + Vector2.from_angle(start + sweep * s / steps) * radius)
		draw_colored_polygon(points, _items[i]["colour"])
		mids.append(start + sweep * 0.5)
		start += sweep
	for right in [true, false]:
		var side: Array = range(_items.size()).filter(func(i: int) -> bool: return (cos(mids[i]) >= 0.0) == right)
		side.sort_custom(func(a: int, b: int) -> bool: return sin(mids[a]) < sin(mids[b]))
		var at := spread(side.map(func(i: int) -> float: return centre.y + sin(mids[i]) * radius), row_h, row_h * 0.5, size.y - row_h * 0.5)
		for k in side.size():
			var i: int = side[k]
			var edge: Vector2 = centre + Vector2.from_angle(mids[i]) * radius
			var x := centre.x + (radius + LABEL_GAP * 2.0) * (1.0 if right else -1.0)
			draw_line(edge, Vector2(x - (4.0 if right else -4.0), float(at[k])), Color(_items[i]["colour"], 0.7), 1.0)
			var text := _pie_label(i, centre.x - radius - LABEL_GAP * 2.0)
			_text(Vector2(x if right else x - _width(text), float(at[k]) + 5.0), text, UiPalette.TEXT)


func _pie_radius() -> float:
	return maxf(8.0, minf(size.y * 0.5 - 4.0, size.x * 0.2))


func _pie_label(i: int, width: float) -> String:
	var tail := "  %.1f%%" % _pct(i)
	return _clip(String(_items[i]["name"]), width - _width(tail)) + tail


func _label_row(x: float, centre_y: float, i: int) -> void:
	var tail := "  %.1f%%" % _pct(i)
	var name_w := size.x - x - _width(tail)
	_text(Vector2(x, centre_y + 5.0), _clip(String(_items[i]["name"]), name_w) + tail, UiPalette.TEXT)


## Which item lies under `at`, or -1.
func item_at(at: Vector2) -> int:
	if _items.is_empty() or _total <= 0.0:
		return -1
	var t := 0.0
	match mode:
		Mode.BARS:
			var row := int(at.y / minf(28.0, size.y / _items.size()))
			return row if row >= 0 and row < _items.size() else -1
		Mode.STACKED:
			if size.y < STRIP_HEIGHT:
				t = at.x / size.x
			elif at.x <= minf(160.0, size.x * 0.3):
				t = at.y / size.y
			else:
				return -1
		Mode.PIE:
			var offset := at - size * 0.5
			if offset.length() > _pie_radius():
				return -1
			t = fposmod(offset.angle() + PI * 0.5, TAU) / TAU
	var acc := 0.0
	for i in _items.size():
		acc += float(_items[i]["value"]) / _total
		if t <= acc:
			return i
	return _items.size() - 1


func _get_tooltip(at: Vector2) -> String:
	var i := item_at(at)
	if i < 0:
		return ""
	return "%s: %s M, %.1f%%" % [_items[i]["name"], _thousands(float(_items[i]["value"])), _pct(i)]


func _pct(i: int) -> float:
	return 100.0 * float(_items[i]["value"]) / _total


static func _thousands(value: float) -> String:
	var digits := str(roundi(absf(value)))
	var out := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits[i]
	return ("-" if value < 0.0 else "") + out


func _width(text: String) -> float:
	return _font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size()).x


func _clip(text: String, width: float) -> String:
	if _width(text) <= width:
		return text
	while text.length() > 1 and _width(text + "…") > width:
		text = text.substr(0, text.length() - 1)
	return text + "…"


func _text(pos: Vector2, text: String, color: Color) -> void:
	draw_string(_font(), pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size(), color)


func _font() -> Font:
	return get_theme_default_font()


func _size() -> int:
	return 13
