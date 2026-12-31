extends SceneTree

## L3 on screen: a bloc's card calls in the favour it owes on the pending bill, or
## asks for one; the cabinet spends a favour so the outgoing party takes a change
## of minister without the loyalty cost. Refusals are the engine's, and nothing
## changes size as favours come and go.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

var app: Node
var h
var state: GameState


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t := T.new()
	h = AppHarness.new(self, "test_favour_controls")
	await _politics(t)
	await _cabinet(t)
	h.finish()
	quit(t.finish())


func _campaign() -> void:
	app = await h.fresh("government")
	state = app._game._state
	state.player.political_capital = 100.0


func _sync() -> void:
	app.apply_snapshot(app._game.snapshot())
	if is_instance_valid(app._politics_desk):
		app._refresh_politics_desk()
	await h.frames(2)


func _wings(faction_id: String) -> Array:
	for f in state.country.factions:
		if f.id == faction_id:
			return f.wings
	return []


func _wing(wing_id: String) -> Faction.Wing:
	for f in state.country.factions:
		for w in f.wings:
			if w.id == wing_id:
				return w
	return null


func _card(wing_id: String) -> Control:
	return app._politics_desk.find_child("Counterpart_wing_%s" % wing_id, true, false)


func _button(wing_id: String, node_name: String) -> Button:
	return _card(wing_id).find_child(node_name, true, false)


func _line(wing_id: String) -> String:
	return (_card(wing_id).find_child("FavourState", true, false) as Label).text


