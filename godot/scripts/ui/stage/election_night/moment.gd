extends Control

## Election night: the regions declare one at a time, safest first and closest
## last, on a night map and in the chamber. Skip (or Escape) jumps to the final
## result; Continue (or Escape again) closes. It reads the result only.

signal finished

const MapView = preload("res://scripts/ui/stage/election_night/map.gd")
const Board = preload("res://scripts/ui/stage/election_night/board.gd")
const Model = preload("res://scripts/native/presentation/stage/election_night.gd")

# Game text, a draft.
const TITLE := "ELECTION NIGHT"
const SNAP := "SNAP ELECTION"
const CLOSED := "Polls have closed"
const COUNTED := "Declared %d of %d"
const VOTES := "%s votes counted"
const WINNER := "%s %d%%"
const BEHIND := "Second: %s %d%%. Turnout %d%%"
const OUTSIDE := "Outside the state"
const MAJORITY := "Majority: %s, %d of %d seats"
const NO_MAJORITY := "No majority. Largest: %s, %d of %d seats"
const TURNOUT := "%s, %d%% turnout"  # the line above, then the country's
const NEEDED := "Majority %d"
const SKIP := "Skip"
const CONTINUE := "Continue"

# Seconds.
const LEAD := 0.9  # the empty map before the first region
const STEP := 0.95  # between declarations
const SUSPENSE := 1.3  # extra wait for the closest region
const WIPE := 0.45  # a region filling in

var _model: Dictionary
var _parties := {}  # id -> {"id", "name", "colour", "mine"}
var _regions := {}  # id -> name
var _at: Array[float] = []  # when each declaration starts
var _elapsed := 0.0
var _declared := 0
var _done := false
var _map: Control
var _board: Control
var _counter: Label
var _region: Label
var _winner: Label
var _behind: Label
var _votes: Label
var _result: Label
var _button: CellButton


func _init(model: Dictionary, snapshot: Dictionary) -> void:
	name = "ElectionNight"
	_model = model.duplicate(true)
	_read_names(snapshot)
	var rows: Array = _model["declarations"]
	for i in rows.size():
		_at.append(LEAD + i * STEP + (SUSPENSE if i > 0 and i == rows.size() - 1 else 0.0))
	_build()
	_show_count()


func _ready() -> void:
	_button.grab_focus.call_deferred()
	if Overlay.reduced_motion(self):
		_finish()


func _process(delta: float) -> void:
	# A slow frame must not skip a declaration.
	if not _done:
		advance(minf(delta, 0.1))


func advance(seconds: float) -> void:
	_elapsed = minf(_elapsed + seconds, _end())
	var rows: Array = _model["declarations"]
	var started := 0
	for i in rows.size():
		var row: Dictionary = rows[i]
		var winner: String = _ranked(row["shares"])[0]
		_map.reveal(row["id"], _parties[winner]["colour"], clampf((_elapsed - _at[i]) / WIPE, 0.0, 1.0),
			"%d%%" % roundi(100.0 * float(row["shares"][winner])))
		if _elapsed >= _at[i]:
			started = i + 1
	if started != _declared:
		if started == _declared + 1:
			_tick()
		_declared = started
		_show_count()
	if _elapsed >= _end() and not _done:
		_done = true
		_show_result()


func skip() -> void:
	if _done:
		finished.emit()
	else:
		_finish()


func declared() -> int:
	return _declared


func total() -> int:
	return _model["declarations"].size()


func complete() -> bool:
	return _done


func _finish() -> void:
	advance(_end())
	_board.snap()


func _end() -> float:
	return 0.0 if _at.is_empty() else _at[-1] + WIPE


func _tick() -> void:
	var sfx := get_node_or_null("/root/UiSfx") if is_inside_tree() else null
	if sfx != null:
		sfx.clock_tick()


## The count as it stands: the chamber, the rows, the votes and the region
## that has just declared.
func _show_count() -> void:
	var rows: Array = _model["declarations"]
	var running: Dictionary = Model.running(_model, _declared)
	var share := {}
	for id in running["votes"]:
		share[id] = float(running["votes"][id]) / float(running["total"]) if float(running["total"]) > 0.0 else 0.0
	_board.show_count(running["seats"], share)
	_counter.text = COUNTED % [_declared, rows.size()]
	_votes.text = VOTES % _thousands(roundi(running["total"]))
	_map.wait_for(rows[_declared]["id"] if _declared < rows.size() else "")
	if _declared == 0:
		_region.text = CLOSED
		return
	var row: Dictionary = rows[_declared - 1]
	var ranked := _ranked(row["shares"])
	_region.text = _regions.get(row["id"], row["id"])
	_winner.text = WINNER % [_parties[ranked[0]]["name"], roundi(100.0 * float(row["shares"][ranked[0]]))]
	_winner.add_theme_color_override("font_color", _parties[ranked[0]]["colour"])
	_behind.text = BEHIND % [_parties[ranked[1]]["name"], roundi(100.0 * float(row["shares"][ranked[1]])),
		roundi(100.0 * float(row["turnout"]))] if ranked.size() > 1 else ""


