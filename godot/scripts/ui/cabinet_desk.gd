class_name CabinetDesk
extends PanelContainer

## The governing cabinet: a row with a face per portfolio, and the selected
## minister's file: the portrait, the figures as meters, the shortlist action
## beside the favour to spend on a change (L3), and up to three candidate
## cards. With room the file stands beside the list; without, under it. The
## desk only shows and asks; the app runs the calls (`shortlist_requested`, `appoint_requested`)
## and feeds the result back through `refresh`.

signal shortlist_requested(portfolio: String)
signal appoint_requested(portfolio: String, candidate_id: String, favour_wing_id: String)
signal task_requested(portfolio: String, task_id: String, target: String)
signal task_window_requested(portfolio: String)
signal close_requested

const ROW_HEIGHT := 28.0
## Matches the desk rail's ministry alert.
const OVERLOAD := 0.9
## The least desk that has the file beside the list (1920x1080 does).
const WIDE := Vector2(1500, 640)
## Faces are whole multiples of the bust's 20 px, plus the frame's 4.
const FACE := 24.0
const FACE_WIDE := 84.0
const INCUMBENT_PORTRAIT := 104.0
const INCUMBENT_PORTRAIT_COMPACT := 64.0
const INCUMBENT_PORTRAIT_WIDE := 304.0
const CANDIDATE_PORTRAIT := 44.0
## Stacked meters' names are padded to one width, so their gauges line up.
const METER_NAME := "%-11s"
## A wrapping label made during a refresh starts 1 px wide and asks for a
## column of one letter per line for a frame, which grew the whole app
## (U6 text-size test); a floor on its width bounds that height.
const WRAP_MIN_WIDTH := 150.0
## UI review (2026-11-13, item f): fixed columns that line up row to
## row and never change width with a value. [heading, width; 0 = the rest].
const COLUMNS := [["Minister", 0.0], ["Loyalty", 80.0], ["Workload", 152.0], ["Threat", 80.0]]
const COLUMN_GAP := 20

var selected := ""
var _model: Dictionary = {}
var _compact := false
var _wide := false
var _body := BoxContainer.new()
var _rule := HSeparator.new()
var _party_colours: Dictionary = {}
var _loads: Dictionary = {}
var _rows := VBoxContainer.new()
var _incumbent := VBoxContainer.new()
var _actions := BoxContainer.new()
var _draw := CellButton.new()
var _favour := OptionButton.new()
var _favour_portfolio := ""
var _factions: Array = []
var _counterparts: Array = []
var _status := Label.new()
var _reasons := VBoxContainer.new()
var _tasks := MinisterTaskBox.new()
var _task_button := CellButton.new()
var _candidates := HBoxContainer.new()
var _scroll := ScrollContainer.new()
var _awaiting := ""  # the selected post, while it has no shortlist


