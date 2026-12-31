extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _rects(app: Node) -> Array:
	var out: Array = []
	for n in ["Header", "NationalPanel", "MonthlyReport"]:
		out.append((app.find_child(n, true, false) as Control).get_global_rect())
	return out


func _select(app: Node, id: String) -> void:
	var choice: OptionButton = app.find_child("CountryChoice", true, false)
	for i in choice.item_count:
		if str(choice.get_item_metadata(i)) == id:
			choice.select(i)
			app._on_country_selected(i)
			return


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_initiatives_page")
	var app: Node = await h.fresh("government")
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(3)
	var before := _rects(app)
	app._open_diplomacy()
	await h.frames(3)
	t.equal(_rects(app), before, "opening the desk moves nothing on the dashboard")
	var section: InitiativesSection = app.find_child("InitiativesSection", true, false)
	t.truth(section != null and section.is_visible_in_tree(), "the Diplomacy desk carries the initiatives section")
	var gauge: CapacityGauge = app.find_child("CapacityGauge", true, false)
	var text: Label = gauge.find_child("CapacityText", true, false)
	t.truth(text.text.begins_with("Foreign Affairs is at"), "the gauge says where the ministry stands (%s)" % text.text)
	t.equal(text.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS, "and its text can never widen the page")
	var hover: Array = gauge.get_meta("effect_hover", ["", "", []])
	t.truth((hover[2] as Array).any(func(r: Dictionary) -> bool: return String(r["text"]).begins_with("Ordinary administration")), "its hover lists the load by source")
	t.equal(app.find_child("RunningInitiatives", true, false).get_child_count(), 0, "nothing runs at the start")
	var gauge_height := gauge.size.y

	# Start something through the game and see the page follow.
	var game: Node = root.get_node("NativeGame")
	var started: Dictionary = game.start_initiative("improve", "veldoria")
	t.truth(started.get("ok", false), "sanity: an initiative starts")
	app.apply_snapshot(started["snapshot"])
	await h.frames(2)
	var running: VBoxContainer = app.find_child("RunningInitiatives", true, false)
	t.equal(running.get_child_count(), 1, "the running list shows it")
	var row: Control = running.get_child(0)
	t.truth(row.find_child("RowLabel", true, false) != null and (row.find_child("RowLabel", true, false) as Label).text.contains("Improve relations"), "by name")
	t.truth(row.find_child("RowProgress", true, false) != null and (row.find_child("RowProgress", true, false) as Label).text.contains("4"), "with its months")
	var chip: Label = row.find_child("RowMark", true, false)
	t.equal(chip.text, InitiativeLook.mark("improve"), "and its kind's mark")
	var row_hover: Array = row.get_meta("effect_hover", ["", "", []])
	t.truth(not (row_hover[2] as Array).is_empty(), "the row has a hover with its effects")
	t.equal(gauge.size.y, gauge_height, "the gauge keeps its height")
	t.equal(_rects(app), before, "and nothing on the dashboard moved")

	# Cancel it through the button.
	var cancel: Button = row.find_child("CancelButton", true, false)
	cancel.pressed.emit()
	await h.frames(2)
	t.equal(app.find_child("RunningInitiatives", true, false).get_child_count(), 0, "cancelling removes it")

	# The options for a chosen country, with exact hovers.
	_select(app, "hanlin")
	await h.frames(2)
	var options: VBoxContainer = app.find_child("InitiativeOptions", true, false)
	var trade: Button = null
	for b in options.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("Trade agreement"):
			trade = b
	t.truth(trade != null and not trade.disabled, "Hanlin offers a trade agreement")
	var trade_option: Dictionary = {}
	for o in app.snapshot["initiatives"]["countries"].filter(func(c: Dictionary) -> bool: return String(c["id"]) == "hanlin")[0]["options"]:
		if String(o["label"]).begins_with("Trade agreement"):
			trade_option = o
	t.truth(trade.text.contains("Foreign Affairs to %d%% of capacity" % roundi(float(trade_option["load_after"]) * 100.0)), "its price is the ministry's capacity it leaves, in the gauge's unit (%s)" % trade.text)
	var spec: Array = trade.get_meta("effect_hover", ["", "", []])
	var rows: Array = spec[2]
	t.truth(rows.any(func(r: Dictionary) -> bool: return String(r["text"]).begins_with("Foreign Affairs workload")), "the hover states the ministry's load")
	t.truth(rows.any(func(r: Dictionary) -> bool: return String(r["text"]).contains("trust") and int(r["tone"]) == 1), "the trust it earns is green")
	t.truth(rows.any(func(r: Dictionary) -> bool: return String(r["text"]).contains("hold on") and int(r["tone"]) == 0), "the shift in a power's hold is neutral")
	t.truth(rows.any(func(r: Dictionary) -> bool: return int(r["tone"]) == -1) or rows.size() >= 4, "and the hover carries the whole list")
	var headings: Array = options.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.theme_type_variation == &"Section").map(func(l: Label) -> String: return l.text)
	t.truth("Relations" in headings and "Money" in headings, "options sit under headings (%s)" % [headings])
	var sanction_button: Button = null
	for b in options.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("Impose sanctions"):
			sanction_button = b
	var red: Array = (sanction_button.get_meta("effect_hover", ["", "", []])[2] as Array).filter(func(r: Dictionary) -> bool: return int(r["tone"]) == -1)
	t.truth(sanction_button.disabled or not red.is_empty(), "a sanction is refused with its reason, or shows red")
	trade.pressed.emit()
	await h.frames(2)
	t.equal(app.find_child("RunningInitiatives", true, false).get_child_count(), 1, "pressing it starts it and the list shows it")
	var status: Label = app.find_child("DiplomacyStatus", true, false)
	t.truth(status.text.contains("Hanlin") or status.text.contains("trade"), "and the desk says what happened (%s)" % status.text)
	_select(app, "hanlin")
	await h.frames(2)
	t.equal(options.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text.begins_with("Trade agreement") and not b.disabled).size(), 0, "a trade agreement already under way cannot be started again")
	var cancel_row: Control = app.find_child("RunningInitiatives", true, false).get_child(0)
	(cancel_row.find_child("CancelButton", true, false) as Button).pressed.emit()
	await h.frames(2)

	# Obligations in place, and the ISF only when suspended.
	var held: VBoxContainer = app.find_child("HeldSteps", true, false)
	t.truth(held.get_child_count() > 0, "the obligations in place are listed")
	t.truth(held.get_children().any(func(c: Node) -> bool: return (c as Label).text.contains("IN PLACE")), "as in place")
	t.equal(section.find_children("IsfButton", "Button", true, false).size(), 0, "no ISF button while the programme runs")
	game._state.foreign.isf["suspended"] = true
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	t.equal(section.find_children("IsfButton", "Button", true, false).size(), 1, "a suspended programme offers renegotiation")
	t.equal(app.find_child("OrientationSteps", true, false), null, "the old step list is gone")
	t.equal(app.find_child("DiplomacyActions", true, false), null, "and the old action list")
	t.truth(not game.has_method("diplomacy_act") and not game.has_method("orientation_act"), "the instant verbs are gone from the game")

	# Swamp the ministry: the gauge and the note say so.
	var state: GameState = game._state
	for kind in ["bloc", "bloc", "trade", "trade", "aid", "aid", "guarantee", "guarantee", "improve", "improve"]:
		state.foreign.initiatives.append(InitiativeSim.new_row(state, kind, "", state.world[state.foreign.initiatives.size()].id))
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	t.truth(text.text.contains("speed"), "an overloaded ministry says every initiative slows (%s)" % text.text)
	var capacity: Dictionary = app.snapshot["initiatives"]["capacity"]
	t.truth(float(capacity["load"]) > 1.0, "sanity: the load is over 100%%")
	t.equal(gauge.size.y, gauge_height, "the gauge still keeps its height")
	t.equal(_rects(app), before, "and nothing on the dashboard moved")

	# An absurdly long country name, on a running row and on the options, widens nothing.
	var desk: Control = section.get_parent()
	var desk_width := desk.size.x
	var window_width := root.size.x
	var long_country = state.world[0]
	var old_name: String = long_country.name
	long_country.name = "The Most Serene and Indivisible Federated Republic of ".repeat(4)
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	_select(app, long_country.id)
	await h.frames(2)
	t.truth(running.get_children().any(func(r: Node) -> bool: return (r.find_child("RowLabel", true, false) as Label).text.contains("Most Serene")), "sanity: a running row carries the long name")
	t.equal(desk.size.x, desk_width, "an absurdly long country name leaves the desk width unchanged")
	t.equal(root.size.x, window_width, "and the window width")
	t.equal(_rects(app), before, "and nothing on the dashboard moved")
	long_country.name = old_name
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)

	# Loyalty is named when it costs capacity.
	var minister := InitiativeSim.minister(state)
	minister.loyalty = 0.2
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	var note: Label = app.find_child("CapacityNote", true, false)
	t.truth(note.visible and note.text.contains(minister.name) and note.text.contains("20%"), "a disloyal minister is named, with the cost (%s)" % note.text)
	minister.loyalty = 1.0
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	t.truth(not note.visible, "and the note goes when loyalty costs nothing")

	# Out of office: the page says what is left.
	var opposition: Node = await h.fresh("opposition")
	opposition._open_diplomacy()
	await h.frames(3)
	var opp_note: Label = opposition.find_child("CapacityNote", true, false)
	t.truth(opp_note.visible and opp_note.text.contains("meet foreign leaders"), "out of office the page says only meetings are open (%s)" % opp_note.text)
	_select(opposition, "veldoria")
	await h.frames(2)
	var opp_options: VBoxContainer = opposition.find_child("InitiativeOptions", true, false)
	var buttons := opp_options.find_children("*", "Button", true, false)
	t.equal(buttons.size(), 1, "out of office a country offers one thing")
	t.truth((buttons[0] as Button).text.begins_with("Meet the leader") and not (buttons[0] as Button).disabled, "to meet its leader")
	t.equal((buttons[0] as Button).text, "Meet the leader", "and it carries no price")
	h.finish()
	quit(t.finish())
