class_name WorldDesk
extends PanelContainer

## Who holds the world: the balance of power in bars, then the powers and the
## leaders as tables on the left, and on the right the world map in the powers'
## colours over their latest moves.

signal close_requested
signal public_line_chosen(move_id: String, line: String)

const BAR_HEIGHT := 28.0
const ROW_HEIGHT := 28.0
const FOLLOWERS_WIDTH := 600.0
const SWATCH := Vector2(14, 14)
const FACE := Vector2(32, 32)
const PERSON_HEIGHT := 34.0
## The least desk that prints each power's followers under it; a smaller one
## has them on the power's hover, and on the map.
const WIDE := 1200.0
## Fixed columns: [heading, width, what the heading means on hover].
const POWER_COLUMNS := [["Power", 152.0, ""], ["World share", 104.0, "Share of the world's power this country or bloc commands."],
	["Since start", 104.0, "Change in that share since the campaign began, in points."], ["Hold on Ardenia", 140.0, "How much of Ardenia's loyalty each power has."]]
const LEADER_COLUMNS := [["Leader", 210.0, ""], ["Country", 110.0, ""], ["Stance", 96.0, ""], ["Wants", 90.0, ""],
	["Trust in you", 116.0, ""]]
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
var _spheres: Dictionary = {}
var _map_place := MarginContainer.new()
var _map: WorldMap
var _no_moves := Label.new()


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
	heading.text = "World affairs"
	heading.theme_type_variation = &"Title"
	header.add_theme_constant_override("separation", 24)
	header.add_child(heading)
	_player.name = "PlayerLine"
	_player.theme_type_variation = &"Headline"  # the desk's answer: who pulls at the country
	_player.add_theme_font_size_override("font_size", 22)
	_player.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_player.clip_text = true
	_player.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_player)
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
	var columns := HBoxContainer.new()
	columns.name = "Columns"
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 16)
	content.add_child(columns)
	var tables := VBoxContainer.new()
	tables.add_theme_constant_override("separation", 4)
	_rows.name = "SphereRows"
	_rows.add_theme_constant_override("separation", 4)
	_people.name = "LeaderRows"
	_people.add_theme_constant_override("separation", 4)
	tables.add_child(_heads("PowerHeads", POWER_COLUMNS))
	tables.add_child(_rows)
	tables.add_child(_heads("LeaderHeads", LEADER_COLUMNS))
	tables.add_child(_people)
	columns.add_child(_scroller("WorldScroll", tables))
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 4)
	columns.add_child(right)
	_map_place.name = "MapPlace"
	_map_place.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_map_place)
	right.add_child(_heads("MoveHeads", [["Latest moves", 0.0, ""]]))
	var told := VBoxContainer.new()
	told.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_no_moves.name = "NoMoves"
	_no_moves.text = "None yet."
	told.add_child(_no_moves)
	_moves.name = "MoveRows"
	_moves.add_theme_constant_override("separation", 8)
	told.add_child(_moves)
	right.add_child(_scroller("MovesScroll", told))
	resized.connect(_fit)
	visibility_changed.connect(_make_map, CONNECT_DEFERRED)