func _init() -> void:
	name = "CabinetPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var content := VBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override("separation", 4)
	add_child(content)
	var header := HBoxContainer.new()
	header.name = "Header"
	var heading := Label.new()
	heading.text = "The cabinet"
	heading.theme_type_variation = &"Title"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	var close := CellButton.new()
	close.name = "CloseCabinetButton"
	close.text = "Close"
	close.custom_minimum_size = Vector2(112, 28)
	close.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(close)
	content.add_child(header)
	# Below the title the desk scrolls: with a shortlist drawn it needs more room
	# than 1280x720 has, and it must not grow the window.
	_scroll.name = "CabinetScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE  # rows keep their width
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	content.add_child(_scroll)
	_body.name = "Body"
	_body.vertical = true
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	var list := VBoxContainer.new()
	list.name = "List"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.size_flags_stretch_ratio = 1.3  # the longest post and name whole beside a big face
	_body.add_child(list)
	list.add_child(_column_heads())
	_rows.name = "PortfolioRows"
	_rows.add_theme_constant_override("separation", 4)
	list.add_child(_rows)
	_body.add_child(_rule)
	var body := VBoxContainer.new()
	body.name = "File"
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(body)
	_incumbent.name = "Incumbent"
	body.add_child(_incumbent)
	_actions.add_theme_constant_override("separation", 8)
	body.add_child(_actions)
	_draw.name = "DrawShortlistButton"
	_draw.custom_minimum_size = Vector2(260, 32)
	_draw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_draw.pressed.connect(func() -> void: shortlist_requested.emit(selected))
	# Before Draw, so Tab from Draw still goes on to the favour and the shortlist.
	_task_button.name = "TaskButton"
	_task_button.text = "Standing task"
	_task_button.custom_minimum_size = Vector2(176, 32)
	_task_button.pressed.connect(func() -> void: task_window_requested.emit(selected))
	# On Draw's own line, so it adds no row where the actions stack (wide).
	var first_line := HBoxContainer.new()
	first_line.name = "FirstActions"
	first_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	first_line.add_theme_constant_override("separation", 8)
	first_line.add_child(_task_button)
	first_line.add_child(_draw)
	_actions.add_child(first_line)
	_favour.name = "FavourChoice"
	_favour.custom_minimum_size = Vector2(260, 32)
	_favour.fit_to_longest_item = false
	_favour.clip_text = true
	_actions.add_child(_favour)
	_status.name = "CabinetStatus"
	_status.theme_type_variation = &"Muted"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = WRAP_MIN_WIDTH
	body.add_child(_status)
	_reasons.name = "LoyaltyReasons"
	body.add_child(_reasons)
	# The minister's standing task (L4).
	# Under the file where the desk has room: wide, with no shortlist's cards showing.
	# Elsewhere the Standing task button opens the same box in a window, so the
	# desk still fits 1280x720 unscrolled and a shortlist still shows whole at 1920.
	_tasks.task_requested.connect(func(portfolio: String, task_id: String, target: String) -> void: task_requested.emit(portfolio, task_id, target))
	body.add_child(_tasks)
	_candidates.name = "Candidates"
	_candidates.add_theme_constant_override("separation", 16)
	body.add_child(_candidates)
	_arrange()
	resized.connect(_fit)


## A change of size may change the layout, which rebuilds the rows: after the
## layout pass that reported it, never inside.
func _fit() -> void:
	if _wide != (size.x >= WIDE.x and size.y >= WIDE.y):
		_wide = not _wide
		_arrange.call_deferred()
		refresh.call_deferred(_model, _factions, _compact, _loads, _counterparts)


func _arrange() -> void:
	_body.vertical = not _wide
	_rule.visible = not _wide
	_actions.vertical = _wide  # the file is narrower than the desk: the draw's cost takes the whole line
	_body.add_theme_constant_override("separation", 24 if _wide else 4)


## `factions` colours each portrait by the minister's own party; `compact`
## (1280x720) shrinks the incumbent's portrait;
## `counterparts` (the politics model's rows) says which blocs owe a favour.
func refresh(cabinet: Dictionary, factions: Array = [], compact: bool = false, loads: Dictionary = {}, counterparts: Array = []) -> void:
	_model = cabinet
	_factions = factions
	_loads = loads
	_compact = compact
	_counterparts = counterparts
	var hexes: Array = factions.map(func(f): return String(f.get("color", "")))
	var colours: Array = UiPalette.party_colors(hexes)
	_party_colours.clear()
	for i in factions.size():
		_party_colours[String(factions[i].get("id", ""))] = colours[i]
	var portfolios: Array = cabinet.get("portfolios", [])
	if selected == "" and not portfolios.is_empty():
		selected = String(portfolios[0]["portfolio"])
	_clear(_rows)
	for row in portfolios:
		_rows.add_child(_portfolio_row(row))
	_show_selected()


func select(portfolio: String) -> void:
	selected = portfolio
	refresh(_model, _factions, _compact, _loads, _counterparts)


func set_status(message: String) -> void:
	_status.text = message


## What a targeted task can be aimed at, and the engine's word on the last request.
func set_task_targets(targets: Dictionary) -> void:
	_tasks.targets = targets


