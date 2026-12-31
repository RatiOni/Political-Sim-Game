extends PanelContainer

## The campaign bus's strip, floating over the top of the map: the buttons, the
## four stops two by two, and a line for what is happening. Four rows of fixed
## height; it folds to one button. It shows what it is given and says what the
## player asked for. The words are in actions/stage/campaign_bus.gd.

signal add_requested(region_id: String)
signal drop_requested(region_id: String)
signal pick_requested(on: bool)

const Bus = preload("res://scripts/native/actions/stage/campaign_bus.gd")
const WIDTH := 580.0
## Left free at the top right for the zoom buttons.
const ZOOM_ROOM := 72.0
## Rows are low, so the strip stays clear of the regions below it.
const CHIP := Vector2(100, 22)
const POLL_SECONDS := 1.2

var _body := VBoxContainer.new()
var _folded: CellButton
var _box := StyleBoxFlat.new()
var _title := Label.new()
var _chips: Array[CellButton] = []
var _chip_regions: Array[String] = []
var _pick: CellButton
var _add := OptionButton.new()
var _status := Label.new()
var _listed := 0
var _tween: Tween


func _init() -> void:
	name = "BusStrip"
	_box.set_border_width_all(2)
	_box.set_content_margin_all(8)
	_box.content_margin_top = 6.0
	_box.content_margin_bottom = 6.0
	add_theme_stylebox_override("panel", _box)
	_tint()
	_body.name = "BusBody"
	_body.add_theme_constant_override("separation", 3)
	add_child(_body)

	var top := _row()
	_title.text = Bus.TEXT.title
	_line(_title)
	top.add_child(_title)
	_pick = _button("BusPick", Bus.TEXT.pick, 150)
	_pick.pressed.connect(func() -> void: pick_requested.emit(not bool(_pick.get_meta("active", false))))
	top.add_child(_pick)
	_add.name = "BusAdd"
	_add.custom_minimum_size = Vector2(150, CHIP.y)
	_add.fit_to_longest_item = false
	_add.clip_text = true
	_add.item_selected.connect(func(index: int) -> void:
		var region_id := String(_add.get_item_metadata(index))
		_add.select(0)
		add_requested.emit(region_id))
	top.add_child(_add)
	var fold_button := _button("BusHide", Bus.TEXT.hide, 80)
	fold_button.pressed.connect(_fold.bind(true))
	top.add_child(fold_button)

	var rows: Array[HBoxContainer] = [_row(), _row()]
	for i in Bus.MAX_STOPS:
		var chip := _button("BusStop%d" % (i + 1), "", CHIP.x)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.pressed.connect(func() -> void: drop_requested.emit(_chip_regions[i]))
		rows[floori(i / 2.0)].add_child(chip)
		_chips.append(chip)
		_chip_regions.append("")

	_line(_status)
	_status.name = "BusStatus"
	_status.mouse_filter = Control.MOUSE_FILTER_PASS  # for its tooltip
	_body.add_child(_status)

	_folded = _button("BusChip", Bus.TEXT.title, 190)
	_folded.visible = false
	_folded.pressed.connect(_fold.bind(false))
	add_child(_folded)


func _ready() -> void:
	(get_parent() as Control).resized.connect(fit)
	fit()


## Top left of the map, as wide as it has room for, as tall as it needs.
func fit() -> void:
	custom_minimum_size.x = minf(WIDTH, (get_parent() as Control).size.x - ZOOM_ROOM) if _body.visible else 0.0
	position = Vector2(8, 8)
	reset_size()


## In the colour scheme in use; a change of scheme re-shows the snapshot.
func _tint() -> void:
	_box.bg_color = UiPalette.PANEL
	_box.border_color = UiPalette.GOLD_DARK
	_title.add_theme_color_override("font_color", UiPalette.GOLD)


## `data` is snapshot.stage.campaign_bus.
func show_data(data: Dictionary, picking: bool) -> void:
	_tint()
	_pick.set_meta("active", picking)
	_pick.queue_redraw()
	var stops: Array = data.stops
	for i in _chips.size():
		var chip := _chips[i]
		var stop: Dictionary = stops[i] if i < stops.size() else {}
		var done := bool(stop.get("arrived", false))
		_chip_regions[i] = String(stop.get("region_id", ""))
		if stop.is_empty():
			chip.text = Bus.TEXT.free % (i + 1)
			chip.tooltip_text = ""
		else:
			chip.text = Bus.TEXT.stop % [i + 1, stop.name] + (Bus.TEXT.drop if bool(stop.removable) else "")
			chip.tooltip_text = Bus.TEXT.stop_date % [stop.name, stop.date]
		# Done stops are struck through, like every done item in the game.
		chip.disabled = stop.is_empty() or not bool(stop.removable)
		chip.set_meta("struck", done)
		chip.queue_redraw()
	_list(data.choices)


func _list(choices: Array) -> void:
	var key := hash(choices)
	# An open list is left alone until it closes.
	if (key == _listed and _add.item_count > 0) or _add.get_popup().visible:
		return
	_listed = key
	_add.clear()
	_add.add_item(Bus.TEXT.add)
	_add.set_item_metadata(0, "")
	_add.set_item_disabled(0, true)
	for choice: Dictionary in choices:
		_add.add_item(Bus.TEXT.choice % [choice.name, choice.date, roundi(float(choice.poll) * 100.0)])
		var at := _add.item_count - 1
		_add.set_item_metadata(at, choice.region_id)
		_add.set_item_disabled(at, String(choice.reason) != "")
		_add.set_item_tooltip(at, choice.reason)
	_add.select(0)
	_add.disabled = choices.all(func(c: Dictionary) -> bool: return String(c.reason) != "")


func say(line: String) -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	_status.text = line
	_status.tooltip_text = line


## The region's poll moving from what it was to what the bus made it.
func say_poll(region_name: String, before: float, after: float) -> void:
	var line := func(at: float) -> String:
		return Bus.TEXT.poll % [region_name, before * 100.0, at * 100.0]
	say(line.call(after))
	if Overlay.reduced_motion(self):
		return
	_tween = create_tween()
	_tween.tween_method(func(at: float) -> void: _status.text = line.call(at), before, after, POLL_SECONDS)


func _fold(on: bool) -> void:
	_body.visible = not on
	_folded.visible = on
	if on:
		pick_requested.emit(false)
	fit()


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	_body.add_child(row)
	return row


static func _button(node_name: String, text: String, width: float) -> CellButton:
	var button := CellButton.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(width, CHIP.y)
	return button


static func _line(label: Label) -> void:
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.y = 20