static func _scroller(scroll_name: String, inside: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = scroll_name
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.add_child(inside)
	return scroll


## A muted heading over each column, in the widths of the rows below it.
static func _heads(heads_name: String, columns: Array) -> Control:
	var line := HBoxContainer.new()
	line.name = heads_name
	line.add_theme_constant_override("separation", 8)
	for column: Array in columns:
		var head := Label.new()
		head.text = column[0]
		head.theme_type_variation = &"Muted"
		head.custom_minimum_size.x = column[1]
		head.tooltip_text = column[2]
		if head.tooltip_text != "":
			head.mouse_filter = Control.MOUSE_FILTER_STOP
		line.add_child(head)
	return line


## The game's own world map, in the powers' colours. Made the first time the
## desk shows: a second map is too much to load with the dashboard.
func _make_map() -> void:
	if _map != null or not is_visible_in_tree():
		return
	_map = WorldMap.new()
	_map.name = "SphereMap"
	_map.custom_minimum_size = Vector2.ZERO
	_map.country_selected.connect(func(_id: String) -> void: _say_place())
	_map_place.add_child(_map)
	_map.apply_snapshot({"spheres": _spheres}, "")


## Whose the country picked on the map is; Ardenia until one is.
func _say_place() -> void:
	var id := _map.selected_id if _map != null else ""
	var row: Dictionary = _spheres.get("countries", {}).get(id, {})
	_player.text = player_line(_spheres.get("player", {})) if row.is_empty() else player_line(row, id.replace("_", " ").capitalize())


## What the desk's size leaves room for: each power's followers, and a map
## bigger than the moves. A small desk shares evenly, so an answer is in view.
func _fit() -> void:
	var wide := size.x >= WIDE
	_map_place.size_flags_stretch_ratio = 3.0 if wide else 1.0
	for block in _rows.get_children():
		(block.get_node("Indent") as Control).visible = wide and (block.find_child("Followers", true, false) as Label).text != ""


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
	_spheres = model
	if _map != null:
		_map.apply_snapshot({"spheres": model}, _map.selected_id)
	_say_place()
	_clear(_rows)
	for power in model.get("powers", []):
		_rows.add_child(_row(power))
	_fit()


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
	_no_moves.visible = moves.is_empty()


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
	row.add_child(_cell(String(leader["name"]), LEADER_COLUMNS[0][1] - FACE.x - 8.0))
	# Who they are and how far they trust you are bright; the rest supports it.
	row.add_child(_dim(_cell(String(leader["country_name"]), LEADER_COLUMNS[1][1])))
	row.add_child(_dim(_cell(String(leader["stance"]).capitalize(), LEADER_COLUMNS[2][1])))
	row.add_child(_dim(_cell(String(leader["want"]).capitalize(), LEADER_COLUMNS[3][1])))
	var trust := _cell("%d%%" % roundi(float(leader["trust"]) * 100.0), LEADER_COLUMNS[4][1])
	trust.tooltip_text = _memory_text(leader.get("memory", []))
	trust.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(trust)
	return row


static func _memory_text(memory: Array) -> String:
	var lines := PackedStringArray()
	for m in memory:
		lines.append("%s (%+d)" % [String(m["note"]), roundi(float(m["delta"]) * 100.0)])
	return "\n".join(lines)


## What was said in full, and under it the lines you can answer with.
func _move_row(move: Dictionary) -> Control:
	var row := VBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var text := Label.new()
	text.name = "MoveText"
	text.text = "%s · %s" % [move["date_text"], move["text"]]
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = LINE_BUTTON.x * 1.5  # a floor on the first frame's wrap
	row.add_child(text)
	if (move.get("options", []) as Array).is_empty():
		return row
	var answers := HFlowContainer.new()
	row.add_child(answers)
	for option in move["options"]:
		var button := CellButton.new()
		button.text = String(option["label"])
		button.custom_minimum_size = LINE_BUTTON
		EffectTooltip.attach(button, String(option["label"]), "", option.get("preview", []))
		button.pressed.connect(func() -> void: public_line_chosen.emit(String(move["id"]), String(option["id"])))
		answers.add_child(button)
	return row


static func player_line(player: Dictionary, who: String = "Ardenia") -> String:
	match String(player.get("status", "")):
		"aligned":
			return "%s is aligned with %s." % [who, SphereSim.NAMES[String(player["sphere"])]]
		"contested":
			return "%s is contested between %s and %s." % [who, SphereSim.NAMES[String(player["sphere"])], SphereSim.NAMES[String(player["rival"])]]
		"non_aligned":
			return "%s is non-aligned." % who
		"power":
			var power: String = SphereSim.NAMES[String(player["sphere"])]
			return "%s is a power of its own." % who if power == who else "%s is part of %s." % [who, power]
	return ""


static func _titled(title: String, bar: Control) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_cell(title, 64.0))
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(bar)
	return row


## The figures on one line, then who follows the power, whole.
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
	var power_name := _cell(String(power["name"]), POWER_COLUMNS[0][1] - SWATCH.x - 8.0)
	power_name.tooltip_text = _followers(power)
	power_name.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(power_name)
	row.add_child(_cell("%d%%" % roundi(float(power["share"]) * 100.0), POWER_COLUMNS[1][1]))
	var change := roundi(float(power["change"]) * 100.0)
	row.add_child(_cell("%+d" % change if change != 0 else "0", POWER_COLUMNS[2][1]))
	row.add_child(_cell("%d%%" % roundi(float(power["player_share"]) * 100.0), POWER_COLUMNS[3][1]))
	var names := Label.new()
	names.name = "Followers"
	names.text = _followers(power)
	names.theme_type_variation = &"Muted"
	names.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.custom_minimum_size.x = FOLLOWERS_WIDTH
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.tooltip_text = names.text
	names.mouse_filter = Control.MOUSE_FILTER_STOP
	var indent := MarginContainer.new()
	indent.name = "Indent"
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
	return "\n".join(parts)


static func _dim(label: Label) -> Label:
	label.theme_type_variation = &"Muted"
	return label


static func _cell(text: String, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = width
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label
