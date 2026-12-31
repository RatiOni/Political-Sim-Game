extends Control
## The Division on screen: the chamber, the blocs standing one at a time with the
## closest last, their leaders' hints, at most three moves, then the result.
## Skip (Escape) lets them vote. The numbers come from the read model and the
## vote is the engine's own; watching changes nothing. In opposition it is the
## government's bill: court, call in and declare where clauses would be dropped.

signal finished

const DivisionView = preload("res://scripts/native/presentation/stage/division.gd")
const OppositionPanel = preload("res://scripts/opposition_panel.gd")
const STEP_S := 0.45
## Each answer button at its label's width ("[ Support · 4 PC ]") and no wider.
const ANSWER_WIDTH := {"support": 178, "oppose": 170, "amend": 160}

var _host: Control
var _data: Dictionary
var _factions: Array
var _counted := {}  # bloc id -> true: it has stood (or stayed seated) and is in the count
var _queue: Array[String] = []  # blocs still to be counted, one every STEP_S
var _fence: Array = []  # the blocs left on the fence when the chamber opened
var _voting := false
var _result := {}  # the vote, once held
var _elapsed := 0.0
var _rows := {}  # bloc id -> {say, call_in, other}: other is Ask, or Court in opposition
var _drops := {}  # clause id -> button
var _answers := {}  # response -> button, in opposition
var _declared: Label  # opposition only: a Label made in government would never be freed
var _room := DeskView.new()
var _count := Label.new()
var _moves := Label.new()
var _status := Label.new()
var _line := Label.new()
var _anyway := Label.new()
var _vote := CellButton.new()
var _close := CellButton.new()


func setup(host: Control, data: Dictionary, factions: Array) -> void:
	name = "DivisionMoment"
	_host = host
	_data = data
	_factions = factions


func _ready() -> void:
	_build()
	for bloc in _data["blocs"]:
		if not bloc["fence"]:
			_queue.append(String(bloc["id"]))
		else:
			_fence.append(String(bloc["id"]))
	if Overlay.reduced_motion(self):
		# No standing one by one: everything but the fence is counted at once,
		# and the chamber holds still (it redraws only when the count changes).
		for id in _queue:
			_counted[id] = true
		_queue.clear()
		_room.set_process(false)
	_refresh()


func _process(delta: float) -> void:
	if not _queue.is_empty():
		_elapsed += delta
		if _elapsed >= STEP_S:
			_elapsed = 0.0
			_counted[_queue.pop_front()] = true
			_refresh()
	elif _voting and _result.is_empty():
		_resolve()


## Escape and the tests: lets them vote; once decided, closes.
func skip() -> void:
	if not _result.is_empty():
		finished.emit()
		return
	_count_all()
	_resolve()


func _count_all() -> void:
	_queue.clear()
	for bloc in _data["blocs"]:
		_counted[String(bloc["id"])] = true


func _let_them_vote() -> void:
	if _voting or not _result.is_empty():
		return
	_voting = true
	for bloc in _data["blocs"]:
		var id := String(bloc["id"])
		if not _counted.has(id) and not id in _queue:
			_queue.append(id)
	if Overlay.reduced_motion(self):
		_count_all()
	_refresh()
	if _queue.is_empty():
		_resolve()


func _move(kind: String, args: Dictionary, bloc_id: String) -> void:
	if _voting or not _result.is_empty():
		return
	var out: Dictionary = _host._game.stage_action("division", kind, args)
	if not out.get("ok", false):
		_status.text = String(out.get("error", ""))
		return
	_status.text = String(out.get("message", "")) if _opposition() else ""
	_status.tooltip_text = _status.text
	_data = out["snapshot"]["stage"]["division"]
	if bloc_id != "":
		# A bloc that was asked (or courted) answers at once: it is counted.
		_queue.erase(bloc_id)
		_counted[bloc_id] = true
	_host._flush_snapshot()
	if kind == "respond":
		_host.ui_event.emit("bill_responded", String(args["response"]))
	_refresh()


func _opposition() -> bool:
	return bool(_data.get("opposition", false))


## Your bill carried; or the government's carried only if you backed it.
func _went_your_way(vote: Dictionary) -> bool:
	var backed := not _opposition() or String(_data.get("response", "")) in ["support", "amend"]
	return bool(vote.get("passed", false)) == backed


