class_name CountryBrief
extends PanelContainer

## The right-hand brief in WORLD mode: the selected country's flag, standing
## with Ardenia, treaties and any open tension, its two actions (a public line
## on its last move, an initiative with it) and the way to the Diplomacy desk.
## Reads the snapshot's diplomacy, initiatives and world_moves rows; leader,
## trust and plan show when the row carries them. The app runs the actions.

signal open_in_diplomacy(country_id: String)
signal start_requested(kind: String, country_id: String, terms: String)
signal public_line_chosen(move_id: String, line: String)

const FLAG_SIZE := Vector2(48, 32)
const ANSWER_SIZE := Vector2(108, 32)
const START_SIZE := Vector2(90, 32)

var country_id := ""
var _flag_slot := Control.new()
var _name := Label.new()
var _status := Label.new()
var _facts := Label.new()
var _sentence := Label.new()
var _line_row := HBoxContainer.new()
var _line := OptionButton.new()
var _answer := CellButton.new()
var _start_row := HBoxContainer.new()
var _initiative := OptionButton.new()
var _start := CellButton.new()
var _start_note := Label.new()
var _open := CellButton.new()
var _move: Dictionary = {}
var _move_key := 0
var _options_key := 0
var _options_of := ""  # whose options are listed, so a choice stays with its country


func _init() -> void:
	name = "CountryBrief"
	visible = false
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 4)  # nine rows: the facts need the room
	add_child(content)
	var heading := Label.new()
	heading.text = "Country brief / selected"
	heading.theme_type_variation = &"Section"
	heading.clip_text = true
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(heading)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 10)
	_flag_slot.custom_minimum_size = FLAG_SIZE
	title.add_child(_flag_slot)
	_name.name = "CountryName"
	_name.theme_type_variation = &"Title"
	title.add_child(_name)
	content.add_child(title)
	for label in [_name, _status]:
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.name = "CountryStatus"
	content.add_child(_status)
	_facts.name = "CountryFacts"
	# Wraps in the space above the actions; clipped, so a long plan cannot grow
	# the column. The hover keeps what was cut.
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_facts.clip_text = true
	_facts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_facts.mouse_filter = Control.MOUSE_FILTER_PASS
	content.add_child(_facts)
	_build_actions(content)
	_open.name = "OpenInDiplomacy"
	_open.text = "Open in diplomacy"
	_open.custom_minimum_size = Vector2(0, 44)
	_open.pressed.connect(func() -> void: open_in_diplomacy.emit(country_id))
	_open.disabled = true
	content.add_child(_open)
	_name.text = "No country yet"
	_status.text = "Click a country on the map."


## Built once and only ever updated, so focus and an open list survive the days.
func _build_actions(content: VBoxContainer) -> void:
	_sentence.name = "MoveSentence"
	_start_note.name = "InitiativeNote"
	_start_note.theme_type_variation = &"Muted"
	for label: Label in [_sentence, _start_note]:
		# Two lines held whatever they say, so a longer one moves nothing; more
		# is clipped, and the hover keeps it all.
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		label.theme_changed.connect(_hold_two_lines.bind(label))
	_line.name = "LineChoice"
	_answer.name = "LineAnswer"
	_answer.text = "Answer"
	_answer.custom_minimum_size = ANSWER_SIZE
	_initiative.name = "InitiativeChoice"
	_start.name = "InitiativeStart"
	_start.text = "Start"
	_start.custom_minimum_size = START_SIZE
	for choice: OptionButton in [_line, _initiative]:
		choice.fit_to_longest_item = false
		choice.clip_text = true
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line.item_selected.connect(func(_index: int) -> void: _show_line())
	_initiative.item_selected.connect(func(_index: int) -> void: _show_option())
	_answer.pressed.connect(_say_line)
	_start.pressed.connect(_start_option)
	_line_row.add_child(_line)
	_line_row.add_child(_answer)
	_start_row.add_child(_initiative)
	_start_row.add_child(_start)
	for node: Control in [_sentence, _line_row, _start_row, _start_note]:
		node.visible = false
		content.add_child(node)


static func _hold_two_lines(label: Label) -> void:
	var line := label.get_theme_font("font").get_height(label.get_theme_font_size("font_size"))
	label.custom_minimum_size.y = ceilf(line * 2.0 + label.get_theme_constant("line_spacing"))


func show_country(row: Dictionary, escalation: Dictionary) -> void:
	country_id = String(row.get("id", ""))
	_open.disabled = country_id == ""
	_name.text = String(row.get("name", country_id.capitalize()))
	for child in _flag_slot.get_children():
		_flag_slot.remove_child(child)
		child.queue_free()
	var flag := TextureRect.new()
	flag.texture = FlagView.texture(country_id)
	flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	flag.custom_minimum_size = FLAG_SIZE
	_flag_slot.add_child(flag)
	_status.text = String(row.get("status", ""))
	var lines: Array[String] = []
	if String(row.get("leader", "")) != "":
		lines.append("Leader: %s" % row["leader"])
	lines.append("Relations: %.0f (scale -100 to 100)" % (float(row.get("score", 0.0)) * 100.0))
	if row.has("trust"):
		lines.append("Trust: %.0f (scale 0 to 100)" % (float(row["trust"]) * 100.0))
	lines.append("Government: %s" % String(row.get("regime", "")).replace("_", " ").capitalize())
	lines.append("Trade: %.0f M a year" % float(row.get("trade", 0.0)))
	var treaties: Array = row.get("treaties", [])
	lines.append("Treaties: %s" % (", ".join(PackedStringArray(treaties.map(func(t: Dictionary) -> String: return String(t.get("name", t.get("type", "")))))) if not treaties.is_empty() else "none"))
	if bool(row.get("sanctioned", false)):
		lines.append("Under Ardenian sanctions")
	if bool(row.get("in_civil_war", false)):
		lines.append("In civil war")
	var incident: Variant = escalation.get("incident")
	if incident is Dictionary and String(incident.get("actor", "")) == country_id:
		lines.append("Tension: %s" % String(escalation.get("rung", "")).capitalize())
	if String(row.get("plan", "")) != "":
		lines.append("Plan: %s" % row["plan"])
	_facts.text = "\n".join(PackedStringArray(lines))
	_facts.tooltip_text = _facts.text


