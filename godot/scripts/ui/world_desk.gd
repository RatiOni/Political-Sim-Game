class_name WorldDesk
extends PanelContainer

## Who holds the world: one bar for the balance of power, then a row per
## power, then the people and their latest moves.

signal close_requested
signal public_line_chosen(move_id: String, line: String)

const BAR_HEIGHT := 28.0
const ROW_HEIGHT := 32.0
const FOLLOWERS_HEIGHT := 22.0
const SWATCH := Vector2(14, 14)
const FACE := Vector2(32, 32)
const PERSON_HEIGHT := 36.0
const MOVE_HEIGHT := 32.0
const LINE_BUTTON := Vector2(140, 28)  # "[ STAY QUIET ]" whole in the game font


class SphereBar extends Control:
	## U5: a dark line between neighbouring powers, so the bar parts in
	## greyscale too; the rows below name each power in the same order.
	const DIVIDER := Color("#0c0c0c")
	const DIVIDER_WIDTH := 2.0
	var segments: Array = []

	func _draw() -> void:
		var x := 0.0
		for s in segments:
			var width := size.x * float(s["share"])
			draw_rect(Rect2(x, 0.0, width, size.y), MapModes.SPHERE_COLOURS[String(s["id"])])
			x += width
		for cut: Rect2 in dividers():
			draw_rect(cut, DIVIDER, true)

	func dividers() -> Array[Rect2]:
		var out: Array[Rect2] = []
		var x := 0.0
		for i in segments.size():
			if i > 0 and float(segments[i]["share"]) > 0.0:
				out.append(Rect2(x - DIVIDER_WIDTH * 0.5, 0.0, DIVIDER_WIDTH, size.y))
			x += size.x * float(segments[i]["share"])
		return out


var _bar := SphereBar.new()
var _regional := SphereBar.new()
var _player := Label.new()
var _rows := VBoxContainer.new()
var _key := 0
var _people := VBoxContainer.new()
var _moves := VBoxContainer.new()
var _people_key := 0


func _init() -> void:
	name = "WorldPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var content := VBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override("separation", 8)
	add_child(content)
	var header := HBoxContainer.new()
	header.name = "Header"
	var heading := Label.new()
	heading.text = "The world"
	heading.theme_type_variation = &"Title"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	var close := CellButton.new()
	close.name = "CloseWorldButton"
	close.text = "Close"
	close.custom_minimum_size = Vector2(112, 28)
	close.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(close)
	content.add_child(header)
	_bar.name = "SphereBar"
	_bar.custom_minimum_size.y = BAR_HEIGHT
	content.add_child(_titled("World", _bar))
	_regional.name = "RegionalBar"
	_regional.custom_minimum_size.y = BAR_HEIGHT
	content.add_child(_titled("Region", _regional))
	_player.name = "PlayerLine"
	_player.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_player.clip_text = true
	content.add_child(_player)
	_rows.name = "SphereRows"
	_rows.add_theme_constant_override("separation", 4)
	content.add_child(_rows)
	var scroll := ScrollContainer.new()
	scroll.name = "WorldScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	_people.name = "LeaderRows"
	_moves.name = "MoveRows"
	# Moves first: they change each month; the leaders change rarely.
	column.add_child(_moves)
	column.add_child(_people)
	scroll.add_child(column)
	content.add_child(scroll)


## The clock pushes a snapshot daily; only a changed model rebuilds the rows.
func refresh(model: Dictionary) -> void:
	var key := model.hash()
	if key == _key:
		return
	_key = key
	_bar.segments = model.get("segments", [])
	_bar.queue_redraw()
	_regional.segments = model.get("regional_balance", [])
	_regional.queue_redraw()
	_player.text = player_line(model.get("player", {}))
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for power in model.get("powers", []):
		_rows.add_child(_row(power))


## The clock pushes a snapshot daily; only changed people rebuild the rows.
func refresh_people(leaders: Array, moves: Array) -> void:
	var key := [leaders, moves].hash()
	if key == _people_key:
		return
	_people_key = key
	_clear(_people)
	_clear(_moves)
	for leader in leaders:
		_people.add_child(_person_row(leader))
	for move in moves:
		_moves.add_child(_move_row(move))


