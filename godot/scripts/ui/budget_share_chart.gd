class_name BudgetShareChart
extends Control

## How the budget has been split over the years: one stacked band per line,
## stepped on a pixel grid, with a hover line reading out that year's shares.
## Fixed size; the data never changes it.

const CHART_SIZE := Vector2(760, 240)
const AXIS := 18.0
const COLUMN := 4.0
const ROW := 2.0
## The right-hand column that names each band at its last value.
const LABEL_W := 128.0
const LABEL_ROW := 16.0
const SWATCH := 6.0
const SHORT := {
	"state_administration": "Administration", "foreign_affairs": "Foreign", "courts": "Courts",
	"police": "Police", "defence": "Defence", "infrastructure": "Infrastructure",
	"industry_and_jobs": "Industry", "education": "Education", "healthcare": "Healthcare",
	"pensions": "Pensions", "social_support": "Welfare", "regional_development": "Regions",
}
const COLOURS: Array[Color] = [
	Color("#c8503c"), Color("#e08a3c"), Color("#e0c050"), Color("#8cb050"),
	Color("#3f9060"), Color("#4fb0a0"), Color("#4f90c8"), Color("#3f60a8"),
	Color("#7a5cb0"), Color("#b060a0"), Color("#a08868"), Color("#c0c0b0"),
]

## [{year, shares}] with one mean row per year, oldest first.
var years: Array = []
## Line ids, bottom band first.
var ids: Array = []
var _hover := -1


func _init() -> void:
	custom_minimum_size = CHART_SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func() -> void: _set_hover(-1))


func set_series(rows: Array) -> void:
	years = yearly(rows)
	ids = line_ids(rows)
	_hover = -1
	queue_redraw()


static func line_ids(rows: Array) -> Array:
	var seen := {}
	for row in rows:
		seen.merge(row.get("shares", {}))
	var out := seen.keys()
	out.sort()
	return out


## Thinned history can hold several rows for a year or one; each year is their mean.
static func yearly(rows: Array) -> Array:
	var grouped := {}
	for row in rows:
		var shares: Dictionary = row.get("shares", {})
		if not shares.is_empty():
			var year := int(row.get("year", 0))
			grouped[year] = grouped.get(year, []) + [shares]
	var ordered := grouped.keys()
	ordered.sort()
	return ordered.map(func(year: int) -> Dictionary:
		return {"year": year, "shares": _mean(grouped[year])})


static func _mean(samples: Array) -> Dictionary:
	var out := {}
	for shares in samples:
		for id in shares:
			out[id] = float(out.get(id, 0.0)) + float(shares[id]) / samples.size()
	return out


## The shares at `t` (0..1 across the chart), eased between year rows.
static func shares_at(data: Array, t: float) -> Dictionary:
	if data.size() == 1:
		return data[0]["shares"]
	var at := clampf(t, 0.0, 1.0) * (data.size() - 1)
	var low := mini(floori(at), data.size() - 2)
	var a: Dictionary = data[low]["shares"]
	var b: Dictionary = data[low + 1]["shares"]
	var out := {}
	for id in a.keys() + b.keys():
		out[id] = lerpf(float(a.get(id, 0.0)), float(b.get(id, 0.0)), at - low)
	return out


func _plot() -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(size.x - LABEL_W, size.y - AXIS))


## One colour per budget line wherever it is drawn; an unknown id falls back to its position.
static func colour_for(id: String, fallback: int) -> Color:
	var known := SHORT.keys()
	known.sort()
	var at := known.find(id)
	return COLOURS[(fallback if at < 0 else at) % COLOURS.size()]


static func short_name(id: String) -> String:
	return String(SHORT.get(id, id.capitalize()))


## Label rows as near their bands' centres as `gap` allows, inside top..bottom.
static func spread(centres: Array, gap: float, top: float, bottom: float) -> Array:
	var order := range(centres.size())
	order.sort_custom(func(a: int, b: int) -> bool: return centres[a] < centres[b])
	var placed := centres.duplicate()
	var last := top - gap
	for i in order:
		placed[i] = maxf(float(centres[i]), last + gap)
		last = placed[i]
	var floor_at := bottom + gap
	for k in range(order.size() - 1, -1, -1):
		var i: int = order[k]
		placed[i] = maxf(top, minf(placed[i], floor_at - gap))
		floor_at = placed[i]
	return placed