func set_task_status(message: String) -> void:
	_tasks.set_status(message)


func task_targets() -> Dictionary:
	return _tasks.targets


## The cabinet model's row for `portfolio`, or {}.
func post(portfolio: String) -> Dictionary:
	for row in _model.get("portfolios", []):
		if String(row["portfolio"]) == portfolio:
			return row
	return {}


func _selected_row() -> Dictionary:
	for row in _model.get("portfolios", []):
		if String(row["portfolio"]) == selected:
			return row
	return {}


## The muted header row, in the same widths as the rows below.
func _column_heads() -> Control:
	var line := HBoxContainer.new()
	line.name = "ColumnHeads"
	line.add_theme_constant_override("separation", COLUMN_GAP)
	for column in COLUMNS:
		var head := Label.new()
		head.name = "Head_%s" % column[0]
		head.text = column[0]
		head.theme_type_variation = &"Muted"
		if float(column[1]) > 0.0:
			head.custom_minimum_size.x = float(column[1])
		else:
			head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(head)
	return line


## One line per portfolio, in columns: the minister (a button that selects
## the post), loyalty out of 100, the ministry's load (bounded, so a bar and a
## figure) and how much of a threat the minister is to you.
func _portfolio_row(row: Dictionary) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", COLUMN_GAP)
	var portfolio := String(row["portfolio"])
	var incumbent: Variant = row.get("incumbent")
	var face := FACE_WIDE if _wide else FACE
	line.custom_minimum_size.y = maxf(ROW_HEIGHT, face + 4.0)
	line.add_child(_face(incumbent, face))
	line.add_child(_portfolio_button(row))
	var loyalty := _cell("Loyalty", COLUMNS[1][1])
	loyalty.text = _figure(incumbent.get("loyalty", 0.0)) if incumbent is Dictionary else "-"
	if incumbent is Dictionary:
		CauseList.attach_row(loyalty, "Loyalty", incumbent)  # L1: why it stands there
	line.add_child(loyalty)
	var work := HBoxContainer.new()
	work.name = "Workload"
	work.custom_minimum_size = Vector2(COLUMNS[2][1], ROW_HEIGHT)
	work.add_theme_constant_override("separation", 8)
	line.add_child(work)
	var load: Variant = _loads.get(portfolio)
	if load is Dictionary:
		var share := float(load.get("load", 0.0))
		var bar := CellSlider.new()
		bar.name = "LoadBar"
		bar.min_value = 0.0
		bar.max_value = 1.0
		bar.step = 0.01
		bar.set_value_no_signal(clampf(share, 0.0, 1.0))
		bar.editable = false
		bar.hue = UiPalette.risk_scale(share, OVERLOAD, 1.0)
		bar.focus_mode = Control.FOCUS_NONE
		if "show_readout" in bar:
			bar.set("show_readout", false)
		bar.custom_minimum_size = Vector2(96, ROW_HEIGHT)
		bar.tooltip_text = "%s carries %.0f%% of what it can deliver." % [PortfolioName.of(portfolio), share * 100.0]
		work.add_child(bar)
		var figure := Label.new()
		figure.name = "LoadFigure"
		figure.custom_minimum_size.x = 48
		figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		figure.text = "%.0f%%" % (share * 100.0)
		if share > OVERLOAD:
			figure.add_theme_color_override("font_color", UiPalette.BAD if share > 1.0 else UiPalette.WARN)
		work.add_child(figure)
	var threat := _cell("Threat", COLUMNS[3][1])
	if incumbent is Dictionary:
		threat.text = _threat_word(float(incumbent.get("threat", 0.0)), float(incumbent["threat_threshold"]))
		_ink_threat(threat, incumbent)
		# The line it is trouble above, on hover: written out, it would not fit.
		threat.tooltip_text = "Threat to you: %s." % _threat_said(incumbent)
		threat.mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		threat.text = "-"
	line.add_child(threat)
	return line


