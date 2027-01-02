class_name BudgetLineBar
extends CellSlider

## A budget line as a gauge: the filled cells are what the department gets
## NOW, the lit cell with the gold frame is the TARGET (the slider value), and
## while it is still moving a triangle shows the way and the cells between
## actual and target are shaded: lighter rising, darker falling. The band
## pulses once when a month's money lands. Fixed size; values never change it.
## The bar's full width is SCALE of the pool.

const SCALE := 0.40
const PULSE_SECONDS := 0.6
const TRIANGLE := 8.0

var actual := 0.0:
	set(value):
		var landed := _has_actual and absf(value - actual) > 0.00001
		actual = value
		_has_actual = true
		if landed:
			_start_pulse()
		queue_redraw()
## "up", "down" or "" (settled).
var trend := "":
	set(value):
		trend = value
		queue_redraw()
## 1 as a month's money lands, fading to 0.
var pulse := 0.0:
	set(value):
		pulse = value
		queue_redraw()
var _has_actual := false


func _init() -> void:
	super()
	show_readout = false
	min_value = 0.0
	max_value = SCALE
	step = BudgetSim.SHARE_STEP


func _start_pulse() -> void:
	pulse = 1.0
	if is_inside_tree():
		create_tween().tween_property(self, "pulse", 0.0, PULSE_SECONDS)


## 1 for a cell the money is rising into, -1 for one it is leaving, else 0.
static func band(i: int, filled: float, target_cell: int, moving: String) -> int:
	var cover := clampf(filled - i, 0.0, 1.0)
	if moving == "up" and cover <= 0.0 and i < target_cell:
		return 1
	if moving == "down" and cover > 0.0 and i > target_cell:
		return -1
	return 0


func _cell_colour(i: int, filled: float, target_cell: int, lit: Color) -> Color:
	var cover := clampf(filled - i, 0.0, 1.0)
	var base := UiPalette.TRACK if cover <= 0.0 else (Color(lit, 0.55) if cover < 0.5 else lit)
	match band(i, filled, target_cell, trend):
		1:
			return UiPalette.TRACK.lerp(lit, 0.6).lerp(UiPalette.GOLD, pulse * 0.6)
		-1:
			return lit.darkened(0.75).lerp(UiPalette.GOLD, pulse * 0.6)
	return base


func _draw_triangle(x: float) -> void:
	var mid := size.y * 0.5
	var half := TRIANGLE * 0.5
	var up := trend == "up"
	var tip := mid - half if up else mid + half
	var foot := mid + half if up else mid - half
	draw_colored_polygon(PackedVector2Array([Vector2(x + half, tip), Vector2(x + TRIANGLE, foot), Vector2(x, foot)]),
		UiPalette.GOOD if up else UiPalette.BAD)


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var px := get_theme_font_size("font_size", "Label")
	var y := (size.y + font.get_ascent(px) - font.get_descent(px)) * 0.5
	var edge := UiPalette.GOLD if has_focus() else UiPalette.EDGE
	draw_string(font, Vector2(0, y), "[", HORIZONTAL_ALIGNMENT_LEFT, -1, px, edge)
	var cells := _cells()
	var filled := clampf(actual / SCALE, 0.0, 1.0) * cells
	var target_cell := clampi(floori(ratio * cells), 0, cells - 1)
	var cell_h := minf(size.y * 0.5, 12.0)
	var top := (size.y - cell_h) * 0.5
	# A line whose money is not moving steps back; one that moves, or is being set, is bright.
	var lit := UiPalette.TEXT_FAINT if not editable else (UiPalette.TEXT if trend != "" or has_focus() else UiPalette.TEXT_DIM)
	if hue.a > 0.0:  # the line's own colour, as in the strip above; a moving line is the brighter
		lit = hue.lightened(0.25) if trend != "" or has_focus() else hue if editable else hue.darkened(0.35)
	for i in cells:
		draw_rect(Rect2(CELL_PX * (i + 1), top, CELL_PX - 2, cell_h), _cell_colour(i, filled, target_cell, lit))
	# Last, so no band can cover the target.
	draw_rect(Rect2(CELL_PX * (target_cell + 1), top, CELL_PX - 2, cell_h).grow(2.0), UiPalette.GOLD, false, 2.0)
	draw_string(font, Vector2(CELL_PX * (cells + 1), y), "]", HORIZONTAL_ALIGNMENT_LEFT, -1, px, edge)
	if trend != "":
		_draw_triangle(CELL_PX * (cells + 2) + 2)
