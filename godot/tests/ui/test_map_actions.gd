extends SceneTree

## Plan 2b: the world map's country brief starts an initiative with the country
## and takes a public line on its last move, through the Diplomacy desk's actions.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

var t = TestSupportScript.new()
var h
var app: Node
var game: Node


func _initialize() -> void:
	_run.call_deferred()


func _ctl(node_name: String) -> Control:
	return app.find_child("CountryBrief", true, false).find_child(node_name, true, false)


func _pick(country: String) -> void:
	app.find_child("WorldMap", true, false).country_selected.emit(country)
	await h.frames(3)


func _options(country: String) -> Array:
	for row in app.snapshot["initiatives"]["countries"]:
		if String(row["id"]) == country:
			return row["options"]
	return []


func _option(country: String, id: String) -> Dictionary:
	for option in _options(country):
		if String(option["id"]) == id:
			return option
	return {}


## The dropdown's items that are rows, separators and placeholders aside.
func _rows(choice: OptionButton) -> Array:
	var rows := []
	for i in choice.item_count:
		var meta: Variant = choice.get_item_metadata(i)
		if meta is Dictionary:
			rows.append(meta)
	return rows


func _ids(rows: Array) -> Array:
	return rows.map(func(row: Dictionary) -> String: return String(row["id"]))


func _choose(choice: OptionButton, id: String) -> void:
	for i in choice.item_count:
		var meta: Variant = choice.get_item_metadata(i)
		if meta is Dictionary and String(meta["id"]) == id:
			choice.select(i)
			choice.item_selected.emit(i)
			return
	t.truth(false, "the list has no %s" % id)


func _chosen(choice: OptionButton) -> String:
	var meta: Variant = choice.get_selected_metadata()
	return String(meta["id"]) if meta is Dictionary else ""


## A power moves against a small state, as the month's beats would.
func _move(power: String, target: String) -> void:
	PowerSim._move(game._state, power, game._state.world_country(target), "pressure", {"lines": [], "stop": false})
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)


func _dashboard() -> Dictionary:
	var rects := {}
	for node_name in ["Header", "NationalPanel", "MapPanel", "MonthlyReport", "CountryBrief"]:
		rects[node_name] = (app.find_child(node_name, true, false) as Control).get_global_rect()
	return rects