func _resolve() -> void:
	_voting = true
	var vote: Dictionary
	var why: Array = []
	if bool(_data.get("due", false)):
		var out: Dictionary = _host._game.stage_action("division", "resolve", {})
		vote = out.get("vote", {})
		why = out.get("why", [])
	else:
		vote = _host._game.call_law_vote()
	_result = vote if not vote.is_empty() else {"ok": false}
	_host._flush_snapshot()
	# The day's autosave ran with the vote waiting: on a 1st, save it decided too,
	# or a reload replays the Division. Before the announcement, which has the last word.
	if bool(_data.get("due", false)) and vote.get("ok", false) and int(_host.snapshot.get("date", {}).get("day", 0)) == 1:
		_host._autosave()
	var desk: Variant = _host.get("_legislation")
	if _opposition():
		# The government's bill: not announced as yours; the cue is whether it went your way.
		_host._sfx_result({"ok": vote.get("ok", false), "passed": _went_your_way(vote)}, true)
		_host._announce_day({}, why, false)
	elif vote.get("ok", false) and desk != null and desk.has_method("announce_vote"):
		if bool(_data.get("due", false)):
			_host._announce_day(vote, why, false)  # as the day would, naming what waited behind it
		else:
			desk.call("announce_vote", vote)  # a vote you called yourself is always said aloud
	else:
		_host._sfx_result(vote, true)
		if vote.get("ok", false):
			_host.ui_event.emit("bill_voted", "")
	_count_all()
	_refresh()
	_show_result(vote)


func _show_result(vote: Dictionary) -> void:
	var text := DivisionView.TEXT
	_vote.visible = false
	_close.visible = true
	_moves.visible = false
	if not vote.get("ok", false):
		_status.text = String(vote.get("error", text["no_vote"]))
		return
	_status.text = ""  # the last move's answer says nothing about the result
	_status.tooltip_text = ""
	var passed := bool(vote.get("passed", false))
	_line.text = text["passed" if passed else "defeated"] % [int(vote["votes_for"]), int(vote["votes_against"])]
	_line.add_theme_color_override("font_color", UiPalette.GOOD if _went_your_way(vote) else UiPalette.BAD)
	# The fence the player saw when the chamber opened, not the closest after their moves.
	_anyway.visible = true
	_anyway.text = DivisionView.anyway_line((_data["blocs"] as Array).map(
		func(b): return b.merged({"fence": String(b["id"]) in _fence}, true)), _opposition())


func _refresh() -> void:
	var text := DivisionView.TEXT
	var ayes := 0
	var noes := 0
	var house := 0
	for bloc in _data["blocs"]:
		var seats := int(bloc["seats"])
		house += seats
		if _counted.has(String(bloc["id"])):
			if bloc["aye"]:
				ayes += seats
			else:
				noes += seats
	_count.text = text["count"] % [ayes, noes, int(_data["threshold"])]
	var moves := int(_data["moves_left"])
	var opposition := _opposition()
	_moves.text = text["opp_moves"] % [moves, float(_data["pc"])] if opposition else text["moves"] % moves
	var open := not _voting and _result.is_empty()
	for bloc in _data["blocs"]:
		var id := String(bloc["id"])
		if not _rows.has(id):
			continue
		var row: Dictionary = _rows[id]
		var say: Label = row["say"]
		if _counted.has(id):
			say.text = String(text["aye" if bloc["aye"] else "no"]).to_upper()
			say.add_theme_color_override("font_color", UiPalette.GOOD if bloc["aye"] else UiPalette.BAD)
		else:
			say.text = text["says"] % [bloc["leader"], bloc["hint"]] if String(bloc["leader"]) != "" else String(bloc["hint"])
			say.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
		(row["call_in"] as Button).visible = open and moves > 0 and String(bloc["call_in"]) == ""
		var other: Button = row["other"]
		other.visible = open and moves > 0 and String(bloc["court" if opposition else "ask"]) == ""
		if opposition:
			other.tooltip_text = OppositionPanel.WOULD_REFUSE if bloc["refuses"] else ""
	var still := (_data["clauses"] as Array).map(func(c): return String(c["id"]))
	for id in _drops:
		(_drops[id] as Button).visible = open and moves > 0 and id in still
	if opposition:
		var answered := String(_data["response"])
		for r in _answers:
			var button: Button = _answers[r]
			button.visible = open and moves > 0 and answered == ""
			button.disabled = String(_data["responses"][r]["reason"]) != ""
			button.tooltip_text = String(_data["responses"][r]["reason"])
		_declared.text = text["declared"][answered] if answered != "" or (open and moves > 0) else ""
	_vote.disabled = _voting
	_room.data = {"factions": _factions, "bill": _data["bill_name"], "division": true,
		"ayes": float(ayes) / maxi(1, house), "noes": float(noes) / maxi(1, house), "standing": _standing()}
	_room.queue_redraw()


