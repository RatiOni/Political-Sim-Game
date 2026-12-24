class_name WorldTicker
extends Button

## The WORLD tier as one line along the bottom of the dashboard. It rotates
## through the month's world items every ROTATE_SECONDS, holds still under
## reduced motion, and opens the full wire when clicked. The line is the
## band's Footer label, so status notices still land on it until the next turn.

const ROTATE_SECONDS := 6.0

signal opened

var _items: Array = []
var _index := 0
var _turn := -1
var _timer := Timer.new()
var _line: Label


func _init() -> void:
	name = "WorldTicker"
	flat = true
	focus_mode = Control.FOCUS_ALL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tooltip_text = "Open the wire"
	_timer.wait_time = ROTATE_SECONDS
	_timer.timeout.connect(_rotate)
	add_child(_timer)
	pressed.connect(func() -> void: opened.emit())


## Takes over `line` (the band's Footer) as the visible text.
func adopt(line: Label) -> void:
	_line = line
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The world line reads in full text, not the band's muted tone: it is news.
	_line.add_theme_color_override("font_color", UiPalette.TEXT)
	_line.clip_text = true
	_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	custom_minimum_size.y = maxf(24.0, _line.get_combined_minimum_size().y)
	add_child(_line)


## A new turn takes the line back from any status notice left on it, even when
## the items are the same ("Hidden in Options." never changes on its own).
func show_items(titles: Array, turn := -1) -> void:
	if titles == _items and turn == _turn:
		return
	_turn = turn
	_items = titles.duplicate()
	_index = 0
	_show()
	if _items.size() > 1 and not Overlay.reduced_motion(self):
		_timer.start()
	else:
		_timer.stop()


func current() -> String:
	return "" if _items.is_empty() else String(_items[_index])


func _rotate() -> void:
	if _items.is_empty() or Overlay.reduced_motion(self):
		_timer.stop()
		return
	_index = (_index + 1) % _items.size()
	_show()


func _show() -> void:
	if _line != null:
		_line.text = current() if not _items.is_empty() else "The wire is quiet."
