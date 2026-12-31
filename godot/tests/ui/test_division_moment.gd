extends SceneTree

## The Division on screen: it opens when a close vote falls due and not
## otherwise, holds the clock, and skipping, watching or closing it gives the
## same game as before the moment existed.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const LawActionsScript = preload("res://scripts/native/actions/law_actions.gd")
const DivisionView = preload("res://scripts/native/presentation/stage/division.gd")
const Moment = preload("res://scripts/ui/stage/division_moment.gd")

var h: RefCounted
var close_bill := ""
var wide_bill := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	h = AppHarness.new(self, "test_division_moment")
	h.allow(1200)
	var app := await _fresh()
	close_bill = _find(app, true)
	wide_bill = _find(app, false)
	t.truth(close_bill != "" and wide_bill != "", "bills for a close and a wide vote (%s, %s)" % [close_bill, wide_bill])
	await _test_wide_vote_has_no_moment(t)
	await _test_close_vote_opens_and_is_played(t)
	await _test_what_waited_is_said(t)
	await _test_same_game_however_watched(t)
	await _test_vote_button(t)
	await _test_reload_and_reduced_motion(t)
	await _test_only_a_stopping_vote_is_held(t)
	await _test_a_loaded_vote_holds_a_running_clock(t)
	await _test_a_vote_on_the_first_is_autosaved_decided(t)
	await _test_the_governments_bill_in_the_chamber(t)
	h.finish()
	quit(t.finish())


func _fresh() -> Node:
	var app: Node = await h.fresh("government")
	app._game._state.player.political_capital = 200.0
	app.apply_snapshot(app._game.snapshot())
	return app


## The first bill whose vote day is close (or wide), tried on copies of the app's campaign.
func _find(app: Node, close: bool) -> String:
	var base: Dictionary = app._game._state.to_dict()
	for law in LawActionsScript.catalog_laws():
		var probe = NativeGameScript.new()
		probe._state = GameState.from_dict(base)
		probe.hold_divisions = true
		var result := {}
		if probe.propose_law(law.id).get("ok", false):
			for i in 20:
				result = probe.advance_day()
				if result.has("vote") or result.get("held", false):
					break
		probe.free()
		if bool(result.get("held", false)) if close else result.has("vote"):
			return law.id
	return ""


func _table(app: Node, bill: String) -> void:
	app._game.propose_law(bill)
	await h.frames(2)


func _pending(app: Node) -> Variant:
	return app._game._state.pending_law


## Days until the vote is decided or the chamber opens.
func _to_the_day(app: Node) -> void:
	for i in 20:
		await h.tick(1)
		if app._stage.busy() or _pending(app) == null:
			return


func _moment(app: Node) -> Control:
	var frame: Variant = app._stage._current
	return frame.moment if frame != null else null


func _press(moment: Control, button_name: String) -> void:
	(moment.find_child(button_name, true, false) as Button).pressed.emit()
	await h.frames(2)


func _text(moment: Control, label_name: String) -> String:
	return String((moment.find_child(label_name, true, false) as Label).text)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout
	await process_frame


func _escape() -> void:
	var event := InputEventAction.new()
	event.action = "back"
	event.pressed = true
	root.push_input(event)
	await h.frames(2)


func _test_wide_vote_has_no_moment(t) -> void:
	var app := await _fresh()
	await _table(app, wide_bill)
	await _to_the_day(app)
	t.truth(not app._stage.busy() and _moment(app) == null, "a wide vote opens nothing")
	t.truth(_pending(app) == null, "and the clock holds it as before")