## Which of the room's places rise, left to right: each party's run of places is
## split among its blocs by their seats, and a counted aye bloc stands.
func _standing() -> Array:
	var n := RoomParliament._places().size()
	var parties := RoomParliament._parties(_factions)
	var counts := RoomParliament.allocate_seats(parties.map(func(p): return p["seats"]), n)
	var out: Array = []
	for i in parties.size():
		var blocs: Array = (_data["blocs"] as Array).filter(func(b): return b["faction_id"] == parties[i]["id"])
		blocs.sort_custom(func(a, b): return String(a["id"]) < String(b["id"]))
		var split := RoomParliament.allocate_seats(blocs.map(func(b): return b["seats"]), counts[i])
		var placed := 0
		for k in blocs.size():
			var up: bool = _counted.has(String(blocs[k]["id"])) and blocs[k]["aye"]
			for _s in split[k]:
				out.append(up)
			placed += split[k]
		for _s in counts[i] - placed:
			out.append(false)
	return out


func _build() -> void:
	var text := DivisionView.TEXT
	var back := ColorRect.new()
	back.color = UiPalette.WINDOW
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		# Little height to spare at 720: twelve blocs and your answer must fit.
		margin.add_theme_constant_override("margin_" + side, 28 if side in ["left", "right"] else 16)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	margin.add_child(page)

	var head := HBoxContainer.new()
	page.add_child(head)
	var title := _label("Title", "%s · %s" % [text["title"], _data["bill_name"]], &"Title")
	title.uppercase = true
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.clip_text = true
	head.add_child(title)
	_count.name = "Count"
	_count.theme_type_variation = &"Metric"
	head.add_child(_count)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	page.add_child(body)
	_room.name = "Chamber"
	_room.painter = RoomParliament.paint
	_room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room.size_flags_stretch_ratio = 1.1
	body.add_child(_room)
	# The list takes under half a wide window and only what its rows need on a
	# narrow one, so the chamber is not squeezed to a sliver at 720.
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 8)
	body.add_child(side)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	scroll.add_child(list)
	# In government a favour to call in cannot appear mid-vote; if none is there
	# at the start, its column is left out instead of standing empty.
	var callable := _opposition() or (_data["blocs"] as Array).any(func(b): return String(b["call_in"]) == "")
	for bloc in _data["blocs"]:
		list.add_child(_row(bloc, callable))
	var clauses := HFlowContainer.new()
	clauses.add_theme_constant_override("h_separation", 8)
	clauses.visible = not (_data["clauses"] as Array).is_empty()  # empty, it still takes a gap
	side.add_child(clauses)
	for clause in _data["clauses"]:
		var id := String(clause["id"])
		var drop := _button("Drop_%s" % id, text["drop"] % clause["name"], Vector2(280, 32))  # two abreast at 720
		drop.pressed.connect(_move.bind("drop", {"clause_id": id}, ""))
		clauses.add_child(_slot(drop))
		_drops[id] = drop
	if _opposition():
		var answer := HBoxContainer.new()
		answer.add_theme_constant_override("separation", 8)
		side.add_child(answer)
		_declared = Label.new()
		_declared.name = "Declared"
		_declared.custom_minimum_size.x = 270  # its longest line, so answering moves nothing
		answer.add_child(_declared)
		for r in _data["responses"]:
			var button := _button("Respond_%s" % r,
				text["priced"] % [text["respond"][r], float(_data["responses"][r]["cost"])], Vector2(ANSWER_WIDTH[r], 32))
			button.pressed.connect(_move.bind("respond", {"response": r}, ""))
			answer.add_child(_slot(button))
			_answers[r] = button

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	foot.custom_minimum_size.y = 44
	page.add_child(foot)
	_line.name = "Result"
	_line.theme_type_variation = &"Headline"
	foot.add_child(_line)
	_anyway.name = "Anyway"
	# A long line wraps in the space left, never pushing Close off the screen.
	_anyway.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_anyway.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_anyway.size_flags_stretch_ratio = 3.0
	_anyway.visible = false  # until there is a result, a move's answer has its room
	foot.add_child(_anyway)
	_status.name = "Status"
	_status.theme_type_variation = &"Muted"
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.max_lines_visible = 2
	_fill_row(_status)
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.mouse_filter = Control.MOUSE_FILTER_PASS  # the whole answer on hover
	foot.add_child(_status)
	_moves.name = "Moves"
	_moves.uppercase = true  # short labels read in capitals; names and sentences keep their case
	foot.add_child(_moves)
	_vote.name = "VoteButton"
	_vote.text = text["vote"]
	_vote.custom_minimum_size = Vector2(220, 40)
	_vote.pressed.connect(_let_them_vote)
	foot.add_child(_vote)
	_close.name = "CloseButton"
	_close.text = text["close"]
	_close.custom_minimum_size = Vector2(160, 40)
	_close.visible = false
	_close.pressed.connect(finished.emit)
	foot.add_child(_close)