func _year_at(x: float) -> int:
	return clampi(roundi(x / maxf(1.0, _plot().size.x) * (years.size() - 1)), 0, years.size() - 1)


func _set_hover(index: int) -> void:
	if index != _hover:
		_hover = index
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not years.is_empty():
		_set_hover(_year_at(event.position.x))


func _get_tooltip(at: Vector2) -> String:
	if years.is_empty():
		return ""
	var row: Dictionary = years[_year_at(at.x)]
	var lines := PackedStringArray([str(row["year"])])
	for id in ids:
		lines.append("%s  %.1f%%" % [short_name(String(id)), float(row["shares"].get(id, 0.0)) * 100.0])
	return "\n".join(lines)


func _draw_column(x: float, shares: Dictionary, plot: Rect2) -> void:
	var total := 0.0
	var bottom := plot.size.y
	for i in ids.size():
		total += float(shares.get(ids[i], 0.0))
		var top := plot.size.y - snappedf(total * plot.size.y, ROW)
		if bottom > top:
			draw_rect(Rect2(x, top, COLUMN, bottom - top), colour_for(String(ids[i]), i))
		bottom = top


func _draw() -> void:
	var plot := _plot()
	draw_rect(plot, UiPalette.TRACK)
	if years.is_empty():
		return
	var columns := floori(plot.size.x / COLUMN)
	for c in columns:
		_draw_column(c * COLUMN, shares_at(years, float(c) / maxf(1.0, columns - 1)), plot)
	if _hover >= 0:
		var x := snappedf(float(_hover) / maxi(1, years.size() - 1) * (plot.size.x - 2.0), 2.0)
		draw_rect(Rect2(x, 0, 2, plot.size.y), UiPalette.GOLD)
	_draw_years(plot)
	_draw_labels(plot)


func _draw_years(plot: Rect2) -> void:
	var font := get_theme_font("font", "Label")
	var px := get_theme_font_size("font_size", "Label")
	var y := plot.size.y + AXIS - 4.0
	draw_string(font, Vector2(0, y), str(years[0]["year"]), HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiPalette.TEXT_DIM)
	if years.size() > 1:
		draw_string(font, Vector2(0, y), str(years[-1]["year"]), HORIZONTAL_ALIGNMENT_RIGHT, plot.size.x, px, UiPalette.TEXT_DIM)


## Label centres for each band at its right-hand end, nudged apart.
func label_rows() -> Array:
	var plot := _plot()
	var shares: Dictionary = years[-1]["shares"]
	var centres: Array = []
	var total := 0.0
	for id in ids:
		var share := float(shares.get(id, 0.0))
		centres.append(plot.size.y - (total + share * 0.5) * plot.size.y)
		total += share
	return spread(centres, LABEL_ROW, LABEL_ROW * 0.5, plot.size.y - LABEL_ROW * 0.5)


func _draw_labels(plot: Rect2) -> void:
	var font := get_theme_font("font", "Label")
	var px := mini(get_theme_font_size("font_size", "Label"), int(LABEL_ROW) - 2)
	var rows := label_rows()
	var x := plot.size.x + 6.0
	for i in ids.size():
		var y := snappedf(float(rows[i]), 2.0)
		var colour: Color = colour_for(String(ids[i]), i)
		draw_rect(Rect2(x, y - SWATCH * 0.5, SWATCH, SWATCH), colour)
		draw_string(font, Vector2(x + SWATCH + 4.0, y + (font.get_ascent(px) - font.get_descent(px)) * 0.5),
			short_name(String(ids[i])), HORIZONTAL_ALIGNMENT_LEFT, LABEL_W - SWATCH - 10.0, px, colour.lerp(UiPalette.TEXT, 0.35))