func _test_close_vote_opens_and_is_played(t) -> void:
	var app := await _fresh()
	await _table(app, close_bill)
	var vote_day := LawActionsScript.vote_day_index(app._game._state)
	await h.tick(1)
	t.truth(_moment(app) == null, "nothing before the vote day")
	await _to_the_day(app)
	var moment := _moment(app)
	t.truth(moment != null, "a close vote opens the chamber")
	if moment == null:
		return
	t.equal(app._game._state.day_index, vote_day, "on its day")
	t.truth(app._clock_held() and app._paused and _pending(app) != null, "the clock is held and the bill waits")
	var blocs: Array = app.snapshot["stage"]["division"]["blocs"]
	t.truth(moment._counted.size() < blocs.size() - 3, "the blocs stand one at a time")
	await _wait(0.45 * blocs.size())
	t.equal(moment._counted.size(), blocs.size() - 3, "all but the closest three are counted")
	var fence: Array = blocs.slice(-3)
	var fence_row: Node = moment.find_child("Row_%s" % fence[0]["id"], true, false)
	t.truth(String((fence_row.find_child("Say", true, false) as Label).text).contains(String(fence[0]["leader"])), "the fence speaks through its leader")
	var was := root.size
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(4)
	_check_whole(t, app, moment)
	# A bill with two clauses, the longest names: the drop buttons share a line.
	var data: Dictionary = (app.snapshot["stage"]["division"] as Dictionary).duplicate(true)
	data["clauses"] = [{"id": "a", "name": "National preference"}, {"id": "b", "name": "Regional allocation"}]
	var second := Moment.new()
	second.setup(app, data, app.snapshot.get("factions", []))
	moment.get_parent().add_child(second)
	second.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await h.frames(3)
	_check_whole(t, app, second)
	second.free()
	root.size = was
	app._resize_layout()
	await h.frames(2)
	var asked := ""
	for bloc in fence:
		if (moment.find_child("Ask_%s" % bloc["id"], true, false) as Button).visible:
			asked = bloc["id"]
			break
	t.truth(asked != "", "a favour can be asked of the fence")
	await _press(moment, "Ask_%s" % asked)
	t.truth(_text(moment, "Moves").ends_with("2"), "a move is used (%s)" % _text(moment, "Moves"))
	t.truth(moment._counted.has(asked), "and the bloc asked is counted")
	t.truth(app._game._state.domestic.favours.any(func(f): return String(f["wing_id"]) == asked), "the favour is real")
	app.autosave_slot = h.slot + "_auto"  # mid-month: no month's autosave holds the waiting vote
	if FileAccess.file_exists(_autosave_file(app)):
		DirAccess.remove_absolute(_autosave_file(app))
	await _press(moment, "VoteButton")
	await _wait(0.45 * 4)
	t.truth(_pending(app) == null, "letting them vote decides the bill")
	t.truth(not FileAccess.file_exists(_autosave_file(app)), "mid-month the decided vote writes no autosave")
	var result := _text(moment, "Result")
	t.truth(result.begins_with("Carried") or result.begins_with("Defeated"), "the result is read out (%s)" % result)
	t.truth(_text(moment, "Anyway") != "", "with who would have backed it anyway (%s)" % _text(moment, "Anyway"))
	await _check_a_long_line(t, app, moment, blocs)
	await _press(moment, "CloseButton")
	await h.frames(30)
	t.truth(not Overlay.any_open(self) and _moment(app) == null, "closing returns to the dashboard")


## With situations set to "show", one waiting behind the vote is named with the result.
func _test_what_waited_is_said(t) -> void:
	var settings: Node = root.get_node("Settings")
	settings._values["messages/situation"] = "show"
	for behind in [false, true]:
		var app := await _fresh()
		await _table(app, close_bill)
		if behind:
			Agenda.schedule(app._game._state, LawActionsScript.vote_day_index(app._game._state), "situation_arrives",
				{"event_id": "general_strike", "label": "Strike"})
		await _to_the_day(app)
		await _escape()
		await h.frames(3)
		t.equal(app._notice._footer.text.contains("A major situation is waiting"), behind,
			"a situation behind the vote is named only when one waited (%s)" % app._notice._footer.text)
	settings._values.erase("messages/situation")


## The longest the result line can read, at the smallest window.
func _check_a_long_line(t, app: Node, moment: Control, blocs: Array) -> void:
	var was := root.size
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	var all: Array = blocs.map(func(b): return b.merged(
		{"favour": true, "free_aye": true, "you_owe": true, "opening_aye": true}, true))
	(moment.find_child("Anyway", true, false) as Label).text = DivisionView.anyway_line(all)
	await h.frames(4)
	var page := moment.find_children("*", "MarginContainer", false, false)[0] as Control
	var close := moment.find_child("CloseButton", true, false) as Button
	t.truth(page.get_combined_minimum_size().x <= 1280.0,
		"a long line wraps rather than widening the screen (%d)" % page.get_combined_minimum_size().x)
	t.truth(Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(close.get_global_rect()), "and Close stays on screen")
	root.size = was
	app._resize_layout()