func _cell(cell_name: String, width: float) -> Label:
	var cell := Label.new()
	cell.name = cell_name
	cell.custom_minimum_size = Vector2(width, ROW_HEIGHT)
	cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.clip_text = true
	return cell


func _portfolio_button(row: Dictionary) -> Button:
	var portfolio := String(row["portfolio"])
	var button := CellButton.new()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.name = "Row_%s" % portfolio
	button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var incumbent: Variant = row.get("incumbent")
	var who := String(incumbent["name"]) if incumbent is Dictionary else "vacant"
	button.text = "%s · %s" % [PortfolioName.of(portfolio), who]
	if incumbent is Dictionary:
		button.tooltip_text = "%s, %s. Competence %s, loyalty %s out of 100. Threat %s." % [incumbent["name"], String(incumbent.get("trait", "")),
			_figure(incumbent.get("effective_competence", incumbent.get("competence", 0.0))),
			_figure(incumbent.get("loyalty", 0.0)), _threat_said(incumbent)]
	else:
		button.tooltip_text = "%s is vacant." % PortfolioName.of(portfolio)
	button.set_meta("active", portfolio == selected)
	button.pressed.connect(select.bind(portfolio))
	return button


func _show_selected() -> void:
	var row := _selected_row()
	_clear(_incumbent)
	_clear(_candidates)
	_clear(_reasons)
	if row.is_empty():
		_tasks.show_post({})
		_task_button.visible = false
		return
	var incumbent: Variant = row.get("incumbent")
	_incumbent.add_child(_file(incumbent, String(row["portfolio"])))
	# Once the three currencies land the row prices itself in ministry load.
	_draw.text = CostLabel.with("Draw shortlist", row if row.has("currency") else {"cost": float(row.get("shortlist_cost", 15))})
	_draw.disabled = not bool(row.get("issue_eligible", false))
	_status.text = String(row.get("issue_reason", ""))
	_fill_favour(row)
	for candidate in row.get("candidates", []):
		_candidates.add_child(_candidate_card(candidate, row))
	_show_reasons(incumbent, (row.get("candidates", []) as Array).is_empty())
	var inline := _wide and (row.get("candidates", []) as Array).is_empty()
	_tasks.show_post(row if inline else {})
	_task_button.visible = not inline and incumbent is Dictionary
	var held: Variant = row.get("task")
	_task_button.tooltip_text = "%s. Give, change or end the minister's standing task." % MinisterTaskBox.held_text(held, String(held.get("target", "")) if held is Dictionary else "")
	# A newly drawn shortlist is below the fold at 720: bring its cards into view,
	# once, so the day's refresh leaves the player's place alone.
	if (row.get("candidates", []) as Array).is_empty():
		_awaiting = selected
	elif _awaiting == selected:
		_awaiting = ""
		_scroll_to_end()


## The cards end the scroll; their height settles a frame or two after adding.
func _scroll_to_end() -> void:
	if not is_inside_tree():
		return
	for frame in 2:
		await get_tree().process_frame
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