static func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


static func _person_row(leader: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = PERSON_HEIGHT
	row.add_theme_constant_override("separation", 8)
	var face := DossierPortrait.new()
	face.name = "Face"
	face.custom_minimum_size = FACE
	face.set_person(String(leader["portrait_seed"]), MapModes.SPHERE_COLOURS.get(String(leader["sphere"]), UiPalette.TEXT_DIM), "", String(leader["gender"]))
	row.add_child(face)
	row.add_child(_cell(String(leader["name"]), 200.0))
	row.add_child(_cell(String(leader["country_name"]), 130.0))
	row.add_child(_cell(String(leader["stance"]).capitalize(), 100.0))
	row.add_child(_cell(String(leader["want"]).capitalize(), 100.0))
	var trust := _cell("%d%%" % roundi(float(leader["trust"]) * 100.0), 56.0)
	trust.tooltip_text = _memory_text(leader.get("memory", []))
	trust.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(trust)
	return row


static func _memory_text(memory: Array) -> String:
	var lines := PackedStringArray()
	for m in memory:
		lines.append("%s (%+d)" % [String(m["note"]), roundi(float(m["delta"]) * 100.0)])
	return "\n".join(lines)


func _move_row(move: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = MOVE_HEIGHT
	row.add_theme_constant_override("separation", 8)
	row.add_child(_cell(String(move["date_text"]), 64.0))
	var text := _cell(String(move["text"]), 0.0)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.tooltip_text = text.text
	text.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(text)
	for option in move.get("options", []):
		var button := CellButton.new()
		button.text = String(option["label"])
		button.custom_minimum_size = LINE_BUTTON
		EffectTooltip.attach(button, String(option["label"]), "", option.get("preview", []))
		button.pressed.connect(func() -> void: public_line_chosen.emit(String(move["id"]), String(option["id"])))
		row.add_child(button)
	return row


static func player_line(player: Dictionary) -> String:
	match String(player.get("status", "")):
		"aligned":
			return "Ardenia is aligned with %s." % SphereSim.NAMES[String(player["sphere"])]
		"contested":
			return "Ardenia is contested between %s and %s." % [SphereSim.NAMES[String(player["sphere"])], SphereSim.NAMES[String(player["rival"])]]
		"non_aligned":
			return "Ardenia is non-aligned."
	return ""


static func _titled(title: String, bar: Control) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_cell(title, 64.0))
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(bar)
	return row


## Two fixed lines: the figures, then who follows the power (that list can be
## long, so it trims on its own line with the whole of it on hover).
static func _row(power: Dictionary) -> Control:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 0)
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = ROW_HEIGHT
	block.add_child(row)
	row.add_theme_constant_override("separation", 8)
	var swatch := ColorRect.new()
	swatch.color = MapModes.SPHERE_COLOURS[String(power["id"])]
	swatch.custom_minimum_size = SWATCH
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(swatch)
	row.add_child(_cell(String(power["name"]), 130.0))
	row.add_child(_cell("%d%%" % roundi(float(power["share"]) * 100.0), 48.0))
	row.add_child(_cell("%+d" % roundi(float(power["change"]) * 100.0), 40.0))
	row.add_child(_cell("Holds %d%% of Ardenia" % roundi(float(power["player_share"]) * 100.0), 220.0))
	var names := _cell(_followers(power), 0.0)
	names.name = "Followers"
	names.theme_type_variation = &"Muted"
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.custom_minimum_size.y = FOLLOWERS_HEIGHT
	names.tooltip_text = names.text
	names.mouse_filter = Control.MOUSE_FILTER_STOP
	var indent := MarginContainer.new()
	indent.add_theme_constant_override("margin_left", int(SWATCH.x) + 8)
	indent.add_child(names)
	block.add_child(indent)
	return block


static func _followers(power: Dictionary) -> String:
	var parts := PackedStringArray()
	if not (power["clients"] as Array).is_empty():
		parts.append("Aligned: %s" % ", ".join(power["clients"]))
	if not (power["contested"] as Array).is_empty():
		parts.append("Contested: %s" % ", ".join(power["contested"]))
	return ". ".join(parts)


static func _cell(text: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = width
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label