func _politics(t) -> void:
	await _campaign()
	await _sync()
	app._open_politics()
	await h.frames(3)
	var blocs: Array = app.snapshot["domestic"]["counterparts"].filter(func(r: Dictionary) -> bool: return String(r["wing_id"]) != "").map(func(r: Dictionary) -> String: return String(r["wing_id"]))
	t.truth(blocs.size() >= 2, "sanity: two blocs to deal with")
	var a: String = blocs[0]
	var b: String = blocs[1]
	var party_card: Node = app._politics_desk.find_child("Counterpart_party_*", true, false)
	t.truth(party_card != null and party_card.find_child("Favours", true, false) == null, "a party negotiator has no favour line")
	var sizes := [_card(a).size.y, _card(b).size.y]

	# Nothing either way and no bill up.
	t.equal(_line(a), "No favour owed.", "no favour yet")
	t.truth(_button(a, "CallInButton").disabled, "nothing to call in")
	t.equal(_button(a, "CallInButton").tooltip_text, "They owe you nothing.", "and says so")
	t.truth(_button(a, "AskButton").disabled, "no bill to ask about")
	t.equal(_button(a, "AskButton").tooltip_text, Favours.no_bill_reason(), "in the engine's words")

	Favours.make(state, _wing(a), Favours.OWED_TO_YOU, "promise_kept")
	await _sync()
	t.truth(_line(a).begins_with("They owe you since"), "a favour owed shows (%s)" % _line(a))
	t.truth(_button(a, "CallInButton").disabled, "still no bill to call it on")
	t.equal(_button(a, "CallInButton").tooltip_text, Favours.no_bill_reason(), "and says why")

	var bill := ""
	for row in app.snapshot["legislation"]["bills"]:
		if row["eligible"]:
			bill = row["id"]
			break
	var tabled: Dictionary = app._game.propose_law(bill)
	await _sync()
	t.truth(tabled.get("ok", false) and state.pending_law != null, "sanity: a bill is before parliament (%s)" % tabled.get("error", ""))

	var call_button := _button(a, "CallInButton")
	t.truth(not call_button.disabled, "owed, with a bill up: call it in (%s)" % call_button.tooltip_text)
	t.equal(_button(a, "AskButton").tooltip_text, Favours.ask_reason(state, a), "they already owe you, so there is nothing to ask")
	call_button.pressed.emit()
	await h.frames(3)
	t.equal(String(Favours.live(state, a, Favours.OWED_TO_YOU).get("called_on", "")), state.pending_law.id, "called in on the pending bill")
	t.truth(_line(a).ends_with("called in on this bill"), "the card says so (%s)" % _line(a))
	t.truth(_button(a, "CallInButton").disabled, "and it cannot be called twice")
	t.equal(_button(a, "CallInButton").tooltip_text, "Already called in on this bill.", "with that reason")

	var ask := _button(b, "AskButton")
	t.truth(not ask.disabled, "a bill up and nothing either way: ask (%s)" % ask.tooltip_text)
	t.truth(ask.tooltip_text.contains("%d months" % Favours.UNPAID_MONTHS) and ask.tooltip_text.contains("drops %.0f points" % (Favours.BROKEN_COST * 100.0)), "the hover says what happens if it is never repaid (%s)" % ask.tooltip_text)
	ask.pressed.emit()
	await h.frames(3)
	t.truth(not Favours.live(state, b, Favours.YOU_OWE).is_empty(), "asking leaves you owing them")
	t.truth(_line(b).begins_with("You owe them since") and _line(b).ends_with("for this bill"), "the card says so (%s)" % _line(b))
	t.truth(_button(b, "AskButton").disabled, "and you cannot ask again")
	t.equal(_button(b, "AskButton").tooltip_text, Favours.ask_reason(state, b), "until it is repaid")
	t.equal([_card(a).size.y, _card(b).size.y], sizes, "favours come and go without a card changing height")

	var months := func(n: int) -> String: return DomesticPoliticsDesk.favour_why({"you_owe": {"heading": "You owe them", "reason": "x.", "months_left": n}})
	t.truth(months.call(1).ends_with("1 month left to repay.") and months.call(2).ends_with("2 months left to repay."), "one month, two months")

	# A promise's months read as one month or several.
	for left in [1, 3]:
		var due: Dictionary = app.snapshot["domestic"].duplicate(true)
		due["promises"] = [{"counterpart_name": "Anton Veles", "status": "open", "label": "Raise pensions", "months_left": left}]
		app._politics_desk.apply_snapshot(due, app.snapshot["factions"], true)
		await h.frames(2)
		var line: Label = app._politics_desk.find_child("PromiseRows", true, false).get_child(0)
		t.truth(line.text.ends_with("(1 month remaining)" if left == 1 else "(3 months remaining)"), "the promise counts its months (%s)" % line.text)

	# While a government is being formed neither move is offered.
	var forming: Dictionary = app.snapshot["domestic"].duplicate(true)
	forming["formation"] = {"options": []}
	app._politics_desk.apply_snapshot(forming, app.snapshot["factions"], true)
	await h.frames(2)
	for node_name in ["CallInButton", "AskButton"]:
		var button := _button(b, node_name)
		t.equal([button.disabled, button.tooltip_text], [true, "Choose a government first."], "no %s while a government is being formed" % node_name)
	app._refresh_politics_desk()
	await h.frames(2)
	t.truth(_button(b, "AskButton").tooltip_text != "Choose a government first.", "and once one sits, the engine's reason is back")

	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	for node_name in ["CallInButton", "AskButton"]:
		var button := _button(a, node_name)
		t.truth(not CellFit.elided(button) and button.size.x >= CellFit.label_width(button), "at 720 %s reads whole" % node_name)
	t.truth(app._politics_desk.get_combined_minimum_size().x <= 1280.0, "and the desk still fits across")
	app._politics_overlay.close()
	await h.frames(3)


func _appoint_first(desk: Control) -> void:
	var cards: Array = desk.find_child("Candidates", true, false).get_children()
	(cards[0].find_child("AppointButton", true, false) as Button).pressed.emit()


