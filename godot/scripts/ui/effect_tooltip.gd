class_name EffectTooltip
extends RefCounted

## Hover text: a title, the plain text,
## then one line per effect, good in green and bad in red. The engine owns the
## numbers and whether a change is good; this only draws them.
##
## A line is an `effects_preview` row: {"text": "Growth +0.5 pts", "tone": 1},
## tone 1 good, -1 bad, 0 neutral (the engine has already read the direction).
## TOUCHES YOU builds its own rows as {"text", "value", "good"}.


const WRAP_CHARS := 40
const WRAP_WIDTH := 520.0
## Glossary lines under a hover, at most this many so it stays on screen.
## The first two terms used; the Codex has every entry in full.
const MOST_TERMS := 2

static var _glossary: Array = []  # [RegEx, "Term: first sentence"], longest name first


static func make(title: String, body: String, lines: Array) -> Control:
	var box := VBoxContainer.new()
	box.name = "EffectTooltip"
	box.add_theme_constant_override("separation", 2)
	if title != "":
		_label(box, title, UiPalette.GOLD)
	if body != "":
		var prose := _label(box, body, UiPalette.TEXT)
		prose.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		prose.custom_minimum_size.x = 320
	for i in lines.size():
		if lines[i] is Dictionary:
			var row := _label(box, line_text(lines[i]), ink(lines[i]))
			row.name = "Effect%d" % i
			# A long row wraps instead of widening the hover past the window.
			if row.text.length() > WRAP_CHARS:
				row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				row.custom_minimum_size.x = WRAP_WIDTH
	var said := PackedStringArray([title, body])
	for line in lines:
		if line is Dictionary:
			said.append(line_text(line))
	var terms := glossary_lines("\n".join(said))
	for i in terms.size():
		var term := _label(box, terms[i], UiPalette.TEXT_DIM)
		term.name = "Term%d" % i
		term.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		# Narrow enough that a short hover stays short of half the window's width.
		term.custom_minimum_size.x = 240
	return box


## "Term: first sentence" for the glossary terms `text` uses, in the order it
## first uses them.
static func glossary_lines(text: String) -> Array[String]:
	if _glossary.is_empty():
		_read_glossary()
	var left := text
	var found: Array = []
	for term: Array in _glossary:
		var hits: Array[RegExMatch] = (term[0] as RegEx).search_all(left)
		if hits.is_empty():
			continue
		found.append([hits[0].get_start(), term[1]])
		# Its words are spent: "Budget line" must not also read as "Budget".
		for hit in hits:
			left = left.left(hit.get_start()) + " ".repeat(hit.get_end() - hit.get_start()) + left.substr(hit.get_end())
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[String] = []
	for entry: Array in found.slice(0, MOST_TERMS):
		out.append(String(entry[1]))
	return out


static func _read_glossary() -> void:
	var terms: Array = (ContentRepository.load_all().get("lore", {}).get("glossary", {}).get("terms", []) as Array).duplicate()
	terms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["name"]).length() > String(b["name"]).length())
	for term: Dictionary in terms:
		var body := String(term["body"])
		var stop := body.find(". ")
		_glossary.append([RegEx.create_from_string("(?i)\\b%s\\b" % String(term["name"])),
			"%s: %s" % [term["name"], body if stop < 0 else body.left(stop + 1)]])


static func line_text(line: Dictionary) -> String:
	if line.has("tone"):
		return String(line.get("text", ""))
	var value := float(line.get("value", 0.0))
	var unit := String(line.get("unit", ""))
	var number := ("+" if value > 0.0 else ("−" if value < 0.0 else "")) + _num(absf(value))
	return "%s%s  %s" % [number, (" " + unit) if unit != "" else "", String(line.get("text", ""))]


static func ink(line: Dictionary) -> Color:
	if line.has("tone"):
		var tone := int(line["tone"])
		return UiPalette.GOOD if tone > 0 else (UiPalette.BAD if tone < 0 else UiPalette.TEXT)
	if not line.has("good"):
		return UiPalette.TEXT
	return UiPalette.GOOD if bool(line["good"]) else UiPalette.BAD


static func _num(v: float) -> String:
	return "%.0f" % v if v >= 10.0 or is_equal_approx(v, roundf(v)) else "%.1f" % v


static func _label(box: Control, text: String, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", colour)
	box.add_child(label)
	return label


## Gives any control the coloured hover, whatever its class: the plain
## tooltip is replaced by a panel that follows the pointer while it is over
## the control. Without rows the control keeps a plain text tooltip, and so
## does a disabled button: its body is why it is out of reach, which matters
## more than what it would have done.
static func attach(control: Control, title: String, body: String, rows: Array) -> void:
	if control is BaseButton and (control as BaseButton).disabled:
		rows = []
	control.set_meta("effect_hover", [title, body, rows])
	if rows.is_empty():
		control.tooltip_text = "\n".join(PackedStringArray([title, body].filter(func(s: String) -> bool: return s != "")))
		# An open coloured hover would keep showing what the control no longer does.
		_hide(control)
		return
	control.tooltip_text = ""
	if control.has_meta("effect_hover_wired"):
		return
	control.set_meta("effect_hover_wired", true)
	control.mouse_filter = Control.MOUSE_FILTER_STOP if control.mouse_filter == Control.MOUSE_FILTER_IGNORE else control.mouse_filter
	control.mouse_entered.connect(func() -> void: _show(control))
	control.mouse_exited.connect(func() -> void: _hide(control))
	control.tree_exiting.connect(func() -> void: _hide(control))


static var _layer: CanvasLayer
static var _owner: Control


static func _show(control: Control) -> void:
	var spec: Array = control.get_meta("effect_hover", [])
	if spec.is_empty() or (spec[2] as Array).is_empty():
		return
	_hide(null)
	_layer = CanvasLayer.new()
	_layer.name = "EffectHover"
	_layer.layer = 128
	var panel := PanelContainer.new()
	var frame := StyleBoxFlat.new()
	frame.bg_color = UiPalette.PANEL
	frame.border_color = UiPalette.EDGE
	frame.set_border_width_all(1)
	frame.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", frame)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := make(spec[0], spec[1], spec[2])
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	_layer.add_child(panel)
	control.get_tree().root.add_child(_layer)
	_owner = control
	var view := control.get_viewport_rect().size
	var at := control.get_global_mouse_position() + Vector2(16, 20)
	panel.reset_size()
	var size := panel.get_combined_minimum_size()
	panel.position = Vector2(minf(at.x, view.x - size.x - 4), minf(at.y, view.y - size.y - 4))


static func _hide(control: Control) -> void:
	if control != null and control != _owner:
		return
	if is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	_owner = null


## The open hover's panel, for tests.
static func shown() -> Control:
	return _layer.get_child(0) if is_instance_valid(_layer) else null
