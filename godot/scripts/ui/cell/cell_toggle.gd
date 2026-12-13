class_name CellToggle
extends CellButton

## `[X] AUTOSAVE` / `[ ] AUTOSAVE`. A Button in toggle mode, so `toggled` and
## `button_pressed` behave exactly as CheckButton did.


func _init() -> void:
	super()
	toggle_mode = true
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggled.connect(func(_on: bool) -> void: queue_redraw())


func label_text() -> String:
	return "[%s] %s" % ["X" if button_pressed else " ", text.to_upper()]


## A toggle too narrow for its label keeps the box and as many words as fit,
## ending in "…"; the whole label is on hover. Never the box alone, which said
## nothing (review of 8294f68: a blank checkbox in Options at 720).
func fitted_text(font: Font, px: int, avail: float) -> String:
	if tooltip_text == "":
		tooltip_text = text
	var box := "[%s] " % ("X" if button_pressed else " ")
	var inner := text.to_upper()
	while inner.length() > 0:
		inner = inner.substr(0, inner.length() - 1).strip_edges()
		var s := box + inner + "…"
		if font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= avail:
			return s
	return box.strip_edges()
