@tool
class_name StatBar
extends Control

## A DOS-style segmented readout: label, figure, and a track of discrete
## blocks. Blocks, not a smooth fill — a continuous bar beside an 8 px tile
## map reads as a different era.
##
## Per the dashboard convention, a bar is only for a bounded 0..1
## value where higher is better. Use `set_figure` for growth / inflation /
## debt, which get a figure and a trend glyph and no track.

const SEGMENTS := 12
const SEG_W := 7
const SEG_H := 10
const GAP := 2
const ROW_H := 22

## Fewer cells than this and the gauge is dropped; the figure stays.
const MIN_CELLS := 4

@export var label_text: String = "Metric":
	set(value):
		label_text = value
		queue_redraw()

## 0..1. Negative means "no track" — figure-only mode.
@export_range(-1.0, 1.0) var value: float = -1.0:
	set(v):
		if _fresh:
			_fresh = false
			_shown = -1.0
			lost_from = -1.0
		elif v >= 0.0 and v < value - 0.001 and not rising_is_bad:
			lost_from = maxf(value, lost_from)
			_lost_left = LOST_SECONDS
		elif v > value or v < 0.0:
			lost_from = -1.0
		value = v
		queue_redraw()

@export var figure_text: String = "—":
	set(v):
		figure_text = v
		queue_redraw()

## -1 falling, 0 steady, +1 rising. Drawn as a pixel arrow beside the figure.
@export_range(-1, 1) var trend: int = 0:
	set(v):
		trend = v
		queue_redraw()

## When true a rising trend is bad (unemployment, inflation, debt) and the
## glyph colours accordingly.
@export var rising_is_bad: bool = false

@export var fill_color: Color = UiPalette.GOLD:
	set(v):
		fill_color = v
		queue_redraw()

var _font: Font
## What the gauge shows: eases toward `value` instead of jumping.
var _shown := -1.0
var _font_size := 14
## How loudly the row speaks: LEAD, its figure large and in the headline face;
## PLAIN; QUIET, both parts dim. Set by the owner of the rows, never by the value.
enum Rank { QUIET, PLAIN, LEAD }
var rank := Rank.PLAIN:
	set(v):
		rank = v
		queue_redraw()
## The size of a LEAD figure; the row is as tall as its caller makes it.
var lead_px := 19
var row_h := float(ROW_H)
var figure_color := Color.TRANSPARENT  # transparent: the rank's own ink
## Rows read as a table when they share these: the label's column and the most cells.
var label_column := 0.0
var max_cells := SEGMENTS
## In a row wider than its parts the figure stands beside its bar, not at the far edge.
var figure_beside := false
var marks: Array = []  # 0..1 thresholds, each a tick through the gauge
## Where the gauge stood before its last fall: the cells it lost stay marked a while.
const LOST_SECONDS := 4.0
var lost_from := -1.0
var _lost_left := 0.0
var _fresh := false
## Whose figure this is, where one gauge can show different things (a claim's slot).
var subject := "":
	set(v):
		if v != subject:
			subject = v
			forget()


func _init() -> void:
	# y only: a scene sets its minimum width before the script attaches and runs this.
	custom_minimum_size.y = ROW_H
	add_to_group(&"stat_bars")


## The next figure is about something else (another save, another claim):
## nothing fell, so nothing is marked and the gauge starts there.
func forget() -> void:
	_fresh = true
	lost_from = -1.0
	queue_redraw()


func _ready() -> void:
	_font = get_theme_font("font", "Label")
	_font_size = get_theme_font_size("font_size", "Label")


func _process(delta: float) -> void:
	if value < 0.0:
		_shown = -1.0
		return
	if lost_from >= 0.0:
		_lost_left -= delta
		if _lost_left <= 0.0:
			lost_from = -1.0
			queue_redraw()
	if _shown < 0.0 or Overlay.reduced_motion(self):
		_shown = value
	if absf(_shown - value) > 0.001:
		_shown = lerpf(_shown, value, 1.0 - exp(-delta * 4.0))
		queue_redraw()


func shows_gauge() -> bool:
	return gauge_cells() > 0


