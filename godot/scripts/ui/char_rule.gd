class_name CharRule
extends Control

## A vertical rule made of │ glyphs, as tall as its container makes it: the
## character-cell look without a label's text deciding the layout's height.

const GLYPH := "│"


func _init() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	var font := get_theme_font("font", "Label")
	custom_minimum_size.x = font.get_string_size(GLYPH, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size", "Label")).x
	resized.connect(queue_redraw)


func _draw() -> void:
	var font := get_theme_font("font", "Label")
	var font_size := get_theme_font_size("font_size", "Label")
	var step := font.get_height(font_size)
	var y := font.get_ascent(font_size)
	while y <= size.y:
		draw_string(font, Vector2(0, y), GLYPH, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UiPalette.TEXT_FAINT)
		y += step
