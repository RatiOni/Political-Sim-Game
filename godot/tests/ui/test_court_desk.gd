extends SceneTree

## L10 on the opposition desk: court a bloc of a governing party and call its
## favour in on the confidence vote or the government's bill. A leader who listens
## owes a favour, one who refuses does not; every disabled button says the
## engine's reason; nothing changes size. Figures and rules come from the engine.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

var h
var app: Node
var state: GameState


func _initialize() -> void:
	_run.call_deferred()


func _show() -> void:
	app.apply_snapshot(app._game.snapshot())
	await h.frames(3)


func _panel() -> Control:
	return app.find_child("OppositionPanel", true, false)


func _button(node_name: String) -> Button:
	return _panel().find_child(node_name, true, false)


func _shown(node_name: String) -> String:
	return (_panel().find_child(node_name, true, false) as Label).text


func _rows() -> Array:
	return app.snapshot["opposition"]["court"]


func _wing(wing_id: String) -> Faction.Wing:
	for f in state.country.factions:
		for w in f.wings:
			if w.id == wing_id:
				return w
	return null


func _choose(wing_id: String) -> void:
	var choice: OptionButton = _panel().find_child("CourtChoice", true, false)
	for i in choice.item_count:
		if String(choice.get_item_metadata(i)["id"]) == wing_id:
			choice.select(i)
			choice.item_selected.emit(i)


func _press(t: Object, node_name: String) -> void:
	t.truth(not _button(node_name).disabled, "%s is open to press" % node_name)
	_button(node_name).pressed.emit()
	await h.frames(3)


func _sizes() -> Array:
	return ["CourtChoice", "CourtButton", "CourtState", "CallConfidenceButton", "CallBillButton"].map(
		func(n: String) -> Vector2: return (_panel().find_child(n, true, false) as Control).size) + [_panel().size]


