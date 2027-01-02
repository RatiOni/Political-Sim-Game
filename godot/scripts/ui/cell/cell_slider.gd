class_name CellSlider
extends Range

## `[▓▓▓▓▓▓░░░░░░] 47 %` - a gauge you can drive. Left/right step it; click or
## drag sets it from x. Its size is fixed; the value never changes it.

const CELL_PX := 10
const CELLS := 14

## Left-button release after a press/drag; true if the value moved since the press.
signal drag_ended(value_changed: bool)

var editable := true
## Off where the caller prints the real figure beside the gauge.
var show_readout := true:
	set(on):
		show_readout = on
		queue_redraw()
var _dragging := false
var _press_value := 0.0
## The filled cells' colour; clear keeps the plain ink.
var hue := Color(0, 0, 0, 0)


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(CELL_PX * CELLS + 80, 24)
	changed.connect(queue_redraw)
	value_changed.connect(func(_v: float) -> void: queue_redraw())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _cells() -> int:
	return maxi(4, floori((maxf(size.x, custom_minimum_size.x) - 80.0) / CELL_PX))


func _gauge_rect() -> Rect2:
	return Rect2(CELL_PX, 0, CELL_PX * _cells(), size.y)


func _gui_input(event: InputEvent) -> void:
	if not editable:
		return
	if event.is_action_pressed("ui_left"):
		value -= step
		accept_event()
	elif event.is_action_pressed("ui_right"):
		value += step
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_value = value
			_dragging = true
			_set_from_x(event.position.x)
		elif _dragging:
			_dragging = false
			drag_ended.emit(not is_equal_approx(value, _press_value))
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_set_from_x(event.position.x)
		accept_event()


func _set_from_x(x: float) -> void:
	var r := _gauge_rect()
	ratio = clampf((x - r.position.x) / r.size.x, 0.0, 1.0)


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var px := get_theme_font_size("font_size", "Label")
	var y := (size.y + font.get_ascent(px) - font.get_descent(px)) * 0.5
	var lit := UiPalette.TEXT_FAINT if not editable else (UiPalette.GOLD if has_focus() else UiPalette.TEXT)
	if hue.a > 0.0:
		lit = hue
	var edge := UiPalette.GOLD if has_focus() else UiPalette.EDGE
	draw_string(font, Vector2(0, y), "[", HORIZONTAL_ALIGNMENT_LEFT, -1, px, edge)
	var cells := _cells()
	var filled := ratio * cells
	# Cells are drawn as rects, not block glyphs: a block glyph is taller than
	# its line in the theme font and overlaps the rows above and below.
	var cell_h := minf(size.y * 0.5, 12.0)
	var top := (size.y - cell_h) * 0.5
	for i in cells:
		# The leading cell passes through partial density (brief section 5).
		var cover := clampf(filled - i, 0.0, 1.0)
		var colour := UiPalette.TRACK if cover <= 0.0 else (Color(lit, 0.55) if cover < 0.5 else lit)
		draw_rect(Rect2(CELL_PX * (i + 1), top, CELL_PX - 2, cell_h), colour)
	draw_string(font, Vector2(CELL_PX * (cells + 1), y), "]", HORIZONTAL_ALIGNMENT_LEFT, -1, px, edge)
	if show_readout:
		draw_string(font, Vector2(CELL_PX * (cells + 2) + 6, y), "%3d %%" % roundi(ratio * 100.0),
			HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiPalette.TEXT)
