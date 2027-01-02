class_name EffectText
extends RichTextLabel

## Effect lines with each effect in its
## own colour, good in green and bad in red as the engine's tone says, the
## sign kept beside the colour so the line still reads in greyscale. A head
## ("If you do nothing: Refuse.") and neutral effects keep the line's colour.
##
## RichTextLabel has no line cap or ellipsis of its own, so this keeps the two
## the dashboard's fit rules rely on:
## - `max_lines_visible`: the block is that many lines tall and clips the rest;
## - `one_line`: no wrap. When the line is too long the effects drop their
##   explanations (after ": ") so every figure stays; only then is it cut with
##   an ellipsis, the whole line on hover.
## `plain()` is the text as read; `text` holds the colours.

const SEP := " · "
const ELLIPSIS := "…"

## Between effects: " · " on a line, "\n" for a list one effect per line.
var separator := SEP
var max_lines_visible := 0
var one_line := false
var text_overrun_behavior := TextServer.OVERRUN_TRIM_ELLIPSIS
var _head := ""
var _parts: Array = []


func _init() -> void:
	bbcode_enabled = true
	scroll_active = false
	fit_content = false
	clip_contents = true
	selection_enabled = false
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	resized.connect(_rebuild)


## An effect without its explanation: what follows ": ", " (" or ", " goes when
## the figure stands before it. "Revenue -23 M a year: why" loses its why;
## "Met: hardship -3" and "services +2, hardship -3" stay whole.
static func short(effect: String) -> String:
	for cut: Array in [[": ", "[+-][0-9]"], [" (", "[+-][0-9]"], [", ", "[0-9]"]]:
		var at := effect.find(cut[0])
		if at > 0 and RegEx.create_from_string("[0-9]").search(effect.left(at)) != null \
				and RegEx.create_from_string(cut[1]).search(effect.substr(at)) == null:
			effect = effect.left(at)
	return effect


## `parts`: rows {text, tone} (the engine's effects_preview), tone 1 good,
## -1 bad, 0 the line's own colour.
func show_effects(head: String, parts: Array) -> void:
	_head = head
	_parts = parts
	autowrap_mode = TextServer.AUTOWRAP_OFF if one_line else TextServer.AUTOWRAP_WORD_SMART
	_rebuild()


## The text as the player reads it.
func plain() -> String:
	return _head + separator.join(PackedStringArray(_parts.map(func(p: Dictionary) -> String: return String(p.get("text", "")))))


## The text as drawn, cut to the line when `one_line`.
func shown() -> String:
	return get_parsed_text()


static func ink(tone: int) -> Color:
	return UiPalette.GOOD if tone > 0 else (UiPalette.BAD if tone < 0 else Color(0, 0, 0, 0))


static func escape(text: String) -> String:
	return text.replace("[", "[lb]")


static func part_code(part: Dictionary) -> String:
	var body := escape(String(part.get("text", "")))
	var tone := int(part.get("tone", 0))
	if tone == 0:
		return body
	return "[color=#%s]%s[/color]" % [ink(tone).to_html(false), body]


func _rebuild() -> void:
	if not one_line:
		text = escape(_head) + separator.join(PackedStringArray(_parts.map(part_code)))
		_hold_lines()
		return
	# One line: as many effects as fit, the rest cut with an ellipsis.
	var font := get_theme_font("normal_font")
	var px := get_theme_font_size("normal_font_size")
	var room := size.x
	var shown_plain := _head
	var code := escape(_head)
	var brief := room > 0.0 and font.get_string_size(plain(), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room
	for i in _parts.size():
		var piece := String(_parts[i].get("text", ""))
		if brief:
			piece = short(piece)
		var sep := SEP if i > 0 else ""
		var tail := ELLIPSIS if i < _parts.size() - 1 else ""
		if room > 0.0 and font.get_string_size(shown_plain + sep + piece + tail, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
			# Cut inside this piece, keeping its colour, so the line always ends in an ellipsis.
			var cut := piece
			while cut.length() > 0 and font.get_string_size(shown_plain + sep + cut + ELLIPSIS, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room:
				cut = cut.substr(0, cut.length() - 1)
			code += sep + part_code({"text": cut.strip_edges() + ELLIPSIS, "tone": _parts[i].get("tone", 0)}) if cut != "" else ELLIPSIS
			text = code
			return
		shown_plain += sep + piece
		code += sep + part_code({"text": piece, "tone": _parts[i].get("tone", 0)})
	text = code


func _hold_lines() -> void:
	if max_lines_visible <= 0:
		return
	var font := get_theme_font("normal_font")
	var line_h := font.get_height(get_theme_font_size("normal_font_size")) + get_theme_constant("line_separation")
	custom_minimum_size.y = ceilf(line_h * max_lines_visible)