## The game after the vote day, with the moment skipped, watched, closed or never built.
func _play(t, how: String) -> Dictionary:
	var app := await _fresh()
	if how == "off":
		app._stage.features.erase("division")
		app._game.hold_divisions = false
	await _table(app, close_bill)
	await _to_the_day(app)
	var moment := _moment(app)
	t.truth((moment != null) == (how != "off"), "%s: the chamber opens unless switched off" % how)
	match how:
		"skip":
			await _escape()
			t.truth(_pending(app) == null, "Escape lets them vote")
			await _escape()
		"watch":
			await _press(moment, "VoteButton")
			await _wait(0.45 * 14)
			await _press(moment, "CloseButton")
		"close":
			app._stage._current.close()
	await h.frames(30)
	return app._game._state.to_dict()


func _test_same_game_however_watched(t) -> void:
	var plain := await _play(t, "off")
	t.equal(await _play(t, "skip"), plain, "skipped: the same game as before the moment existed")
	t.equal(await _play(t, "watch"), plain, "watched: the same game")
	t.equal(await _play(t, "close"), plain, "closed: the same game")


func _test_vote_button(t) -> void:
	for bill in [close_bill, wide_bill]:
		var app := await _fresh()
		await _table(app, bill)
		Agenda.cancel(app._game._state, "bill_vote")  # a bill with no date: only the button decides it
		app._open_legislation()
		app.apply_snapshot(app._game.snapshot())
		await h.frames(3)
		var vote := app.find_child("VoteBillButton", true, false) as Button
		t.truth(not vote.disabled, "the vote can be called")
		vote.pressed.emit()
		await h.frames(3)
		if bill == close_bill:
			t.truth(_moment(app) != null and _pending(app) != null, "a close vote called by hand opens the chamber first")
			await _escape()
			t.truth(_pending(app) == null, "and skipping calls it")
		else:
			t.truth(_moment(app) == null and _pending(app) == null, "a wide one is simply called")


## Options > Messages: a vote waits only while your bill's vote stops the clock.
func _test_only_a_stopping_vote_is_held(t) -> void:
	var settings: Node = root.get_node("Settings")
	for choice in ["quiet", "show", "pause"]:
		var app := await _fresh()
		settings._values["messages/vote"] = choice  # set_value refuses it until that setting lands
		settings.changed.emit("messages/vote")
		t.equal(app._game.hold_divisions, choice == "pause", "%s: the hold follows the setting at once" % choice)
		await _table(app, close_bill)
		await _to_the_day(app)
		if choice == "pause":
			t.truth(_moment(app) != null and _pending(app) != null, "pause: the close vote waits for the chamber")
		else:
			t.truth(_moment(app) == null and _pending(app) == null, "%s: decided on the day, as before" % choice)
	settings._values.erase("messages/vote")
	settings.changed.emit("messages/vote")


## Loads the app's save as the save dialog closes, clock running: days passed before the next frame.
func _load_while_running(app: Node) -> int:
	var dialog := Node.new()
	dialog.add_to_group(Overlay.GROUP)
	root.add_child(dialog)
	app._do_load()
	dialog.remove_from_group(Overlay.GROUP)
	dialog.queue_free()
	var day: int = app._game._state.day_index
	app._paused = false
	app._clock_elapsed = 999.0
	app._process(0.0)
	return app._game._state.day_index - day


func _test_a_loaded_vote_holds_a_running_clock(t) -> void:
	for waiting in [false, true]:
		var app := await _fresh()
		if waiting:
			await _table(app, close_bill)
			await _to_the_day(app)
		t.truth(app._game.save(app.save_slot).get("ok", false), "saved")
		app._stage.reset()
		if waiting:
			t.equal(_load_while_running(app), 0, "no day passes before the chamber shows")
			await h.frames(3)
			t.truth(_moment(app) != null, "then it shows")
		else:
			t.equal(_load_while_running(app), 1, "with no vote waiting the clock runs on")