## The initiatives open with this country and a public line on its last move,
## from the rows the Diplomacy desk shows. Each part is rebuilt only when its
## rows change: the clock pushes a snapshot every day.
func show_actions(initiatives: Dictionary, moves: Array) -> void:
	var options: Array = []
	for row: Dictionary in initiatives.get("countries", []):
		if String(row.get("id", "")) == country_id:
			options = row.get("options", [])
	var move: Dictionary = {}
	for row: Dictionary in moves:  # newest first, and only its last move takes a line
		if String(row.get("actor", "")) == country_id:
			if bool(row.get("line_open", false)):
				move = row
			break
	var move_key := [country_id, move].hash()
	if move_key != _move_key:
		_move_key = move_key
		_fill_lines(move)
	var options_key := [country_id, options].hash()
	if options_key != _options_key:
		_options_key = options_key
		_fill_initiatives(options)


func _fill_lines(move: Dictionary) -> void:
	_move = move
	var options: Array = move.get("options", [])
	_line_row.visible = not options.is_empty()
	_sentence.visible = _line_row.visible
	if options.is_empty():
		return
	# The engine's text is the act, then the leader's words: the words are on the hover.
	_sentence.text = String(move["text"]).get_slice(" %s:" % move["speaker"], 0)
	_sentence.tooltip_text = "%s: %s" % [move["date_text"], move["text"]]
	_line.clear()
	_line.add_item("Public line…")
	_line.set_item_disabled(0, true)
	for option: Dictionary in options:
		_line.add_item(String(option["label"]))
		_line.set_item_metadata(_line.item_count - 1, option)
		_line.set_item_tooltip(_line.item_count - 1, "\n".join(PackedStringArray((option["preview"] as Array).map(func(r: Dictionary) -> String: return String(r["text"])))))
	_line.select(0)
	_show_line()


## Keeps the chosen row while the same country is shown; else the first that can
## be started.
func _fill_initiatives(options: Array) -> void:
	var keep := String(_chosen(_initiative).get("id", "")) if _options_of == country_id else ""
	_options_of = country_id
	_initiative.clear()
	_start_row.visible = not options.is_empty()
	_start_note.visible = _start_row.visible
	var group := ""
	var kept := -1
	var startable := -1
	var first := -1
	for option: Dictionary in options:
		if String(option["group"]) != group:
			group = String(option["group"])
			_initiative.add_separator(group)
		var index := _initiative.item_count
		_initiative.add_item(String(option["label"]))
		_initiative.set_item_metadata(index, option)
		_initiative.set_item_tooltip(index, CostLabel.with(String(option["label"]), option) + InitiativesSection.months_text(option))
		if String(option["id"]) == keep:
			kept = index
		if startable < 0 and bool(option["eligible"]):
			startable = index
		if first < 0:
			first = index
	if first < 0:
		return
	_initiative.select(kept if kept >= 0 else (startable if startable >= 0 else first))
	_show_option()


static func _chosen(choice: OptionButton) -> Dictionary:
	var meta: Variant = choice.get_selected_metadata()
	return meta if meta is Dictionary else {}


func _show_line() -> void:
	var option := _chosen(_line)
	_answer.disabled = option.is_empty()
	if option.is_empty():
		EffectTooltip.attach(_line, "Public line", "What Ardenia says about this move.", [])
		EffectTooltip.attach(_answer, "Public line", "Pick a line first.", [])
		return
	for control: Control in [_line, _answer]:
		EffectTooltip.attach(control, String(option["label"]), "", option["preview"])


func _show_option() -> void:
	var option := _chosen(_initiative)
	if option.is_empty():
		return
	var eligible := bool(option["eligible"])
	var months := InitiativesSection.months_text(option)
	var reason := String(option["disabled_reason"])
	_start.disabled = not eligible
	_start_note.text = (CostLabel.text(option) + months).trim_prefix(", ") if eligible else reason
	_start_note.tooltip_text = _start_note.text
	for control: Control in [_initiative, _start]:
		EffectTooltip.attach(control, CostLabel.with(String(option["label"]), option) + months,
			String(option["blurb"]) if eligible else reason, option["effects_preview"])


func _say_line() -> void:
	var option := _chosen(_line)
	if not option.is_empty():
		public_line_chosen.emit(String(_move["id"]), String(option["id"]))


func _start_option() -> void:
	var option := _chosen(_initiative)
	if not option.is_empty():
		start_requested.emit(String(option["kind"]), String(option["country_id"]), String(option["terms"]))