func _run() -> void:
	h = AppHarness.new(self, "test_map_actions")
	app = await h.fresh("government")
	game = root.get_node("NativeGame")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	app._set_scope("world")
	await h.frames(3)
	var choice: OptionButton = _ctl("InitiativeChoice")
	var start: Button = _ctl("InitiativeStart")
	var note: Label = _ctl("InitiativeNote")
	var sentence: Label = _ctl("MoveSentence")
	var line: OptionButton = _ctl("LineChoice")
	var answer: Button = _ctl("LineAnswer")
	var facts: Label = _ctl("CountryFacts")
	var built := choice != null and start != null and note != null and sentence != null and line != null and answer != null
	t.truth(built, "the brief carries both actions")
	if not built:
		h.finish()
		quit(t.finish())
		return
	t.truth(not choice.is_visible_in_tree() and not line.is_visible_in_tree(), "neither before a country is picked")
	var before := _dashboard()

	await _pick("veldoria")
	t.truth(choice.is_visible_in_tree() and start.is_visible_in_tree(), "a country offers its initiatives")
	t.truth(not line.is_visible_in_tree() and not sentence.is_visible_in_tree(), "and no line: it has made no move")
	var options := _options("veldoria")
	t.equal(_ids(_rows(choice)), _ids(options), "the list is the Diplomacy desk's own options")
	var open: Array = options.filter(func(o: Dictionary) -> bool: return o["eligible"])
	var blocked: Array = options.filter(func(o: Dictionary) -> bool: return not o["eligible"])
	t.truth(open.size() > 1 and not blocked.is_empty(), "some can be started and some cannot")
	var first: Dictionary = open[0]
	t.equal(_chosen(choice), String(first["id"]), "the first that can be started is chosen")
	t.truth(not start.disabled and note.text.begins_with(CostLabel.text(first)), "with its cost on screen (%s)" % note.text)
	t.equal(Explain.hover_of(start)[2], first["effects_preview"], "and its effects on the button's hover")
	_choose(choice, String(blocked[0]["id"]))
	t.truth(start.disabled, "one that cannot be started cannot be pressed")
	t.equal(note.text, String(blocked[0]["disabled_reason"]), "and the brief says why")
	t.truth(Explain.hover_of(start)[1] == note.text and Explain.hover_of(choice)[1] == note.text, "on the hovers too")

	var spot := start.get_global_rect()
	var moved: Array = []
	for row: Dictionary in _rows(choice):
		_choose(choice, String(row["id"]))
		await h.frames(1)
		if start.get_global_rect() != spot:
			moved.append(row["id"])
	t.truth(moved.is_empty(), "no note moves the Start button (%s)" % [moved])
	t.truth(note.size.y >= 2.0 * note.get_line_height(), "two lines are held for it (%.0f px)" % note.size.y)

	# The clock pushes a snapshot every day: the list stays put and stays open.
	_choose(choice, String(open[1]["id"]))
	choice.grab_focus()
	var day := int(app.snapshot["date"]["day_index"])
	await h.tick(1)
	app._paused = true
	t.truth(int(app.snapshot["date"]["day_index"]) > day, "a day passed")
	t.truth(_chosen(choice) == String(open[1]["id"]) and choice.has_focus(), "a new day keeps the choice and the focus")
	choice.show_popup()
	await h.frames(2)
	day = int(app.snapshot["date"]["day_index"])
	await h.tick(1)
	app._paused = true
	t.truth(int(app.snapshot["date"]["day_index"]) > day and choice.get_popup().visible, "and leaves an open list open")
	choice.get_popup().hide()

	_choose(choice, "improve:")
	var running: int = game._state.foreign.initiatives.size()
	start.pressed.emit()
	await h.frames(3)
	t.equal(game._state.foreign.initiatives.size(), running + 1, "Start starts it")
	var status: String = app.find_child("DiplomacyStatus", true, false).text
	t.truth(status != "" and app._notice._footer.text == status, "and the status notice says so on the map (%s)" % app._notice._footer.text)
	t.truth(_chosen(choice) == "improve:" and start.disabled, "the same row now cannot be pressed again")
	t.equal(note.text, String(_option("veldoria", "improve:")["disabled_reason"]), "and says why")

	# A public line: on the newest move only, and only for the country that made it.
	await _move("krasova", "veldoria")
	await _move("krasova", "ozmara")
	await _pick("veldoria")
	t.truth(not line.is_visible_in_tree() and not answer.is_visible_in_tree(), "the target gets no line button: the move is Krasova's")
	await _pick("krasova")
	var newest: Dictionary = app.snapshot["world_moves"][0]
	t.truth(line.is_visible_in_tree() and answer.is_visible_in_tree() and sentence.is_visible_in_tree(), "the mover offers one")
	t.truth(sentence.text != "" and String(newest["text"]).begins_with(sentence.text), "naming the move (%s)" % sentence.text)
	t.truth(sentence.tooltip_text.contains(String(newest["text"])), "with all of it on the hover")
	t.truth(answer.disabled, "nothing is said until a line is picked")
	t.equal(_ids(_rows(line)), _ids(newest["options"]), "the desk's own lines")
	for control in [choice, start, line, answer]:
		t.truth(not Explain.hover_of(control).is_empty(), "%s has something to say to F1" % control.name)
	_choose(line, "praise")
	var praise: Dictionary = newest["options"].filter(func(o: Dictionary) -> bool: return o["id"] == "praise")[0]
	t.truth(not answer.disabled, "a picked line can be said")
	t.equal(Explain.hover_of(answer)[2], praise["preview"], "with its preview")

	# 1280x720: all of it inside the brief, and nothing else moved.
	t.equal(_dashboard(), before, "nothing on the dashboard moved or changed size")
	var brief: Control = app.find_child("CountryBrief", true, false)
	var inside := brief.get_global_rect().grow(0.5)
	for control in [choice, start, note, sentence, line, answer, _ctl("OpenInDiplomacy")]:
		t.truth((control as Control).is_visible_in_tree() and inside.encloses((control as Control).get_global_rect()), "%s is inside the brief (%s in %s)" % [control.name, control.get_global_rect(), inside])
	t.truth(inside.end.y <= 720.5 and inside.end.x <= 1280.5, "and the brief is on screen")
	t.truth(facts.size.y >= 5.0 * facts.get_line_height(), "the facts keep their first lines (%.0f px, %.0f a line)" % [facts.size.y, facts.get_line_height()])
	t.equal(facts.tooltip_text, facts.text, "and the whole of them is on the hover")

	answer.pressed.emit()
	await h.frames(3)
	t.equal(String(game._state.foreign.world_moves.back()["line"]), "praise", "the line is taken on the newest move")
	t.truth(app._notice._footer.text.contains(String(newest["actor_name"])), "and the status notice says so (%s)" % app._notice._footer.text)
	t.truth(bool(app.snapshot["world_moves"][1]["line_open"]), "(an older move is still open)")
	t.truth(not line.is_visible_in_tree() and not sentence.is_visible_in_tree(), "but the last move is answered, so the brief offers nothing more")

	await _pick("veldoria")
	await _pick("ardenia")
	t.truth(not choice.is_visible_in_tree() and not line.is_visible_in_tree(), "picking Ardenia offers no other country's actions")

	# Back from Ardenia, the brief shows what happened while it was off screen.
	await _pick("veldoria")
	app._set_scope("ardenia")
	await h.frames(2)
	t.truth(game.start_initiative("trade", "veldoria").get("ok", false), "a second initiative starts meanwhile")
	await h.frames(2)
	app._set_scope("world")
	await h.frames(2)
	var trade: Dictionary = _rows(choice).filter(func(o: Dictionary) -> bool: return o["id"] == "trade:")[0]
	t.truth(not trade["eligible"], "and the brief knows")
	h.finish()
	quit(t.finish())
