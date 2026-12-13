extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


static func _state(role: String = "government", seed: int = 515151) -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {
		"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": role, "seed": seed})
	state.rng = SimRng.from_seed(seed)
	BudgetSim.ensure_budget_state(state)
	return state


func _test_grades(t) -> void:
	t.equal(LegacySim.grade(0.2), "A", "big positive record grades A")
	t.equal(LegacySim.grade(0.0), "C", "ordinary record grades C")
	t.equal(LegacySim.grade(-0.2), "E", "big negative record grades E")
	var last := 99
	for s in [-0.3, -0.07, 0.0, 0.05, 0.3]:
		var rank := "EDCBA".find(LegacySim.grade(s))
		t.truth(rank >= 0 and (last == 99 or rank >= last), "grade never falls as score rises (%.2f)" % s)
		last = rank


func _test_report_roles(t) -> void:
	var gov := _state("government")
	var a := LegacySim.term_report(gov, true)
	var b := LegacySim.term_report(gov, true)
	t.equal(a, b, "term report is deterministic")
	t.equal(a["role"], "government", "governing player gets a government report")
	t.equal((a["reasons"] as Array).size(), 3, "government report explains its grade")
	gov.stability_value = 0.95
	t.truth(float(LegacySim.term_report(gov, true)["score"]) > float(a["score"]), "better stability scores higher")
	var opp := _state("opposition")
	t.equal(LegacySim.term_report(opp, false)["role"], "opposition", "opposition player gets an opposition report")


func _test_election_appends_report(t) -> void:
	var state := _state()
	var notes := Elections.report(state, Elections.hold(state, false))
	t.equal((state.campaign_meta.get("term_reports", []) as Array).size(), 1, "one election appends one report")
	var found := false
	for n in notes:
		found = found or n.begins_with("Term report:")
	t.truth(found, "election digest mentions the term report")


func _test_a_real_campaign_ends_after_its_third_election(t) -> void:
	var state := _state()
	for m in LegacySim.HORIZON_TURN - 1:
		NativeGameScript.next_month(state)
	t.truth(not state.campaign_meta.has("epilogue"), "no epilogue in the month before (turn %d)" % state.turn)
	NativeGameScript.next_month(state)
	t.equal([state.year, state.month], [2005, 3], "the horizon month is March 2005")
	t.truth(state.campaign_meta.has("epilogue"), "the epilogue fires then")
	var reports: Array = state.campaign_meta.get("term_reports", [])
	t.truth(reports.size() >= 3 and int(reports[-1]["turn"]) == state.turn, "after the third election's term report (%d reports)" % reports.size())
	t.equal((state.campaign_meta["epilogue"]["grades"] as Array).size(), reports.size(), "and it grades every term")


func _test_epilogue(t) -> void:
	var state := _state()
	for _i in 3:
		state.election_history.append(ElectionResult.new())
	state.turn = LegacySim.HORIZON_TURN - 1
	t.equal(LegacySim.maybe_epilogue(state).size(), 0, "no epilogue before the third election")
	t.truth(not state.campaign_meta.has("epilogue"), "no epilogue stored before it")
	state.turn = LegacySim.HORIZON_TURN
	t.truth(LegacySim.maybe_epilogue(state).size() > 0, "the epilogue fires in the month of the third election")
	var ep: Dictionary = state.campaign_meta["epilogue"]
	t.truth(String(ep.summary).ends_with("is remembered as \"%s\"." % ep.title), "the epilogue quotes the title with its capitals: %s" % ep.summary)
	var epi: Dictionary = state.campaign_meta["epilogue"]
	t.truth(String(epi["title"]) != "", "epilogue has a title")
	t.equal(LegacySim.maybe_epilogue(state).size(), 0, "epilogue fires only once")
	LegacySim.acknowledge_epilogue(state)
	var back := GameState.from_dict(state.to_dict())
	t.equal(back.campaign_meta["epilogue"]["title"], epi["title"], "epilogue survives save round-trip")
	t.truth(bool(back.campaign_meta.get("epilogue_seen", false)), "acknowledgement survives save round-trip")
	var snap := NativeGameScript._build_snapshot(back)
	t.truth(snap["epilogue"] is Dictionary and bool(snap["epilogue_seen"]), "snapshot exposes epilogue")
	var old := NativeGameScript._build_snapshot(_state())
	t.truth(old["epilogue"] == null and old["latest_term_report"] == null, "fresh/old state snapshots null fields")


func _test_a_snap_election_moves_the_epilogue_later(t) -> void:
	var state := _state()
	state.turn = LegacySim.HORIZON_TURN
	for _i in 2:
		state.election_history.append(ElectionResult.new())
	t.equal(LegacySim.maybe_epilogue(state).size(), 0, "a snap election left the third election still to come at the horizon: no epilogue")
	state.turn = LegacySim.HORIZON_TURN + 7
	state.election_history.append(ElectionResult.new())
	t.truth(LegacySim.maybe_epilogue(state).size() > 0, "it fires once the third election is fought, later than the normal end")
	var early := _state()
	early.turn = LegacySim.HORIZON_TURN - 5
	for _i in 3:
		early.election_history.append(ElectionResult.new())
	t.equal(LegacySim.maybe_epilogue(early).size(), 0, "three elections before the normal end do not end it early")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_grades(t)
	_test_report_roles(t)
	_test_election_appends_report(t)
	_test_epilogue(t)
	_test_a_snap_election_moves_the_epilogue_later(t)
	_test_a_real_campaign_ends_after_its_third_election(t)
	quit(t.finish())
