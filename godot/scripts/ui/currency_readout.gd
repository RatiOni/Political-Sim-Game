class_name CurrencyReadout
extends Control

## One pool in the header: `PC  42 ▲3.1`. Fixed width, so no figure can widen
## the window. Key in dim ink, value in full ink, the monthly change green
## when it rises and amber when it falls — never red, a falling pool is not
## an alarm — except a gain at its floor while the pool is nearly empty. Its
## tooltip says where the gain comes from (BreakdownText).

const WIDTH := 112.0
const WIDTH_COMPACT := 88.0
const HEIGHT := 22.0
const NEARLY_EMPTY := 5.0

var key := "PC"
var value := 0.0
var gain := 0.0
var at_floor := false
var _compact := false


func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _get_minimum_size() -> Vector2:
	return custom_minimum_size


func set_compact(compact: bool) -> void:
	_compact = compact
	custom_minimum_size = Vector2(WIDTH_COMPACT if compact else WIDTH, HEIGHT)
	queue_redraw()


## `model` is the snapshot's {value, gain, breakdown}; `explanation` heads the tooltip.
func show_model(model: Dictionary, explanation: String) -> void:
	value = float(model.get("value", 0.0))
	gain = float(model.get("gain", 0.0))
	var breakdown: Dictionary = model.get("breakdown", {})
	at_floor = bool(model.get("at_floor", false))
	tooltip_text = _tooltip(explanation, breakdown) + _unsettled(model.get("unsettled_laws", []))
	queue_redraw()


func label_text() -> String:
	return "%s  %.0f %s%.1f" % [key, value, "▲" if gain >= 0.0 else "▼", absf(gain)]


func _tooltip(explanation: String, breakdown: Dictionary) -> String:
	# The engine sends the base apart from the terms; both are part of the gain.
	var terms: Dictionary = breakdown.get("terms", {}).duplicate()
	if absf(float(breakdown.get("base", 0.0))) >= 0.05:
		terms["base"] = float(breakdown["base"])
	var lines := "%s\n\n%+.1f a month:" % [explanation, gain]
	var names := terms.keys()
	names.sort_custom(func(a, b) -> bool: return absf(float(terms[a])) > absf(float(terms[b])))
	for name in names:
		if absf(float(terms[name])) >= 0.05:
			var shown := String(name)
			lines += "\n%+.1f  %s" % [float(terms[name]), shown.substr(0, 1).to_upper() + shown.substr(1)]
	return lines


## Laws still charging upkeep, and the month each one settles.
func _unsettled(laws: Array) -> String:
	if laws.is_empty():
		return ""
	var text := "\n\nStill settling:"
	for law in laws:
		text += "\n%s (settles in month %d)" % [law.get("name", ""), int(law.get("settles_turn", 0))]
	return text


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var px := get_theme_font_size("font_size", "Label")
	var y := (size.y + font.get_ascent(px) - font.get_descent(px)) * 0.5
	var x := 0.0
	var key_text := ("%s " if _compact else "%s  ") % key
	draw_string(font, Vector2(x, y), key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiPalette.TEXT_DIM)
	x += font.get_string_size(key_text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var value_text := ("%.0f" if _compact else "%.0f ") % value
	draw_string(font, Vector2(x, y), value_text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiPalette.TEXT)
	x += font.get_string_size(value_text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var tone := UiPalette.GOOD if gain >= 0.0 else UiPalette.GOLD
	if at_floor and value < NEARLY_EMPTY:
		tone = UiPalette.BAD
	draw_string(font, Vector2(x, y), "%s%.1f" % ["▲" if gain >= 0.0 else "▼", absf(gain)],
		HORIZONTAL_ALIGNMENT_LEFT, maxf(0.0, size.x - x), px, tone)
