class_name FindOverlay
extends Overlay

## Find: one text field and a kind dropdown over `FindIndex`, results as rows
## that open the thing they name. The overlay is a fixed size whatever the
## results, so nothing moves while the player types. Choosing a row closes the
## overlay first, then says where to go (`picked`); the app does the going.

signal picked(route: Dictionary)

const WIDTH := 700.0
const LIST_HEIGHT := 360.0
const ROW_HEIGHT := 28.0
## Rows drawn at most; the rest are a count, because a longer list is not read.
const MAX_ROWS := 40
const HINT := "Laws, parties, ministers, commitments, countries, regions and the codex."

var _index: Array = []
var _field := LineEdit.new()
var _kind := OptionButton.new()
var _list := VBoxContainer.new()


static func open(host: Node, index: Array) -> FindOverlay:
	var overlay := FindOverlay.new()
	overlay.name = "FindOverlay"
	overlay.set_title("Find")
	overlay._index = index
	overlay._build()
	host.add_child(overlay)
	overlay._field.grab_focus.call_deferred()
	overlay._refresh()
	return overlay


func _build() -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	_field.name = "FindField"
	_field.placeholder_text = "Type a name or a word"
	_field.custom_minimum_size = Vector2(WIDTH - 200.0 - 12.0, 36)
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.text_changed.connect(func(_text: String) -> void: _refresh())
	_field.text_submitted.connect(func(_text: String) -> void: _pick_first())
	_field.keep_editing_on_text_submit = true  # Enter with no match: keep typing
	top.add_child(_field)
	_kind.name = "FindKind"
	_kind.custom_minimum_size = Vector2(200, 36)
	for kind: Array in FindIndex.KINDS:
		_kind.add_item(String(kind[1]))
	_kind.item_selected.connect(func(_i: int) -> void: _refresh())
	top.add_child(_kind)
	body.add_child(top)
	var scroll := ScrollContainer.new()
	scroll.name = "FindResults"
	scroll.custom_minimum_size = Vector2(WIDTH, LIST_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.name = "FindRows"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	body.add_child(scroll)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	var close_button := CellButton.new()
	close_button.name = "CloseFindButton"
	close_button.text = "Close"
	close_button.custom_minimum_size = Vector2(160, 44)
	close_button.pressed.connect(close)
	footer.add_child(close_button)
	body.add_child(footer)


## The kind id the dropdown shows.
func kind() -> String:
	return String(FindIndex.KINDS[_kind.selected][0])


func _results() -> Array:
	return FindIndex.search(_index, _field.text, kind())


func _refresh() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var found := _results()
	if found.is_empty():
		_list.add_child(_note(HINT if _field.text.strip_edges().is_empty() and kind() == "all" else "Nothing found."))
		return
	for i in mini(found.size(), MAX_ROWS):
		_list.add_child(_row(found[i], kind() == "all"))
	if found.size() > MAX_ROWS:
		_list.add_child(_note("%d more. Type more to narrow it." % (found.size() - MAX_ROWS)))


## A row leads with its kind only when the list mixes kinds.
func _row(item: Dictionary, with_kind: bool) -> CellButton:
	var row := CellButton.new()
	row.name = "Result_%s" % item["kind"]
	row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.text = "%s — %s" % [item["name"], item["line"]]
	if with_kind:
		row.text = "%s / %s" % [FindIndex.SINGULAR[item["kind"]], row.text]
	row.tooltip_text = row.text
	row.set_meta("route", item["route"])
	row.pressed.connect(_pick.bind(item["route"]))
	return row


func _note(text: String) -> Label:
	var note := Label.new()
	note.theme_type_variation = &"Muted"
	note.text = text
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return note


func _pick_first() -> void:
	var found := _results()
	if not found.is_empty():
		_pick(found[0]["route"])


func _pick(route: Dictionary) -> void:
	close()
	picked.emit(route)
