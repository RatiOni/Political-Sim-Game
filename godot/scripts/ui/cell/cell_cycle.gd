class_name CellCycle
extends CellButton

## Replaces OptionButton: `< INTERFACE 100% >`. Press or right steps forward,
## left steps back, both wrap. No popup list: the options are few and a
## dropdown is a stock widget the brief rules out.

signal item_selected(index: int)

var selected := -1
var _items: PackedStringArray = []
var _meta: Array = []
var _off: Array = []

var item_count: int:
	get:
		return _items.size()


func _init() -> void:
	super()
	pressed.connect(func() -> void: _step(1))


func add_item(item: String) -> void:
	_items.append(item)
	_meta.append(null)
	_off.append(false)
	if selected == -1:
		selected = 0
	queue_redraw()


func add_icon_item(_icon: Texture2D, text: String) -> void:
	add_item(text)


func clear() -> void:
	_items.clear()
	_meta.clear()
	_off.clear()
	selected = -1
	queue_redraw()


func get_item_text(i: int) -> String:
	return _items[i]


func set_item_metadata(i: int, v: Variant) -> void:
	_meta[i] = v


func get_item_metadata(i: int) -> Variant:
	return _meta[i]


func set_item_disabled(i: int, b: bool) -> void:
	_off[i] = b
	queue_redraw()


func is_item_disabled(i: int) -> bool:
	return _off[i]


## Silent: emits nothing, like OptionButton.select.
func select(index: int) -> void:
	selected = index
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left"):
		_step(-1)
		accept_event()
	elif event.is_action_pressed("ui_right"):
		_step(1)
		accept_event()


## Next enabled item in `delta`'s direction, wrapping; nothing if all disabled.
func _step(delta: int) -> void:
	var n := _items.size()
	for k in range(1, n + 1):
		var j := posmod(selected + delta * k, n)
		if not _off[j]:
			selected = j
			queue_redraw()
			item_selected.emit(selected)
			return


func ink() -> Color:
	if selected >= 0 and selected < _off.size() and _off[selected]:
		return UiPalette.TEXT_FAINT
	return super()


func label_text() -> String:
	var shown := _items[selected] if selected >= 0 and selected < _items.size() else ""
	return "< %s >" % shown.to_upper()


## Trims the selected item, not `text` (empty on a cycle), keeping both arrows.
func fitted_text(font: Font, px: int, avail: float) -> String:
	var inner := (_items[selected] if selected >= 0 and selected < _items.size() else "").to_upper()
	while inner.length() > 0:
		inner = inner.substr(0, inner.length() - 1).strip_edges()
		var s := "< %s…>" % inner
		if font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= avail:
			return s
	return "<…>"