func _show_result() -> void:
	var seats: Dictionary = _model["final_seats"]
	var largest := _ranked(seats)[0] as String
	var chamber := int(_model["seats"])
	var line := MAJORITY if int(seats[largest]) * 2 > chamber else NO_MAJORITY
	_result.text = TURNOUT % [line % [_parties[largest]["name"], int(seats[largest]), chamber],
		roundi(100.0 * float(_model["turnout"]))]
	_board.show_changes(_model["seat_changes"])
	_button.text = CONTINUE


## Party ids from the highest figure down, ties by id.
static func _ranked(figures: Dictionary) -> Array:
	var ids: Array = figures.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		return figures[a] > figures[b] or (figures[a] == figures[b] and a < b))
	return ids


static func _thousands(value: int) -> String:
	var digits := str(value)
	var at := digits.length() - 3
	while at > 0:
		digits = digits.insert(at, ",")
		at -= 3
	return digits


func _read_names(snapshot: Dictionary) -> void:
	var factions: Array = snapshot.get("factions", [])
	var colours := UiPalette.party_colors(factions.map(func(f: Dictionary) -> String: return String(f.get("color", ""))))
	var mine := String(snapshot.get("player", {}).get("party_id", ""))
	for i in factions.size():
		var faction: Dictionary = factions[i]
		var id := String(faction["id"])
		var label := String(faction.get("short_name", ""))
		_parties[id] = {"id": id, "name": label if label != "" else String(faction["name"]),
			"colour": colours[i], "mine": id == mine}
	for region: Dictionary in snapshot.get("regions", []):
		_regions[String(region["id"])] = String(region["name"])


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var night := ColorRect.new()
	night.color = UiPalette.WINDOW
	night.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(night)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	var page := _box(VBoxContainer.new(), 14)
	margin.add_child(page)
	_build_header(page)
	var body := _box(HBoxContainer.new(), 28)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	_map = MapView.new(_regions, _model["outside"])
	_map.outside_caption(OUTSIDE)
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.size_flags_stretch_ratio = 1.45
	body.add_child(_map)
	_build_column(body)
	var footer := _box(HBoxContainer.new(), 16)
	page.add_child(footer)
	_result = _trimmed(_label(footer, "Title", ""))
	_result.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button = CellButton.new()
	_button.name = "ElectionNightButton"
	_button.text = SKIP
	_button.custom_minimum_size = Vector2(220, 44)
	_button.pressed.connect(skip)
	footer.add_child(_button)


func _build_header(page: Container) -> void:
	var header := _box(HBoxContainer.new(), 20)
	page.add_child(header)
	_label(header, "Masthead", TITLE)
	var when := _label(header, "Title", "%s %d" % [Press.MONTHS[int(_model["month"]) - 1], int(_model["year"])])
	when.size_flags_vertical = Control.SIZE_SHRINK_END
	if _model["was_snap"]:
		var snap := _label(header, "Title", SNAP)
		snap.add_theme_color_override("font_color", UiPalette.GOLD)
		snap.size_flags_vertical = Control.SIZE_SHRINK_END
	_counter = _label(header, "Headline", "")
	_counter.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	_counter.size_flags_vertical = Control.SIZE_SHRINK_END


func _build_column(body: Container) -> void:
	var column := _box(VBoxContainer.new(), 6)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.custom_minimum_size = Vector2(440, 0)
	body.add_child(column)
	_region = _trimmed(_label(column, "BigFigure", ""))
	_winner = _trimmed(_label(column, "Title", ""))
	_behind = _trimmed(_label(column, "Muted", ""))
	var parties: Array = []
	for id in _model["order"]:
		if _parties.has(id):
			parties.append(_parties[id])
	var seats := int(_model["seats"])
	_board = Board.new(parties, seats, NEEDED % (seats / 2 + 1))
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_board)
	_votes = _trimmed(_label(column, "Muted", ""))


func _box(box: BoxContainer, gap: int) -> BoxContainer:
	box.add_theme_constant_override("separation", gap)
	return box


func _label(parent: Container, variation: String, text: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = variation
	label.text = text
	parent.add_child(label)
	return label


## A line whose text changes keeps its width: it never moves the layout.
func _trimmed(label: Label) -> Label:
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label
