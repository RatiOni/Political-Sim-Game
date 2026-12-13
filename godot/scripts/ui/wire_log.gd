class_name WireLog
extends VBoxContainer

## The dispatch wire as a console log: one line per dispatch, newest at the
## bottom. A line that was not on the wire before types on in bright text and
## steps down to the resting tone in a few discrete steps, not a fade. Nothing
## is rebuilt while the wire is unchanged - the clock pushes a snapshot every
## day, and rebuilding identical lines read as the panel twitching.

const SETTLE_SECONDS := 1.0
const SETTLE_STEPS := 4
const STAGGER_SECONDS := 0.25
var REST: Color = UiPalette.TEXT_DIM

## Raised when fresh lines arrive, so the panel's heading can glow.
signal arrived

var _seen: Dictionary = {}
var _rows_key := 0
var _primed := false
## Label -> seconds since it arrived (negative while staggered).
var _settling: Dictionary = {}


## A colour scheme change: the resting ink follows it (UiPalette.refresh_tree).
func _scheme_changed(from: String, to: String) -> void:
	REST = UiPalette.recolour(REST, from, to)


func _init() -> void:
	name = "WireLog"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)


func show_rows(rows: Array, empty_text: String) -> void:
	var key := [rows, empty_text].hash()
	if key == _rows_key and get_child_count() > 0:
		return
	_rows_key = key
	_settling.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var primed := _primed
	_primed = true
	if rows.is_empty():
		_add(empty_text, false, 0)
		_seen.clear()
		return
	var seen := {}
	var fresh_count := 0
	for i in rows.size():
		var text := str(rows[i])
		var fresh := primed and not _seen.has(text)
		_add(text, fresh, fresh_count)
		if fresh:
			fresh_count += 1
		seen[text] = true
	_seen = seen
	if fresh_count > 0:
		arrived.emit()


func _add(text: String, fresh: bool, order: int) -> void:
	var line := Label.new()
	line.text = text
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_theme_color_override("font_color", REST)
	add_child(line)
	_caps_if_single_line.call_deferred(line)
	if not fresh or Overlay.reduced_motion(self):
		return
	line.add_theme_color_override("font_color", UiPalette.TEXT)
	_settling[line] = -(mini(order, 6) * STAGGER_SECONDS)
	if is_inside_tree():
		Arrive.type_on(line, mini(order, 6) * STAGGER_SECONDS)


## Short lines read in capitals; wrapped prose keeps its case. Decided once, and
## only if the capitals still fit, so the row never changes height.
func _caps_if_single_line(line: Label) -> void:
	if not is_instance_valid(line) or line.get_line_count() != 1:
		return
	var f := line.get_theme_font("font")
	var px := line.get_theme_font_size("font_size")
	if f.get_string_size(line.text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= line.size.x:
		line.uppercase = true


func _process(delta: float) -> void:
	for line in _settling.keys():
		if not is_instance_valid(line):
			_settling.erase(line)
			continue
		var age: float = _settling[line] + delta
		_settling[line] = age
		if age < 0.0:
			continue
		var step := floori(age / SETTLE_SECONDS * SETTLE_STEPS)
		if step >= SETTLE_STEPS:
			line.add_theme_color_override("font_color", REST)
			_settling.erase(line)
		else:
			line.add_theme_color_override("font_color", UiPalette.TEXT.lerp(REST, float(step) / SETTLE_STEPS))
