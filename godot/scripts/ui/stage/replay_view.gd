class_name ReplayView
extends Control

## The campaign as a time-lapse on a map of its own: the date, the seats and
## short dated captions, through the recorded months only. Watching changes
## nothing. A full moment for the stage host: `finished` and skip().

signal finished

## The replay's words, kept together.
const TEXT := {
	"button": "Replay",
	"button_tip": "Watch the campaign so far on the map",
	"button_tip_wait": "Ready once two months are recorded",
	"ending_button": "Watch the replay",
	"skip": "Skip",
	"close": "Close",
	"election": "General election",
	"snap": "Snap election",
	"governs": "New government: %s",
	"joins": "Into the coalition: %s",
	"leaves": "Out of the coalition: %s",
	"unrest": "Unrest in %s",
	"war": "Civil war breaks out",
	"peace": "The civil war ends",
	"vetrenka": {
		"settled": "Vetrenka comes back as autonomous",
		"talks_failed": "The Vetrenka talks fail",
		"retaken": "The army takes Vetrenka back",
		"routed": "The Vetrenka offensive breaks",
		"partitioned": "Vetrenka stays divided",
		"partitioned_contested": "Vetrenka divided, and no side accepts it",
	},
}

const TOTAL_S := 60.0  # a long campaign plays in about a minute
const SLOWEST_MONTH_S := 1.2  # and a short one does not crawl
const REDRAW_GAP_S := 0.2  # the map repaints at most this often
const MAX_STEP_S := 0.1  # a hitch (the map baking) must not jump the story
const CAPTIONS := 8
const SIDE := 300.0
const STRIP_H := 200.0
const UNREST_ON := 0.6  # the map's own UNREST badge
const UNREST_OFF := 0.5  # below this, unrest there is news again

var map: ReplayMap
var shown := -1

var _months: Array
var _rows: Array
var _factions: Array
var _turns: Dictionary  # election turn -> was it a snap election
var _captions: Array
var _position := 0.0
var _wait := 0.0
var _done := false
var _frames := 0  # frames since opening, until the first month is shown
var _date := Label.new()
var _strip := SeatStrip.new()
var _log := VBoxContainer.new()
var _button := CellButton.new()


## `months` are ReplayRecord's; `regions`, `factions` and `elections` are
## today's snapshot rows. `dashboard` is the map whose baked ground the replay
## borrows (it is only read).
func _init(months: Array, regions: Array, factions: Array, elections: Array, dashboard: ArdeniaMap) -> void:
	map = ReplayMap.new(dashboard)
	_months = months
	_rows = regions
	_factions = factions
	_turns = election_turns(elections)
	var names := {}
	for row: Dictionary in regions + factions:
		names[String(row.get("id", ""))] = String(row.get("name", ""))
	_captions = captions(months, _turns, names)
	_build()


func _ready() -> void:
	# The map has had its own _ready by now; what it shows there, we take back.
	map.set_map_mode("pressure")
	for button: Button in [map.zoom_in_button, map.zoom_out_button, map.dusk_button]:
		button.visible = false
	_button.grab_focus.call_deferred()


## Built here, so a moment dropped before it is shown frees all of it.
func _build() -> void:
	var back := ColorRect.new()
	back.color = UiPalette.WINDOW
	back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(back)
	var columns := HBoxContainer.new()
	columns.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 12)
	columns.add_theme_constant_override("separation", 12)
	add_child(columns)
	map.size_flags_horizontal = SIZE_EXPAND_FILL
	map.mouse_filter = MOUSE_FILTER_IGNORE
	map.focus_mode = FOCUS_NONE
	columns.add_child(map)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = SIDE
	side.add_theme_constant_override("separation", 10)
	columns.add_child(side)
	_date.theme_type_variation = &"Title"
	_date.uppercase = true
	_date.clip_text = true  # a label must never widen the window
	side.add_child(_date)
	side.add_child(_box(_strip, STRIP_H))
	_log.add_theme_constant_override("separation", 6)
	var log_box := _box(_log, 0.0)
	log_box.size_flags_vertical = SIZE_EXPAND_FILL
	_log.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	side.add_child(log_box)
	_button.name = "ReplaySkip"
	_button.text = TEXT["skip"]
	_button.custom_minimum_size = Vector2(SIDE, 44)
	_button.pressed.connect(skip)
	side.add_child(_button)


## A box of fixed room, so what it holds never moves the layout around it.
static func _box(content: Control, height: float) -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(SIDE, height)
	box.clip_contents = true
	content.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	box.add_child(content)
	return box


func _process(delta: float) -> void:
	if shown < 0:
		# Making the map and laying the screen out are work enough for the
		# first two frames; the first month is painted on the second.
		_frames += 1
		if _frames == 2:
			show_month(0)
	elif shown < _months.size() - 1:
		advance(minf(delta, MAX_STEP_S))