## The campaign in the app's autosave slot.
func _autosaved(app: Node) -> GameState:
	var probe = NativeGameScript.new()
	probe.load(app.autosave_slot)
	var state: GameState = probe._state
	probe.free()
	return state


func _autosave_file(app: Node) -> String:
	return "user://saves/%s.json" % app.autosave_slot


func _test_a_vote_on_the_first_is_autosaved_decided(t) -> void:
	var app := await _fresh()
	app.autosave_slot = h.slot + "_auto"
	await _table(app, close_bill)
	var s: GameState = app._game._state
	var first := s.day_index + Calendar.days_in_month(s.year, s.month) - s.day + 1
	Agenda.cancel(s, "bill_vote")
	Agenda.schedule(s, first, "bill_vote", {"bill_id": close_bill, "label": "Vote"})
	for i in 40:
		await h.tick(1)
		if app._stage.busy() or _pending(app) == null:
			break
	var moment := _moment(app)
	t.truth(moment != null and app._game._state.day == 1, "the chamber opens on the 1st")
	if moment == null:
		return
	t.truth(_autosaved(app).pending_law != null, "the month's autosave still has the vote waiting")
	await _press(moment, "VoteButton")
	await _wait(0.45 * 14)  # the chamber has only just opened: every bloc still has to stand
	t.truth(_pending(app) == null, "the vote is decided on the 1st")
	t.truth(_autosaved(app).pending_law == null, "deciding it autosaves again, so a reload does not replay it")
	DirAccess.remove_absolute(_autosave_file(app))


## The government brings `bill`, every party pushed by `push`.
static func _bring(game, bill: String, push: float) -> void:
	var notes: Array[String] = []
	OppositionSim._introduce(game._state, LawActionsScript.catalog_law(bill), notes)
	var law: Law = game._state.opposition.government_bill
	for f in game._state.country.factions:
		law.lobbying_bonus[f.id] = float(law.lobbying_bonus.get(f.id, 0.0)) + push


## [bill, push] of a government vote close on its day, tried on copies of the app's campaign.
func _find_government_bill(app: Node) -> Array:
	var base: Dictionary = app._game._state.to_dict()
	for push in [0.0, -0.15, 0.15, -0.3, 0.3]:
		for law in LawActionsScript.catalog_laws():
			if law.tier == "executive_order":
				continue
			var probe = NativeGameScript.new()
			probe._state = GameState.from_dict(base)
			probe.hold_divisions = true
			_bring(probe, law.id, push)
			var result := {}
			for i in 30:
				result = probe.advance_day()
				if result.has("government_vote") or result.get("held", false):
					break
			probe.free()
			if result.get("held", false):
				return [law.id, push]
	return ["", 0.0]