func _run() -> void:
	var t = T.new()
	h = AppHarness.new(self, "test_court_desk")
	app = await h.fresh("opposition")
	state = app._game._state
	state.player.political_capital = 100.0
	state.opposition.government_bill = null
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	await _show()
	app.find_child("LegislationButton", true, false).pressed.emit()
	await h.frames(4)

	var choice: OptionButton = _panel().find_child("CourtChoice", true, false)
	t.truth(_rows().size() >= 2, "sanity: the government has blocs to court (%d)" % _rows().size())
	t.equal(choice.item_count, _rows().size(), "each governing bloc is in the list")
	if _rows().size() < 2:
		h.finish()
		quit(t.finish())
		return
	var short := ""
	for f: Dictionary in app.snapshot["factions"]:
		if String(f["id"]) == String(_rows()[0]["party_id"]):
			short = String(f["short_name"])
	t.truth(short != "" and choice.get_item_text(0).ends_with(short), "each bloc is named with its party (%s)" % choice.get_item_text(0))
	var willing := String(_rows()[0]["wing_id"])
	var refusing := String(_rows()[1]["wing_id"])
	_wing(willing).loyalty = BlocLeaders.LOYAL_ABOVE - 0.05
	_wing(refusing).loyalty = BlocLeaders.LOYAL_ABOVE + 0.3
	await _show()
	_choose(willing)
	await h.frames(2)

	# Before courting: the price is the engine's, no favour, neither call-in.
	var court := _button("CourtButton")
	t.truth(not court.disabled and court.text == "Court  · %.0f PC" % float(_rows()[0]["cost"]), "courting is open at the engine's price")
	t.equal(_shown("CourtState"), "Owes you no favour.", "nothing owed yet")
	for n: String in ["CallConfidenceButton", "CallBillButton"]:
		t.truth(_button(n).disabled and _button(n).tooltip_text == OppositionSim.words("favour.reasons.owes_nothing"),
			"%s waits for a favour and says so" % n)
	var sizes := _sizes()

	var before := state.player.political_capital
	await _press(t, "CourtButton")
	t.equal(state.player.political_capital, before - float(_rows()[0]["cost"]), "courting is paid for")
	var bloc := _wing(willing).name
	t.equal(_shown("OppositionStatus"), OppositionSim.words("court.messages.heard", {"bloc": bloc}), "a willing leader listens")
	t.truth(_shown("CourtState").contains("Owes you a favour."), "and owes one")
	t.truth(court.disabled and court.tooltip_text == OppositionActions.court_reason(state, willing), "courting again waits, with the engine's reason")
	t.truth(not _button("CallConfidenceButton").disabled, "the favour can be called in on the confidence vote")
	t.truth(_button("CallConfidenceButton").tooltip_text.contains("next confidence vote"), "and says what it will be held for")
	for n: String in ["CourtButton", "CallConfidenceButton", "CallBillButton"]:
		t.truth(_button(n).is_visible_in_tree() and not CellFit.elided(_button(n)), "%s's label is drawn in full at 1280x720" % n)
	t.truth(_button("CallBillButton").disabled and _button("CallBillButton").tooltip_text == OppositionActions.call_in_reason(state, willing, "bill"),
		"but not on a bill that is not there")

	await _press(t, "CallConfidenceButton")
	t.equal(_shown("OppositionStatus"), OppositionSim.words("favour.messages.called_in"), "the call is made")
	t.truth(_shown("CourtState").contains("called in on the next confidence vote"), "and shown against the bloc")
	t.truth(_button("CallConfidenceButton").disabled and _button("CallConfidenceButton").tooltip_text == OppositionSim.words("favour.reasons.already_called"),
		"once")
	OppositionSim.spend_courted_favours(state, "confidence")  # the vote is held
	await _show()
	_choose(willing)
	await h.frames(2)
	t.truth(_shown("CourtState").contains("Their favour is spent."), "a vote spends the favour")
	t.truth(_button("CallConfidenceButton").disabled and _button("CallConfidenceButton").tooltip_text == OppositionSim.words("favour.reasons.owes_nothing"),
		"and there is nothing left to call in")

	# A leader who refuses owes nothing.
	_choose(refusing)
	await h.frames(2)
	t.truth(_shown("CourtState").begins_with("Would refuse you"), "a loyal bloc is flagged before the capital is spent (%s)" % _shown("CourtState"))
	t.equal(court.tooltip_text, "Would refuse you and rally to the government.", "and on the button")
	await _press(t, "CourtButton")
	t.equal(_shown("OppositionStatus"), OppositionSim.words("court.messages.refused", {"bloc": _wing(refusing).name}), "a loyal leader refuses")
	t.equal(_shown("CourtState"), "Owes you no favour.", "and owes nothing")
	t.truth(_button("CallConfidenceButton").disabled, "so there is nothing to call in")

	# Courted again after the cooldown, now willing, on the government's bill.
	state.turn += OppositionActions.COURT_COOLDOWN
	state.opposition.government_bill = LawActions.catalog_law("minimum_wage_act")
	_wing(refusing).loyalty = BlocLeaders.LOYAL_ABOVE - 0.05
	await _show()
	_choose(refusing)
	await h.frames(2)
	await _press(t, "CourtButton")
	t.truth(not _button("CallBillButton").disabled, "with a bill before parliament the favour can go on it")
	t.truth(_button("CallBillButton").tooltip_text.contains("Spent when this bill is voted on."), "and says when it is spent")
	t.truth(not _shown("CourtState").contains("Will vote against"), "a loyal enough bloc is not voting against anyone")
	var loyalty := _wing(refusing).loyalty
	_wing(refusing).loyalty = ConfidenceSim.DEFECT_THRESHOLD - 0.05
	await _show()
	_choose(refusing)
	await h.frames(2)
	t.truth(_shown("CourtState").contains("Will vote against the government on a confidence vote."), "past the mark it says which vote (%s)" % _shown("CourtState"))
	t.equal((_panel().find_child("CourtState", true, false) as Label).tooltip_text, _shown("CourtState"), "and the whole line is on hover")
	t.truth(_button("CallConfidenceButton").disabled and _button("CallConfidenceButton").tooltip_text == OppositionSim.words("favour.reasons.already_against"),
		"so a favour would buy nothing there")
	_wing(refusing).loyalty = loyalty
	await _show()
	_choose(refusing)
	await h.frames(2)
	await _press(t, "CallBillButton")
	t.truth(_shown("CourtState").contains("called in on the government bill"), "and is shown against the bloc")
	t.equal(_sizes(), sizes, "nothing on the desk changed size")
	h.finish()
	quit(t.finish())
