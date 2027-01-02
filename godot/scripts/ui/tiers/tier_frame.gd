class_name TierFrame
extends PanelContainer

## The shared body of the NEEDS YOU and TOUCHES YOU panels: a coloured frame,
## a heading and a fixed number of fixed-height rows that are blanked, never
## hidden, so the panel is the same size whatever the month brings. A row
## emits `route_requested` with the route its item carries.

signal route_requested(route: Dictionary)

var _rows: Array[Button] = []
var _routes: Array = []
var _colour := UiPalette.TEXT_DIM
var _frame: StyleBoxFlat
var _heading: Label
var _band: StyleBoxFlat
## How much of its colour an empty box's heading bar keeps: dark words still read on it.
const QUIET_BAR := 0.9
var _quiet := false
var _compact_rows := 0
var _wrapped: Array[Label] = []
## Wrap onto two lines at 720 too (This Month, Touches You): one line cut
## "GO TO ANERA BEFORE IT SPREA…" (review of 8294f68).
var wrap_compact := false


## `row_count` rows show in a compact window, `wide_rows` in a tall one
## The count follows the window, never the month.
func _setup(panel_name: String, heading_text: String, colour: Color, row_count: int, row_height: float, wide_rows := 0) -> void:
	name = panel_name
	_compact_rows = row_count
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_colour = colour
	var frame := StyleBoxFlat.new()
	_frame = frame
	frame.bg_color = UiPalette.PANEL
	frame.border_color = colour
	frame.set_border_width_all(1)
	frame.set_content_margin_all(4)
	add_theme_stylebox_override("panel", frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	add_child(column)
	var heading := Label.new()
	heading.name = "Heading"
	heading.text = heading_text
	heading.theme_type_variation = &"Section"
	column.add_child(heading)
	_band = StyleBoxFlat.new()
	_band.content_margin_left = 4.0
	heading.add_theme_stylebox_override("normal", _band)
	_heading = heading
	_shade(colour)
	for i in maxi(row_count, wide_rows):
		var row := TipRow.new()
		row.name = "Row%d" % i
		row.flat = true
		row.clip_text = true
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		# Wide-only rows ask for nothing: the briefs copy this column's minimum once,
		# and a stale taller one would overflow a window later shrunk to 720.
		row.custom_minimum_size = Vector2(0, row_height if i < row_count else 0.0)
		# Rows share whatever height the column gives the panel.
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.focus_mode = Control.FOCUS_NONE
		row.pressed.connect(func() -> void:
			if i < _routes.size() and not (_routes[i] as Dictionary).is_empty():
				route_requested.emit(_routes[i]))
		column.add_child(row)
		_rows.append(row)


## Tall windows show every row; compact ones the first `row_count`.
func set_wide(wide: bool) -> void:
	# At 720 the frames close up a little so THIS MONTH's choices get two lines.
	_frame.set_content_margin_all(4 if wide else 2)
	for i in _rows.size():
		_rows[i].visible = wide or i < _compact_rows
	# Compact rows are one line tall: there the text trims instead of wrapping.
	for label in _wrapped:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wide or wrap_compact else TextServer.AUTOWRAP_OFF
	size_flags_stretch_ratio = float(shown_rows())


func shown_rows() -> int:
	return _rows.filter(func(r: Button) -> bool: return r.visible).size()


## A label that wraps onto a second line in a tall window, and trims with
## an ellipsis after that; its minimum stays one line, so text never sizes
## the row. `set_wide` switches the wrap.
func wrap_line(label: Label) -> void:
	_wrapped.append(label)
	label.max_lines_visible = 2
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## A fixed one-line label inside a row; the row's own text stays empty.
static func line(row: Control, label_name: String, variation: StringName, colour: Color) -> Label:
	var label := Label.new()
	label.name = label_name
	label.theme_type_variation = variation
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", colour)
	row.add_child(label)
	return label


## The frame line and the solid heading bar, in the box's own colour with dark
## words; an empty box keeps its colour and loses its strength.
func _shade(colour: Color) -> void:
	_frame.border_color = UiPalette.WINDOW.lerp(colour, 0.35) if _quiet else colour
	_band.bg_color = UiPalette.WINDOW.lerp(colour, QUIET_BAR) if _quiet else colour
	_frame.bg_color = UiPalette.PANEL.lerp(colour, 0.045)
	_heading.add_theme_color_override("font_color", UiPalette.WINDOW)


## An empty panel is quiet: its frame line goes dim, and `title` reads a short plain line instead of
## a headline. Pass `quiet = false` to give the title back.
func set_quiet(quiet: bool, title: Label, variation: StringName, colour: Color) -> void:
	_quiet = quiet
	_shade(_colour)
	title.theme_type_variation = &"" if quiet else variation
	title.add_theme_color_override("font_color", UiPalette.TEXT_DIM if quiet else colour)


## A row whose hover lists its effects in colour when it has any
## (`effect_lines`, see EffectTooltip); otherwise the plain text hover.
## The first line of `tooltip_text` is the hover's title.
class TipRow extends Button:
	var effect_lines: Array = []

	func _make_custom_tooltip(for_text: String) -> Object:
		if effect_lines.is_empty():
			return null
		var parts := for_text.split("\n", true, 1)
		return EffectTooltip.make(parts[0], parts[1] if parts.size() > 1 else "", effect_lines)