func _cabinet(t) -> void:
	await _campaign()
	await _sync()
	app._open_cabinet()
	await h.frames(3)
	var desk: Control = app.find_child("CabinetPanel", true, false)
	var by_party := {}
	for row in app.snapshot["cabinet"]["portfolios"]:
		if row["incumbent"] is Dictionary:
			by_party.get_or_add(String(row["incumbent"]["faction_id"]), []).append(String(row["portfolio"]))
	var party := ""
	for id in by_party:
		if by_party[id].size() >= 2 and not _wings(id).is_empty():
			party = id
			break
	t.truth(party != "", "sanity: a party with two posts and a bloc")
	if party == "":
		return
	var first: String = by_party[party][0]
	var second: String = by_party[party][1]
	var wing: Faction.Wing = _wings(party)[0]

	desk.select(first)
	await h.frames(2)
	var favour: OptionButton = desk.find_child("FavourChoice", true, false)
	var draw: Button = desk.find_child("DrawShortlistButton", true, false)
	t.truth(favour.disabled and favour.item_count == 1, "nothing to call in")
	t.equal(favour.tooltip_text, "No bloc of the outgoing minister's party owes you a favour.", "and says so")
	var loads := desk.find_children("LoadBar", "", true, false).size()
	var row_size := [favour.size, draw.size]

	Favours.make(state, wing, Favours.OWED_TO_YOU, "promise_kept")
	await _sync()
	desk.select(first)
	await h.frames(2)
	t.truth(not favour.disabled and favour.item_count == 2, "the bloc's favour is offered")
	t.equal(favour.get_item_text(1), "Call in: %s" % wing.name, "named by its bloc alone")
	var font := favour.get_theme_font("font")
	var room := favour.size.x - favour.get_theme_stylebox("normal").get_margin(SIDE_LEFT) - favour.get_theme_stylebox("normal").get_margin(SIDE_RIGHT) \
		- favour.get_theme_icon("arrow").get_width() - favour.get_theme_constant("arrow_margin")
	for f in state.country.factions:
		for w in f.wings:
			var width := font.get_string_size("Call in: %s" % w.name, HORIZONTAL_ALIGNMENT_LEFT, -1, favour.get_theme_font_size("font_size")).x
			t.truth(width <= room, "'Call in: %s' reads whole (%.0f of %.0f)" % [w.name, width, room])
	t.truth(favour.tooltip_text.contains("%.0f-point" % (CabinetActions.PARTY_CHANGE_COST * 100.0)) and favour.tooltip_text.contains("still loses %.0f" % (CabinetActions.DISMISSAL_COST * 100.0)), "the hover says what the favour spares and what it does not (%s)" % favour.tooltip_text)

	# A bloc you owe cannot be called on; the choice says so instead of denying the favour.
	Favours.make(state, wing, Favours.YOU_OWE, "asked")
	await _sync()
	desk.select(first)
	await h.frames(2)
	t.equal([favour.disabled, favour.tooltip_text], [true, Favours.call_in_reason(state, wing.id)], "owed both ways: the engine's refusal")
	Favours.repay(state, Favours.live(state, wing.id, Favours.YOU_OWE))
	await _sync()
	desk.select(first)
	await h.frames(2)
	t.truth(not favour.disabled, "repaid, it is offered again")
	t.truth(loads > 0, "sanity: the ministries show their load")
	t.equal(desk.find_children("LoadBar", "", true, false).size(), loads, "choosing a post keeps them")
	t.equal([favour.size, draw.size], row_size, "nothing changes size")

	# A minister from the same party costs it nothing, so the favour is kept.
	t.truth(not draw.disabled, "sanity: a shortlist can be drawn")
	draw.pressed.emit()
	await h.frames(3)
	(state.cabinet_shortlists[first][0] as Minister).faction_id = party
	await _sync()
	favour.select(1)
	_appoint_first(desk)
	await h.frames(3)
	t.truth(not state.cabinet_shortlists.has(first), "sanity: the appointment happened")
	t.truth(not Favours.live(state, wing.id, Favours.OWED_TO_YOU).is_empty(), "a minister of the same party does not spend it")

	var other := ""
	for f in state.country.factions:
		if f.id != party:
			other = f.id
			break
	desk.select(second)
	await h.frames(2)
	t.truth(not draw.disabled, "sanity: a shortlist can be drawn")
	draw.pressed.emit()
	await h.frames(3)
	(state.cabinet_shortlists[second][0] as Minister).faction_id = other
	await _sync()
	favour.select(1)
	_appoint_first(desk)
	await h.frames(3)
	t.truth(not state.cabinet_shortlists.has(second), "sanity: the second appointment happened")
	t.truth(Favours.live(state, wing.id, Favours.OWED_TO_YOU).is_empty(), "another party's minister: the favour is spent on the change")
	t.truth(favour.disabled, "and none is left to offer")

	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	t.truth(app.size.x <= 1281.0 and desk.get_global_rect().encloses(favour.get_global_rect()), "at 720 the favour choice sits inside the desk (%.0f wide)" % app.size.x)