## In opposition: a close government vote opens the chamber, where courting,
## calling in and declaring are the moves, and then they vote.
func _test_the_governments_bill_in_the_chamber(t) -> void:
	var app: Node = await h.fresh("opposition")
	app._game._state.player.political_capital = 200.0
	var found := _find_government_bill(app)
	t.truth(found[0] != "", "a government bill with a close vote (%s)" % [found])
	if found[0] == "":
		return
	_bring(app._game, found[0], found[1])
	app.apply_snapshot(app._game.snapshot())
	var heard: Array = []
	app.ui_event.connect(func(kind: String, _arg: String) -> void: heard.append(kind))
	for i in 30:
		await h.tick(1)
		if app._stage.busy() or app._game._state.opposition.government_bill == null:
			break
	var moment := _moment(app)
	t.truth(moment != null and app._clock_held(), "a close government vote opens the chamber and holds the clock")
	if moment == null:
		return
	var target := ""
	for bloc in app.snapshot["stage"]["division"]["blocs"]:
		var court := moment.find_child("Court_%s" % bloc["id"], true, false) as Button
		if court != null and court.visible:
			target = bloc["id"]
	t.truth(target != "", "a governing bloc can be courted")
	if target == "":
		return
	var was := root.size
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(4)
	_check_whole(t, app, moment)
	for f in app._game._state.country.factions:
		for w in f.wings:
			if w.id == target:
				w.loyalty = 0.4  # restless enough to listen
	await _press(moment, "Court_%s" % target)
	t.truth(_text(moment, "Moves").contains("Moves left: 2"), "courting is a move (%s)" % _text(moment, "Moves"))
	t.truth(_text(moment, "Status") != "", "and the leader's answer is shown (%s)" % _text(moment, "Status"))
	await h.frames(2)
	var status := moment.find_child("Status", true, false) as Label
	t.truth(status.get_visible_line_count() >= status.get_line_count(), "in full")
	t.truth((moment.find_child("CallIn_%s" % target, true, false) as Button).visible, "a favour to call in")
	await _press(moment, "CallIn_%s" % target)
	t.truth(not (moment.find_child("CallIn_%s" % target, true, false) as Button).visible, "called in")
	var oppose := moment.find_child("Respond_oppose", true, false) as Button
	t.truth(oppose.is_visible_in_tree() and not oppose.disabled, "your answer can be given here")
	await _press(moment, "Respond_oppose")
	t.equal(_text(moment, "Declared"), DivisionView.TEXT["declared"]["oppose"], "you declare from the chamber")
	t.truth(heard.has("bill_responded"), "and the guide hears it")
	t.truth(["support", "oppose", "amend"].all(func(r): return not (moment.find_child("Respond_%s" % r, true, false) as Button).visible), "only once")
	await _press(moment, "VoteButton")
	await _wait(0.45 * 14)
	t.truth(app._game._state.opposition.government_bill == null, "they vote")
	var result := _text(moment, "Result")
	t.truth(result.begins_with("Carried") or result.begins_with("Defeated"), "the result is read out (%s)" % result)
	t.truth(_text(moment, "Anyway") != "", "with who would have voted no anyway (%s)" % _text(moment, "Anyway"))
	t.equal(_text(moment, "Status"), "", "the last answer leaves with the result")
	root.size = was
	app._resize_layout()
	await _press(moment, "CloseButton")
	await h.frames(30)
	t.truth(not Overlay.any_open(self) and _moment(app) == null, "closing returns to the dashboard")


## In the chamber at the smallest window: no button cut, every hint whole in its
## row, and the chamber not squeezed to a sliver by the list.
func _check_whole(t, app: Node, moment: Control) -> void:
	var chamber := moment.find_child("Chamber", true, false) as Control
	var least := 400 if bool(app.snapshot["stage"]["division"].get("opposition", false)) else 560
	t.truth(chamber.size.x >= least, "the chamber keeps its room (%d)" % int(chamber.size.x))
	var scroll := moment.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	var list := scroll.get_child(0) as Control
	t.truth(list.size.y <= scroll.size.y, "every bloc shows at once (%d in %d)" % [int(list.size.y), int(scroll.size.y)])
	for button: Button in moment.find_children("*", "Button", true, false):
		if button.is_visible_in_tree():
			t.truth(not CellFit.elided(button), "%s shows whole" % button.name)
	for bloc in app.snapshot["stage"]["division"]["blocs"]:
		var row := moment.find_child("Row_%s" % bloc["id"], true, false) as Control
		var say := row.find_child("Say", true, false) as Label
		t.truth(say.get_visible_line_count() >= say.get_line_count() and row.size.y <= 44.0,
			"%s: '%s' is whole and the row keeps its height (%d)" % [bloc["id"], say.text, int(row.size.y)])


func _test_reload_and_reduced_motion(t) -> void:
	var app := await _fresh()
	await _table(app, close_bill)
	await _to_the_day(app)
	t.truth(app._game.save(app.save_slot).get("ok", false), "a waiting vote saves")
	var settings: Node = root.get_node("Settings")
	var was: Variant = settings.get_value("display/reduced_motion")
	settings.set_value("display/reduced_motion", true)
	app._do_load()
	await h.frames(3)
	var moment := _moment(app)
	t.truth(moment != null and _pending(app) != null, "a load brings the chamber back")
	if moment != null:
		var blocs: Array = app.snapshot["stage"]["division"]["blocs"]
		t.equal(moment._counted.size(), blocs.size() - 3, "reduced motion counts at once")
		await _press(moment, "VoteButton")
		t.truth(_pending(app) == null and _text(moment, "Result") != "", "and reads the result at once")
	settings.set_value("display/reduced_motion", was)
