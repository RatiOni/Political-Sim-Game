class_name CellButton
extends Button

## A button drawn as `[ LABEL ]` in the cell font. The size is fixed by the
## caller (custom_minimum_size), never by its text, so a relabel moves nothing.

const CELL_PX := 10


func _init() -> void:
	flat = true
	clip_text = true
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(160, 36)
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	# The label is drawn in _draw; Button's own text stays the value tests read.
	add_theme_color_override("font_color", Color.TRANSPARENT)
	add_theme_color_override("font_hover_color", Color.TRANSPARENT)
	add_theme_color_override("font_pressed_color", Color.TRANSPARENT)
	add_theme_color_override("font_focus_color", Color.TRANSPARENT)
	add_theme_color_override("font_disabled_color", Color.TRANSPARENT)
	add_theme_color_override("font_hover_pressed_color", Color.TRANSPARENT)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _get_minimum_size() -> Vector2:
	return Vector2.ZERO  # custom_minimum_size alone decides


func ink() -> Color:
	if disabled or get_meta("struck", false):
		return UiPalette.TEXT_FAINT
	if ButtonSkin.is_main(self):
		return UiPalette.WINDOW  # dark ink on the solid block
	if get_meta("active", false):
		return UiPalette.GOLD
	if has_focus() or is_hovered():
		return UiPalette.GOLD
	# Meta "quiet": a small control repeated down a list, dim until it is wanted.
	return UiPalette.TEXT_DIM if get_meta("quiet", false) else UiPalette.TEXT


func label_text() -> String:
	return "[ %s ]" % text


## What to draw when label_text() is wider than the control: never a glyph cut
## in half. Buttons keep their brackets and end in an ellipsis.
func fitted_text(font: Font, px: int, avail: float) -> String:
	var inner := text
	while inner.length() > 0:
		inner = inner.substr(0, inner.length() - 1).strip_edges()
		var s := "[ %s…]" % inner
		if font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= avail:
			return s
	return "[…]"


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var px := get_theme_font_size("font_size", "Label")
	var colour := ink()
	if get_meta("active", false) and not disabled:
		ButtonSkin.paint_here(self, size)
	ButtonSkin.paint_main(self)
	if has_focus():
		ButtonSkin.paint_ring(self)
	var s := label_text()
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var avail := size.x - (16.0 if alignment == HORIZONTAL_ALIGNMENT_LEFT else 8.0)
	if w > avail:
		s = fitted_text(font, px, avail)
		w = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var x := 12.0 if alignment == HORIZONTAL_ALIGNMENT_LEFT else maxf(4.0, (size.x - w) * 0.5)
	var y := (size.y + font.get_ascent(px) - font.get_descent(px)) * 0.5
	ButtonSkin.draw_words(self, font, Vector2(x, y), s, size.x - x - 4.0, px, colour)
	if get_meta("struck", false):
		# Done items: one rule through the text, inside the brackets.
		var bracket := font.get_string_size("[ ", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var mid := roundf(y - font.get_ascent(px) * 0.35)
		draw_line(Vector2(x + bracket, mid), Vector2(x + w - bracket, mid), colour, 1.0)