## One bloc: its leader's face, its name and seats, what it says or how it
## voted, and the favour moves open with it.
func _row(bloc: Dictionary, callable: bool) -> Control:
	var text := DivisionView.TEXT
	var id := String(bloc["id"])
	var row := HBoxContainer.new()
	row.name = "Row_%s" % id
	row.add_theme_constant_override("separation", 10)
	var face := DossierPortrait.new()
	face.custom_minimum_size = Vector2(44, 44)
	face.set_person(String(bloc["person"]), _colour(String(bloc["faction_id"])), "",
		String(bloc["gender"]), String(bloc["wing_id"]))
	row.add_child(face)
	var who := VBoxContainer.new()
	who.custom_minimum_size.x = 200
	who.add_theme_constant_override("separation", 0)
	who.add_child(_label("Bloc", "%s · %d" % [bloc["name"], int(bloc["seats"])]))
	who.add_child(_label("Party", String(bloc["party"]), &"Muted"))
	row.add_child(who)
	var say := _label("Say", "")
	say.custom_minimum_size.x = 220
	say.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# A long hint takes a second line inside the row: it has no tooltip to read the rest.
	say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	say.max_lines_visible = 2
	say.clip_text = true
	_fill_row(say)
	say.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(say)
	var call_in := _button("CallIn_%s" % id, text["call_in"], Vector2(120, 32))
	call_in.pressed.connect(_move.bind("call_in", {"wing_id": id}, id))
	var slot := _slot(call_in)
	slot.visible = callable
	row.add_child(slot)
	var other := _button("Court_%s" % id, text["court"] % float(_data["court_cost"]), Vector2(160, 32)) if _opposition() \
		else _button("Ask_%s" % id, text["ask"], Vector2(80, 32))
	other.pressed.connect(_move.bind("court" if _opposition() else "ask", {"wing_id": id}, id))
	row.add_child(_slot(other))
	_rows[id] = {"say": say, "call_in": call_in, "other": other}
	return row


func _colour(faction_id: String) -> Color:
	for f in _factions:
		if String(f.get("id", "")) == faction_id and String(f.get("color", "")) != "":
			return Color(String(f["color"]))
	return UiPalette.TEXT_DIM


## A wrapping, clipped label has no height of its own: it takes the row's.
static func _fill_row(label: Label) -> void:
	label.size_flags_vertical = Control.SIZE_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


static func _label(node_name: String, text: String, variation: StringName = &"") -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.theme_type_variation = variation
	return label


static func _button(node_name: String, text: String, size_px: Vector2) -> CellButton:
	var button := CellButton.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = size_px
	return button


## A fixed place for a button, so hiding it moves nothing.
static func _slot(button: Button) -> Control:
	var slot := Control.new()
	slot.custom_minimum_size = button.custom_minimum_size
	button.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	slot.add_child(button)
	return slot