## L3: a favour from a bloc of the outgoing minister's party, so the party takes
## the change without its loyalty cost. Always there; disabled with nothing to call in.
func _fill_favour(row: Dictionary) -> void:
	var keep := _favour_id() if _favour_portfolio == selected else ""
	_favour_portfolio = selected
	_favour.clear()
	_favour.add_item("No favour called in")
	_favour.set_item_metadata(0, "")
	var incumbent: Variant = row.get("incumbent")
	var party := String(incumbent.get("faction_id", "")) if incumbent is Dictionary else ""
	var blocked := ""  # a bloc of the party owes you, but not callable now
	for cp: Dictionary in _counterparts:
		var favours: Dictionary = cp.get("favours", {})
		var owed: Variant = favours.get("owed_to_you")
		if String(cp.get("faction_id", "")) != party or not owed is Dictionary:
			continue
		if not owed.get("can_call_in", false):
			blocked = "Already called in on the bill before parliament." if owed.get("called_in", false) else String(owed.get("reason_if_not", ""))
			continue
		# The bloc alone (the title is "Party / Bloc"), so the name reads whole.
		_favour.add_item("Call in: %s" % String(cp.get("title", "")).get_slice(" / ", 1))
		var i := _favour.item_count - 1
		_favour.set_item_metadata(i, String(cp.get("wing_id", "")))
		_favour.set_item_tooltip(i, "%s. %s" % [favours.get("call_in_appointment_label", ""), owed.get("reason", "")])
		if String(cp.get("wing_id", "")) == keep:
			_favour.select(i)
	_favour.disabled = _favour.item_count == 1
	if not _favour.disabled:
		_favour.tooltip_text = "If the new minister comes from another party, the outgoing party is spared its %.0f-point loyalty loss, although its leading bloc still loses %.0f.\nThat's the only time the favour is spent." % [CabinetActions.PARTY_CHANGE_COST * 100.0, CabinetActions.DISMISSAL_COST * 100.0]
	elif party == "":
		_favour.tooltip_text = "The post is vacant, so no party loses a minister."
	elif blocked != "":
		_favour.tooltip_text = blocked
	else:
		_favour.tooltip_text = "No bloc of the outgoing minister's party owes you a favour."


func _favour_id() -> String:
	return "" if _favour.selected < 0 else String(_favour.get_item_metadata(_favour.selected))


## The selected minister's file: the portrait, who they are, and the figures.
## A vacant post keeps the same room.
func _file(incumbent: Variant, portfolio: String) -> Control:
	var side := INCUMBENT_PORTRAIT_WIDE if _wide else (INCUMBENT_PORTRAIT_COMPACT if _compact else INCUMBENT_PORTRAIT)
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = side
	line.add_theme_constant_override("separation", 16)
	line.add_child(_face(incumbent, side))
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 6 if _wide else 0)
	line.add_child(text)
	if not incumbent is Dictionary:
		text.add_child(_line("FileName", "%s has no minister." % PortfolioName.of(portfolio), &"Headline"))
		return line
	var post := "%s minister" % PortfolioName.of(portfolio)
	var who := "%s · %s" % [incumbent.get("faction_name", ""), incumbent.get("trait", "")]
	if _wide:
		text.add_child(_line("FileName", String(incumbent["name"]), &"BigFigure"))
		text.add_child(_line("FilePost", post))
		text.add_child(_line("FileParty", who, &"Muted"))
		text.add_child(HSeparator.new())
	else:
		text.add_child(_line("FileName", String(incumbent["name"]), &"Headline"))
		text.add_child(_line("FileParty", "%s · %s" % [post, who], &"Muted"))
	# Under the name with room, in one line without.
	var figures := BoxContainer.new()
	figures.vertical = _wide
	figures.add_theme_constant_override("separation", 6 if _wide else 24)
	text.add_child(figures)
	for meter in _meters(incumbent, _wide):
		figures.add_child(meter)
	CauseList.attach_row(figures.get_node("FileLoyalty") as Control, "Loyalty", incumbent)  # L1: the same list as the column's
	figures.add_child(_threat_line(incumbent))
	return line


func _line(line_name: String, text: String, variation: StringName = &"") -> Label:
	var label := Label.new()
	label.name = line_name
	label.text = text
	label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = WRAP_MIN_WIDTH
	return label


## Competence, loyalty and ambition out of 100, as meters.
func _meters(minister: Dictionary, stacked: bool) -> Array[Control]:
	var out: Array[Control] = []
	for row: Array in [["Competence", minister.get("effective_competence", minister.get("competence", 0.0))],
			["Loyalty", minister.get("loyalty", 0.0)], ["Ambition", minister.get("ambition", 0.0)]]:
		var bar := StatBar.new()
		bar.name = "File%s" % row[0]
		bar.set_meter(METER_NAME % row[0] if stacked else String(row[0]), float(row[1]), _figure(row[1]),
			UiPalette.hue("LAW") if row[0] == "Ambition" else UiPalette.good_scale(float(row[1])))  # ambition is neither good nor bad
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.tooltip_text = "%s: %s out of 100." % [row[0], _figure(row[1])]
		out.append(bar)
	return out


