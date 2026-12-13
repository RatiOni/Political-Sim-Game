extends SceneTree

## Lesson L11: the ending names what happened. Arc lines, one promise kept and
## one broken (the largest, from the whole campaign), the course, the bloc
## leaders dealt with most, and the party's fate. Both branches.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


static func _state() -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	ForeignSim.ensure(state)
	return state


static func _record(state: GameState, title: String, money: float, verdict: String) -> void:
	var row := Trail.open_record(state, "programme", "%s:%d" % [title, state.turn], title, {}, {"money_m": money}, {})
	Trail.settle(state, row, verdict, "")


func _test_every_arc_end_has_a_line(t) -> void:
	var lines: Dictionary = ContentRepository.load_all()["catalogs"]["epilogue"]["lines"]
	var source := FileAccess.get_file_as_string("res://scripts/native/sim/arcs.gd")
	var found := RegEx.create_from_string("_(vasca|vetrenka)_end\\(state, \"([a-z_]+)\"").search_all(source)
	t.truth(found.size() >= 10, "sanity: the arc endings are found in the code (%d)" % found.size())
	var missing: Array = []
	for m in found:
		var id := "epilogue_%s_%s" % [m.get_string(1), m.get_string(2)]
		if not lines.has(id):
			missing.append(id)
	for arc in ["vasca", "vetrenka"]:
		if not lines.has("epilogue_%s_unresolved" % arc):
			missing.append("epilogue_%s_unresolved" % arc)
	t.equal(missing, [], "every end the code can store has a line, and so does an arc never ended")
	var state := _state()
	t.equal(LegacySim.ending_arcs(state)["vasca"], {"status": "unresolved", "line_id": "epilogue_vasca_unresolved"}, "an arc never ended reads unresolved")
	state.campaign_meta["vetrenka_status"] = "settled"
	t.equal(String(LegacySim.ending_arcs(state)["vetrenka"]["line_id"]), "epilogue_vetrenka_settled", "an ended arc names its line")


func _test_promises(t) -> void:
	var state := _state()
	t.equal(LegacySim.ending_promises(state), {}, "no settled record: the ending invents no promise")
	_record(state, "Early clinics", 300.0, "kept")
	state.turn += 5
	_record(state, "Small kept", 100.0, "kept")
	for i in range(Trail.ARCHIVE_LIMIT + 5):
		_record(state, "Filler %d" % i, 10.0, "partly_kept")
	t.truth(not state.trail.records.any(func(r: Dictionary) -> bool: return String(r["title"]) == "Early clinics"), "sanity: the early record has left the archive")
	var promises := LegacySim.ending_promises(state)
	t.equal(String(promises.get("kept", {}).get("title", "")), "Early clinics", "a kept promise from early on is still the one cited")
	t.truth(not promises.has("broken"), "with no broken record, no broken promise")
	_record(state, "Big kept", 500.0, "kept")
	_record(state, "Lost plan", 50.0, "broken")
	promises = LegacySim.ending_promises(state)
	t.equal(String(promises["kept"]["title"]), "Big kept", "a larger one settled later replaces it")
	t.equal(String(promises["broken"]["title"]), "Lost plan", "and a broken one is cited once there is one")
	_record(state, "Same size later", 500.0, "kept")
	t.equal(String(LegacySim.ending_promises(state)["kept"]["title"]), "Same size later", "a tie goes to the newer")
	var old := _state()
	_record(old, "Archive kept", 80.0, "kept")
	old.campaign_meta.erase(Trail.ENDING_KEY)
	t.equal(String(LegacySim.ending_promises(old)["kept"]["title"]), "Archive kept", "a save from before the keeper falls back to the archive")


func _test_leaders_and_party(t) -> void:
	var state := _state()
	t.equal(LegacySim.ending_leaders(state), [], "a campaign with no dealings names no leader")
	var works: Faction.Wing = null
	var line: Faction.Wing = null
	for f in state.country.factions:
		for w in f.wings:
			if w.id == "sd_works":
				works = w
			if w.id == "nc_line":
				line = w
	for i in 3:
		CauseLedger.note(state, works, "loyalty", CauseLedger.cause("promised", "promise_made", "bill%d" % i))
	CauseLedger.note(state, line, "loyalty", CauseLedger.cause("promised", "promise_made", "x"))
	var leaders := LegacySim.ending_leaders(state)
	t.equal(leaders.map(func(l: Dictionary) -> String: return String(l["bloc_id"])), ["sd_works", "nc_line"], "the blocs dealt with most come first")
	t.truth(int(leaders[0]["dealings"]) == 3 and String(leaders[0]["last"]["kind"]) == "promised", "each with its count and the last thing done")
	var party := LegacySim.ending_party(state)
	t.equal(String(party["last_result"]), "none", "no election yet: the result reads none")
	t.equal(int(party["seats_start"]), int(party["seats_end"]), "and the seats are where they began")


func _test_the_epilogue_holds_it_all(t) -> void:
	var state := _state()
	state.turn = LegacySim.HORIZON_TURN
	for i in 3:
		state.election_history.append(ElectionResult.new())
	LegacySim.maybe_epilogue(state)
	var e: Dictionary = state.campaign_meta.get("epilogue", {})
	t.truth(e.has("arcs") and e.has("promises") and e.has("course") and e.has("leaders") and e.has("party"), "the epilogue carries every new part: %s" % [e.keys()])
	t.equal((e["course"] as Array).size(), 3, "with the three bearings")
	t.truth((e["course"] as Array).all(func(b: Dictionary) -> bool: return not b.has("movers")), "as they stand, without their movers")
	var before := (state.campaign_meta["epilogue"] as Dictionary).duplicate(true)
	_record(state, "After the end", 999.0, "kept")
	LegacySim.maybe_epilogue(state)
	t.equal(state.campaign_meta["epilogue"], before, "computed once: a later change does not rewrite it")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_every_arc_end_has_a_line(t)
	_test_promises(t)
	_test_leaders_and_party(t)
	_test_the_epilogue_holds_it_all(t)
	quit(t.finish())
