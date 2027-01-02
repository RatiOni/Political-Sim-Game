class_name Codex
extends Overlay

## The encyclopedia of Ardenia over `CodexModel.sections`: sections, then
## entries, then a reading pane, in three columns ruled with │. The current
## section and entry are flagged (`metadata/active`; CellButton inks it gold). The
## reading line is capped at about seventy characters; the rest of the pane
## stays empty rather than stretching the text.

const ROW_HEIGHT := 28.0
const SECTION_WIDTH := 170.0
const ENTRY_WIDTH := 480.0  # the longest title reads whole
const READING_CHARS := 70
const MARGIN := Vector2(120, 240)
const MAX_SIZE := Vector2(1400, 820)

var _sections: Array = []
var _section_list := VBoxContainer.new()
var _entry_list := VBoxContainer.new()
var _entry_title := Label.new()
var _entry_body := Label.new()


static func open(host: Node, sections: Array) -> Codex:
	var codex := Codex.new()
	codex.set_title("CODEX OF ARDENIA")
	codex._sections = sections
	var size := MAX_SIZE
	if host is Control and (host as Control).is_inside_tree():
		size = (host as Control).get_viewport_rect().size - MARGIN
		size = Vector2(minf(size.x, MAX_SIZE.x), minf(size.y, MAX_SIZE.y))
	codex._build(size)
	host.add_child(codex)
	if not sections.is_empty():
		codex.show_section(0)
	return codex


func _build(size: Vector2) -> void:
	var columns := HBoxContainer.new()
	columns.name = "Columns"
	columns.custom_minimum_size = size
	columns.add_theme_constant_override("separation", 12)
	columns.add_child(_scroll(_section_list, SECTION_WIDTH))
	columns.add_child(_rule())
	columns.add_child(_scroll(_entry_list, ENTRY_WIDTH))
	columns.add_child(_rule())
	var reading := VBoxContainer.new()
	reading.name = "Reading"
	_entry_title.name = "EntryTitle"
	_entry_title.theme_type_variation = &"Section"
	_entry_title.add_theme_color_override("font_color", UiPalette.GOLD)
	_entry_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_entry_body.name = "EntryBody"
	ReadingText.mark(_entry_body)
	_entry_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var font := get_theme_font("font", "Label")
	var line := font.get_string_size("0".repeat(READING_CHARS), HORIZONTAL_ALIGNMENT_LEFT, -1,
		get_theme_font_size("font_size", "Label")).x
	var pane_width := minf(line, size.x - SECTION_WIDTH - ENTRY_WIDTH - 80.0)
	for label in [_entry_title, _entry_body]:
		label.custom_minimum_size.x = pane_width
		label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		reading.add_child(label)
	var reading_scroll := _scroll(reading, 0.0)
	reading_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(reading_scroll)
	body.add_child(columns)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	var close_button := CellButton.new()
	close_button.name = "CloseCodexButton"
	close_button.text = "Close"
	close_button.custom_minimum_size = Vector2(160, 44)
	close_button.pressed.connect(close)
	footer.add_child(close_button)
	body.add_child(footer)
	for i in _sections.size():
		_section_list.add_child(_row("Section_%d" % i, String(_sections[i]["name"]).to_upper(), show_section.bind(i)))


func show_section(index: int) -> void:
	_mark(_section_list, index)
	for child in _entry_list.get_children():
		_entry_list.remove_child(child)
		child.queue_free()
	var entries: Array = _sections[index]["entries"]
	for i in entries.size():
		var row := _row("Entry_%d" % i, String(entries[i]["title"]), show_entry.bind(index, i))
		row.tooltip_text = String(entries[i]["title"])
		_entry_list.add_child(row)
	show_entry(index, 0)


func show_entry(section: int, index: int) -> void:
	_mark(_entry_list, index)
	var entry: Dictionary = _sections[section]["entries"][index]
	_entry_title.text = String(entry["title"]).to_upper()
	_entry_body.text = String(entry["body"])


func _mark(list: Container, index: int) -> void:
	for i in list.get_child_count():
		var button := list.get_child(i) as Button
		button.set_meta("active", i == index)
		button.queue_redraw()


func _row(row_name: String, text: String, on_press: Callable) -> Button:
	var button := CellButton.new()
	button.name = row_name
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	button.pressed.connect(on_press)
	return button


func _scroll(content: Control, width: float) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = width
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	return scroll


func _rule() -> CharRule:
	return CharRule.new()