func _threat_line(minister: Dictionary) -> Label:
	var label := Label.new()
	label.name = "FileThreat"
	label.text = "Threat to you: %s" % _threat_word(float(minister.get("threat", 0.0)), float(minister["threat_threshold"]))
	label.tooltip_text = "Threat to you: %s." % _threat_said(minister)
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	_ink_threat(label, minister)
	return label


static func _ink_threat(label: Label, minister: Dictionary) -> void:
	match _threat_word(float(minister.get("threat", 0.0)), float(minister["threat_threshold"])):
		"high":
			label.add_theme_color_override("font_color", UiPalette.BAD)
		"rising":
			label.add_theme_color_override("font_color", UiPalette.WARN)


## L1 in the open while the file has the room: a shortlist takes its place.
func _show_reasons(incumbent: Variant, no_shortlist: bool) -> void:
	var explain := CauseList.reasons(incumbent) if incumbent is Dictionary else {}
	_reasons.visible = _wide and no_shortlist and not explain.is_empty()
	if not _reasons.visible:
		return
	_reasons.add_child(HSeparator.new())
	var list := CauseList.make("Loyalty", explain, CauseList.row_words())
	(list.get_child(0) as Label).add_theme_color_override("font_color", UiPalette.TEXT_DIM)  # a heading here, not a live figure
	_reasons.add_child(list)


func _candidate_card(candidate: Dictionary, row: Dictionary) -> Control:
	var card := VBoxContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.size_flags_vertical = Control.SIZE_EXPAND_FILL  # a party that wraps leaves the three cards' meters level
	var face := _face(candidate, CANDIDATE_PORTRAIT)
	face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(face)
	var who := VBoxContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_theme_constant_override("separation", 0)
	who.add_child(_line("CandidateName", String(candidate.get("name", "")), &"Headline"))
	who.add_child(_line("CandidateParty", String(candidate.get("faction_name", "")), &"Muted"))
	who.add_child(_line("CandidateTrait", String(candidate.get("trait", "")), &"Muted"))
	head.add_child(who)
	card.add_child(head)
	for meter in _meters(candidate, true):
		card.add_child(meter)
	card.add_child(_threat_line(candidate))
	var appoint := CellButton.new()
	appoint.name = "AppointButton"
	appoint.text = "Appoint"
	appoint.custom_minimum_size = Vector2(0, 28)
	appoint.set_meta("candidate_id", String(candidate["id"]))
	appoint.disabled = not bool(row.get("appoint_eligible", false))
	appoint.tooltip_text = String(row.get("appoint_reason", ""))
	appoint.pressed.connect(func() -> void: appoint_requested.emit(String(row["portfolio"]), String(candidate["id"]), _favour_id()))
	card.add_child(appoint)
	return card


static func _figure(value: Variant) -> String:
	return "%.0f" % (float(value) * 100.0)


## A threat in a word, with the line it is trouble above (the engine's).
static func _threat_said(minister: Dictionary) -> String:
	var line := float(minister["threat_threshold"])
	var threat := float(minister.get("threat", 0.0))
	return "%s (%s, trouble above %s)" % [_threat_word(threat, line), _figure(threat), _figure(line)]


static func _threat_word(threat: float, line: float) -> String:
	if threat > line:
		return "high"
	if threat > 0.3:
		return "rising"
	return "low"


## A square bust of `person` on their party's colour; the same room, empty,
## for a vacant post.
func _face(person: Variant, side: float) -> Control:
	var face: Control = DossierPortrait.new() if person is Dictionary else Control.new()
	face.name = "Face"
	face.custom_minimum_size = Vector2(side, side)
	face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if person is Dictionary:
		(face as DossierPortrait).set_person(String(person.get("id", "")),
			_party_colours.get(String(person.get("faction_id", "")), UiPalette.TEXT_DIM), "", String(person.get("gender", "")))
	return face


static func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
