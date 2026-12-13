class_name EventFlash
extends Control

## A newsreel title card for a national moment (an election): the screen
## burns to cream, a shockwave runs out, a headline surfaces from a wall of
## rolling capitals with the result beneath it, then the card fades and the
## desk returns. Only the dark card goes through `AsciiConvert`; every word sits
## above it, so the result stays sharp.
## It never takes input, so the game carries on underneath.

const HOLD := 4.6
const FADE := 0.9

var headline := "ELECTION"
var lines: Array[String] = []
var _clock := 0.0
var _ascii: AsciiConvert
## Drawn above the converter so the result text is never turned into glyphs.
var _text := Control.new()


static func show_on(host: Control, title: String, details: Array[String]) -> EventFlash:
	var card := EventFlash.new()
	card.headline = title
	card.lines = details
	host.add_child(card)
	return card


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_level = true
	z_index = 100
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size
	_ascii = AsciiConvert.cover(self, "dusk")
	_ascii.burst(Vector2(0.5, 0.42), 2.2)
	var reveal := TitleReveal.new()
	reveal.word = headline
	reveal.cols = maxi(headline.length() + 6, 15)
	reveal.font_size = 64
	reveal.position = Vector2(0, size.y * 0.30)
	reveal.size = Vector2(size.x, 64 * 3.4)
	reveal.wall_rest = 0.0
	add_child(reveal)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_text.draw.connect(_draw_text)
	add_child(_text)


func _process(delta: float) -> void:
	_clock += delta
	if _clock > HOLD:
		modulate.a = clampf(1.0 - (_clock - HOLD) / FADE, 0.0, 1.0)
	if _clock > HOLD + FADE:
		queue_free()
	_text.queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiPalette.WINDOW, true)


func _draw_text() -> void:
	var font := get_theme_font("font", "Label")
	var y := size.y * 0.30 + 64 * 3.6
	for i in lines.size():
		var appear := clampf((_clock - 2.4 - i * 0.35) / 0.4, 0.0, 1.0)
		if appear <= 0.0:
			continue
		var text := lines[i].to_upper()
		var fs := 26 if i == 0 else 20
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_text.draw_string(font, Vector2((size.x - w) * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(UiPalette.TEXT, appear) if i == 0 else Color(UiPalette.GOLD, appear))
		y += fs * 1.6
	for k in 2:   # newsreel rules above and below the result
		var ry := size.y * (0.27 if k == 0 else 0.80)
		_text.draw_rect(Rect2(size.x * 0.25, ry, size.x * 0.5, 2.0), Color(UiPalette.GOLD_DARK, 0.6), true)