## Moves the time-lapse on by `delta` seconds.
func advance(delta: float) -> void:
	var rate := maxf(_months.size() / TOTAL_S, 1.0 / SLOWEST_MONTH_S)
	_position = minf(_position + delta * rate, _months.size() - 1)
	_wait -= delta
	var due := int(_position)
	if due > shown and (_wait <= 0.0 or due == _months.size() - 1):
		show_month(due)
		_wait = REDRAW_GAP_S


## Shows recorded month `index`, telling what happened on the way there.
func show_month(index: int) -> void:
	for i in range(shown + 1, index + 1):
		for line: String in _captions[i]:
			_caption(i, line)
	shown = index
	var month: Dictionary = _months[index]
	_date.text = _dated(month)
	_strip.set_factions(seat_rows(_factions, month, month["coalition"]))
	map.apply_snapshot(region_rows(_rows, month), "", _factions)
	if index == _months.size() - 1:
		_button.text = TEXT["close"]


func _caption(index: int, line: String) -> void:
	if _log.get_child_count() > 0:
		(_log.get_child(0) as Label).theme_type_variation = &"Muted"
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = "%s · %s" % [_dated(_months[index]), line]
	ReadingText.mark(label, false)  # follows the Reading text setting; the box never moves
	_log.add_child(label)
	_log.move_child(label, 0)
	while _log.get_child_count() > CAPTIONS:
		var old := _log.get_child(-1)
		_log.remove_child(old)
		old.queue_free()
	if line == TEXT["election"] or line == TEXT["snap"]:
		var sfx := get_node_or_null("/root/UiSfx")
		if sfx != null:
			sfx.call("election_result")


func skip() -> void:
	if _done:
		return
	_done = true
	set_process(false)
	finished.emit()


static func election_turns(elections: Array) -> Dictionary:
	var out := {}
	for row: Dictionary in elections:
		out[int(row["turn"])] = bool(row.get("was_snap", false))
	return out


## Each recorded month's captions: elections, changes of government, civil war,
## how Vetrenka ends and unrest breaking out. `names` is id -> name.
static func captions(months: Array, turns: Dictionary, names: Dictionary) -> Array:
	var out: Array = []
	var restless := {}
	var before := {}
	for i in months.size():
		var month: Dictionary = months[i]
		var lines: Array[String] = []
		if turns.has(int(month["turn"])):
			lines.append(TEXT["snap"] if turns[int(month["turn"])] else TEXT["election"])
		var now := {"ruling": String(month["ruling"]), "coalition": month["coalition"],
			"war": bool(month["civil_war"]), "vetrenka": String(month["vetrenka_status"])}
		if i > 0:
			if now["ruling"] != before["ruling"]:
				lines.append(TEXT["governs"] % names.get(now["ruling"], now["ruling"]))
			else:
				for id: String in now["coalition"]:
					if not id in before["coalition"]:
						lines.append(TEXT["joins"] % names.get(id, id))
				for id: String in before["coalition"]:
					if not id in now["coalition"]:
						lines.append(TEXT["leaves"] % names.get(id, id))
			if now["war"] != before["war"]:
				lines.append(TEXT["war"] if now["war"] else TEXT["peace"])
			if now["vetrenka"] != before["vetrenka"] and TEXT["vetrenka"].has(now["vetrenka"]):
				lines.append(TEXT["vetrenka"][now["vetrenka"]])
		for id: String in month["regions"]:
			var pressure := float(month["regions"][id][0])
			if pressure > UNREST_ON and not restless.has(id):
				restless[id] = true
				if i > 0:
					lines.append(TEXT["unrest"] % names.get(id, id))
			elif pressure < UNREST_OFF:
				restless.erase(id)
		before = now
		out.append(lines)
	return out


## Today's region rows with the month's recorded figures written over them:
## only the programmes finished by then, none running and no decision marks.
static func region_rows(today: Array, month: Dictionary) -> Array:
	var out: Array = []
	for row: Dictionary in today:
		var id := String(row.get("id", ""))
		if not month["regions"].has(id):
			continue
		var was: Array = month["regions"][id]
		var east := id == "vetrenka"
		out.append(row.merged({
			"pressure": was[0], "population": was[1], "development": was[2],
			"unemployment": was[3], "state_reach": was[4], "control": was[5],
			"civil_war": month["civil_war"],
			"insurgency": month["insurgency"] if east else 0.0,
			"vetrenka_status": month["vetrenka_status"] if east else "",
			"active_program": null, "decision_state": {},
			"programmes_done": (row.get("programmes_done", []) as Array).filter(
				func(done: Dictionary) -> bool: return int(done.get("month", 0)) <= int(month["turn"])),
		}, true))
	return out


## Today's parties with the month's seats; no loyalty reasons, which are today's.
static func seat_rows(today: Array, month: Dictionary, coalition: Array) -> Array:
	return today.map(func(f: Dictionary) -> Dictionary:
		var id := String(f.get("id", ""))
		return f.merged({"seats": int(month["seats"].get(id, 0)), "in_coalition": id in coalition, "why": {}}, true))


static func _dated(month: Dictionary) -> String:
	return "%s %d" % [Press.MONTHS[int(month["month"]) - 1], int(month["year"])]