func _draw() -> void:
	if _font == null:
		_font = ThemeDB.fallback_font
	var w := size.x
	var baseline := (size.y + float(_font_size)) * 0.5 - 1.0 if rank == Rank.LEAD else float(_font_size)

	# Label left, figure right — one row, tabular, never reflowing.
	draw_string(_font, Vector2(0, baseline), label_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size, UiPalette.TEXT_FAINT if rank == Rank.QUIET else UiPalette.TEXT_DIM)

	var fig_w := _figure_w()
	var trend_w := 10.0 if trend != 0 else 0.0
	var ink := figure_color if figure_color.a > 0.0 else (UiPalette.TEXT_DIM if rank == Rank.QUIET else UiPalette.TEXT)
	var fig_x := w - fig_w - trend_w
	if figure_beside and gauge_cells() > 0:
		fig_x = _label_w() + 8.0 + gauge_cells() * (SEG_W + GAP) + 8.0
	draw_string(_figure_font(), Vector2(fig_x, baseline + (1.0 if rank == Rank.LEAD else 0.0)), figure_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, _figure_px(), ink)

	if trend != 0:
		_draw_trend(Vector2(w - trend_w + 2, baseline - 6))

	var n := gauge_cells()
	if n < MIN_CELLS:
		return
	# Cell gauge between label and figure, as CellSlider draws: rects, the
	# leading cell at alpha 0.55, empties in TRACK.
	var filled := clampf(_shown if _shown >= 0.0 else value, 0.0, 1.0) * n
	var gx := _label_w() + 8.0
	var top := baseline - SEG_H + 1
	for i in n:
		var cover := clampf(filled - i, 0.0, 1.0)
		var col := UiPalette.TRACK if cover <= 0.0 else (fill_color if cover >= 1.0 else Color(fill_color, 0.55))
		var at := Rect2(gx + i * (SEG_W + GAP), top, SEG_W, SEG_H)
		draw_rect(at, col, true)
		if is_lost(i, n):  # an outline, so the loss reads without its colour
			draw_rect(at.grow(-0.5), UiPalette.BAD, false, 1.0)
	for mark: float in marks:
		draw_rect(Rect2(gx + roundf(mark * n) * (SEG_W + GAP) - GAP, top - 3.0, GAP, SEG_H + 6), UiPalette.TEXT_DIM, true)


## Whether cell `i` of `n` stood lit before the last fall and is empty now.
func is_lost(i: int, n: int) -> bool:
	return lost_from >= 0.0 and i >= ceili(value * n - 0.001) and i < ceili(lost_from * n - 0.001)


func _figure_font() -> Font:
	return get_theme_font("font", "Headline") if rank == Rank.LEAD else (_font if _font != null else ThemeDB.fallback_font)


func _figure_px() -> int:
	return lead_px if rank == Rank.LEAD else _font_size


func _figure_w() -> float:
	return _figure_font().get_string_size(figure_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _figure_px()).x


func _text_w(s: String) -> float:
	var f: Font = _font if _font != null else ThemeDB.fallback_font
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size).x


func _label_w() -> float:
	return maxf(_text_w(label_text), label_column)


## How many gauge cells fit between label and figure; 0 for figure-only rows.
func gauge_cells() -> int:
	if value < 0.0:
		return 0
	var n := clampi(floori((size.x - _label_w() - _figure_w() - 16.0) / (SEG_W + GAP)), 0, max_cells)
	return n if n >= MIN_CELLS else 0


## A 5x5 pixel chevron — no font glyph, so it stays crisp at any scale.
func _draw_trend(at: Vector2) -> void:
	var rising := trend > 0
	var bad := rising == rising_is_bad
	var col := UiPalette.BAD if bad else UiPalette.GOOD
	for row in 3:
		var width := 1 + row * 2
		var x := at.x + (5 - width) * 0.5
		var y := at.y + (row if rising else 2 - row) * 2.0
		draw_rect(Rect2(x, y, width, 2), col, true)


## Figure-only row: no track, for unbounded or lower-is-better readings.
func set_figure(label: String, figure: String, direction: int = 0, bad_when_rising: bool = false) -> void:
	label_text = label
	figure_text = figure
	trend = direction
	rising_is_bad = bad_when_rising
	value = -1.0
	custom_minimum_size.y = row_h


## Bounded 0..1 row with a track.
func set_meter(label: String, amount: float, figure: String, color: Color) -> void:
	label_text = label
	value = clampf(amount, 0.0, 1.0)
	figure_text = figure
	fill_color = color
	custom_minimum_size.y = row_h
