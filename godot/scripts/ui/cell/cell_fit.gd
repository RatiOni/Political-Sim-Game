class_name CellFit
extends RefCounted

## One width rule for desk headers and table name cells: a control is given at
## least the width its whole label paints at, so a heading, a tab or a name is
## never cut to "[ POLI…]". Free text that may be long (a row's claim, a list of
## countries) trims instead, with the whole of it on hover; that is not this.

## Space a button keeps either side of its painted "[ LABEL ]" (CellButton and
## ButtonSkin both draw inside size.x - 16 when left-aligned, - 8 centred).
const PAD := 16.0


## The width the control's full label paints at, in the game font.
static func label_width(control: Control) -> float:
	var font := control.get_theme_font("font", "Label")
	var px := control.get_theme_font_size("font_size", "Label")
	return font.get_string_size(full_text(control), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


static func full_text(control: Control) -> String:
	if control is CellButton:
		return (control as CellButton).label_text()
	if control is Button:
		return ButtonSkin.label_text(control as Button)
	if control is Label:
		var label := control as Label
		return label.text.to_upper() if label.uppercase else label.text
	return ""


## True when the control draws less than its whole label.
static func elided(control: Control) -> bool:
	if not control.is_visible_in_tree() or full_text(control).strip_edges() in ["", "[  ]", "[]"]:
		return false
	# A skinned stock button paints exactly as ButtonSkin does: if "[ TEXT ]"
	# is too wide it tries "[TEXT]" (tight brackets, still whole), and only
	# then cuts. Mirror that, so whole tight text is not called cut.
	if control is Button and not control is CellButton and control.has_meta("cell_skin"):
		var b := control as Button
		var font := b.get_theme_font("font", "Label")
		var px := b.get_theme_font_size("font_size", "Label")
		var tight := "[%s]" % ButtonSkin.inner_text(b)
		return font.get_string_size(tight, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > ButtonSkin._avail(b) + 0.5
	var room := control.size.x
	if control is Button:
		room -= PAD
	return label_width(control) > room + 0.5


## Give the control at least its label's width (never shrinks a wider caller size).
static func fit(control: Control) -> void:
	var pad := PAD if control is Button else 0.0
	control.custom_minimum_size.x = maxf(control.custom_minimum_size.x, ceilf(label_width(control) + pad))


## Fit every button in a header row.
static func fit_row(row: Node) -> void:
	for child in row.get_children():
		if child is Button and (child as Control).visible:
			fit(child as Control)
