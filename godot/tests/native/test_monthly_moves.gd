extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


static func _state(role: String = "government") -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	MinistriesSim.ensure_ministries(state)
	state.player.political_capital = 100.0
	return state


func _test_offers_follow_the_worst_problems(t) -> void:
	var state := _state()
	var offered := MonthlyMoves.offered(state)
	t.truth(offered.size() >= 1 and offered.size() <= MonthlyMoves.OFFERED, "one to three moves are offered")
	var signals := MonthlyMoves.all_signals(state)
	var worst_with_move := ""
	var worst := -1.0
	for d in MonthlyMoves.DEFINITIONS:
		if float(signals[d["signal"]]) > worst:
			worst = float(signals[d["signal"]])
			worst_with_move = d["id"]
	t.equal(offered[0]["problem"], MonthlyMoves.definition(worst_with_move)["signal"], "the first offer answers the worst live problem")
	t.truth(offered.all(func(o): return o["currency"] in ["pc", "ministry"]), "each is paid in one currency")


func _test_every_move_works_on_its_problem(t) -> void:
	for d in MonthlyMoves.DEFINITIONS:
		var state := _state()
		if d["id"] == "ministry_review":
			(state.ministries["Interior"] as MinistryState).backlog = 2.0 # it is offered only once a backlog exists
		var before := float(MonthlyMoves.all_signals(state)[d["signal"]])
		var probe: Variant = MonthlyMoves.effect_probe(state, String(d["id"]))
		var r := MonthlyMoves.take(state, String(d["id"]), true)
		t.truth(r.get("ok", false), "%s can be taken (%s)" % [d["id"], r.get("error", "ok")])
		MonthlyMoves.report(state, {"id": String(d["id"]), "gov": state.player.in_government})
		t.truth(MonthlyMoves.effect_probe(state, String(d["id"])) != probe, "%s changes something visible on its problem" % d["id"])
		t.truth(float(MonthlyMoves.all_signals(state)[d["signal"]]) <= before + 1e-9, "%s never worsens its own problem" % d["id"])


func _test_cooldown_and_cost(t) -> void:
	var state := _state()
	var id := String(MonthlyMoves.offered(state)[0]["id"])
	var pc := state.player.political_capital
	t.truth(MonthlyMoves.take(state, id)["ok"], "an offered move is taken")
	var d := MonthlyMoves.definition(id)
	if d["currency"] == "pc":
		t.near(state.player.political_capital, pc - float(d["cost"]), 1e-6, "and charged once")
	var snapshot := state.to_dict()
	t.truth(not MonthlyMoves.take(state, id)["ok"] and state.to_dict() == snapshot, "it is then on cooldown, refused atomically")
	state.turn += int(d["cooldown"])
	t.truth(MonthlyMoves.reason(state, id) == "" or not MonthlyMoves.reason(state, id).contains("again in"), "and returns after its cooldown")
	var before := state.to_dict()
	t.truth(not MonthlyMoves.take(state, "nonsense")["ok"] and state.to_dict() == before, "an unknown move is refused atomically")


func _test_only_takeable_moves_are_offered(t) -> void:
	var state := _state()
	var first := MonthlyMoves.offered(state)
	var taken := String(first[0]["id"])
	MonthlyMoves.take(state, taken)
	var after := MonthlyMoves.offered(state)
	t.truth(not after.any(func(o): return o["id"] == taken), "a move on cooldown leaves the list")
	t.truth(after.size() >= mini(first.size(), MonthlyMoves.OFFERED - 1) and after.all(func(o): return o["eligible"]), "and another problem's move takes its place; every offer can be taken")


func _test_a_tour_has_a_lasting_effect(t) -> void:
	var toured := _state()
	var control := _state()
	MonthlyMoves.take(toured, "regional_tour", true)
	MonthlyMoves.report(toured, {"id": "regional_tour", "gov": true})
	Agenda.cancel(toured, "move_reports")  # the beat would land the tour a second time
	var focused: Array = (toured.campaign_meta.get(RegionsSim.FOCUS_KEY, {}) as Dictionary).keys()
	t.equal(focused.size(), 1, "the tour puts one region in focus")
	var region_id := String(focused[0])
	for m in 6:
		NativeGameScript.next_month(toured)
		NativeGameScript.next_month(control)
	var u_toured: float = (toured.regions[region_id] as RegionState).unemployment
	var u_control: float = (control.regions[region_id] as RegionState).unemployment
	t.truth(u_toured < u_control - 0.002, "six months on, the toured region's unemployment is still lower (%.4f vs %.4f)" % [u_toured, u_control])
	toured.turn += MonthlyMoves.FOCUS_MONTHS
	t.equal(RegionsSim.focus(toured, region_id)["jobs"], 0.0, "the focus lapses after a year")


func _test_focus_dimensions_coexist_and_cap(t) -> void:
	var state := _state()
	var id := String(state.regions.keys()[0])
	for i in 5:
		RegionsSim.add_focus(state, id, "jobs", MonthlyMoves.FOCUS_JOBS, MonthlyMoves.FOCUS_JOBS_CAP, MonthlyMoves.FOCUS_MONTHS)
	RegionsSim.add_focus(state, id, "reach", MonthlyMoves.FOCUS_REACH, MonthlyMoves.FOCUS_REACH_CAP, MonthlyMoves.FOCUS_MONTHS)
	var f := RegionsSim.focus(state, id)
	t.near(float(f["jobs"]), MonthlyMoves.FOCUS_JOBS_CAP, 1e-9, "repeated tours deepen the focus only to its cap")
	t.near(float(f["reach"]), MonthlyMoves.FOCUS_REACH, 1e-9, "and a prefects' focus on the same region keeps the jobs focus")
	t.equal(GameState.from_dict(state.to_dict()).campaign_meta[RegionsSim.FOCUS_KEY], state.campaign_meta[RegionsSim.FOCUS_KEY], "focus survives a save")


func _test_opposition_campaigns_instead(t) -> void:
	var state := _state("opposition")
	var offered := MonthlyMoves.offered(state)
	t.truth(offered.size() >= 1 and offered.all(func(o): return String(o["label"]).begins_with("Campaign")), "in opposition the same problems offer campaigning moves")
	var cred := state.opposition.credibility
	t.truth(MonthlyMoves.take(state, String(offered[0]["id"]))["ok"], "and one can be taken")
	MonthlyMoves.report(state, {"id": String(offered[0]["id"]), "gov": false})
	t.truth(state.opposition.credibility > cred, "it builds the opposition's credibility")


func _test_public_api_and_snapshot(t) -> void:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	var offered: Array = game.snapshot()["this_month"]
	t.truth(not offered.is_empty(), "the snapshot lists this month's moves")
	var r: Dictionary = game.take_monthly_move(String(offered[0]["id"]))
	t.truth(r.get("ok", false) and (r["snapshot"]["reactions"] as Array).size() >= 1, "taking one draws a reaction")
	game.free()


func _test_empty_reason(t) -> void:
	var state := _state()
	t.equal(MonthlyMoves.empty_reason(state), "", "no reason while moves are on offer")
	state.player.political_capital = 0.0
	for d in MonthlyMoves.DEFINITIONS:
		if d["currency"] == "ministry":
			MonthlyMoves.take(state, String(d["id"]), true)
	state.player.political_capital = 0.0
	t.truth(MonthlyMoves.offered(state).is_empty(), "spent capital and resting ministry moves leave nothing")
	var why: String = MonthlyMoves.empty_reason(state)
	t.truth(why.begins_with("No capital left") and why.length() <= 40, "and the reason says so in 40 characters (%s)" % why)


func _test_a_move_reports_back_days_later(t) -> void:
	var state := _state()
	var id := String(MonthlyMoves.offered(state)[0]["id"])
	var probe: Variant = MonthlyMoves.effect_probe(state, id)
	var pc := state.player.political_capital
	var r := MonthlyMoves.take(state, id)
	t.truth(r.get("ok", false), "the move is taken")
	t.truth(state.player.political_capital <= pc, "its cost is paid at once")
	t.equal(MonthlyMoves.effect_probe(state, id), probe, "its effect has not landed yet")
	var taken: Array = state.campaign_meta["moves_taken"]
	var due := int(taken[0]["report_day_index"])
	t.truth(due - state.day_index >= 3 and due - state.day_index <= 7, "it reports in 3-7 days")
	t.equal(taken[0]["result"], "", "with no result yet")
	while state.day_index < due:
		Calendar.advance_day(state)
		NativeGameScript.run_beats(state)
	t.truth(MonthlyMoves.effect_probe(state, id) != probe, "the effect lands on the report day")
	t.truth(String(state.campaign_meta["moves_taken"][0]["result"]) != "", "and the row records what came of it")


func _test_a_report_after_a_change_of_office_is_overtaken(t) -> void:
	var state := _state()
	var id := String(MonthlyMoves.offered(state)[0]["id"])
	var probe: Variant = MonthlyMoves.effect_probe(state, id)
	t.truth(MonthlyMoves.take(state, id).get("ok", false), "the move is taken in government")
	state.player.in_government = false
	var line := MonthlyMoves.report(state, {"id": id, "gov": true})
	t.truth(line.ends_with(": overtaken by events."), "a report after losing office is overtaken (%s)" % line)
	t.equal(MonthlyMoves.effect_probe(state, id), probe, "and applies nothing")
	t.equal(String(state.campaign_meta["moves_taken"][0]["result"]), "overtaken by events", "the row says so")
	var kept := _state()
	var line2 := MonthlyMoves.report(kept, {"id": id, "gov": true})
	t.truth(not line2.ends_with("overtaken by events."), "still in office, it lands (%s)" % line2)


func _test_results_fit_the_card(t) -> void:
	var state := _state()
	for m in state.ministries.values():
		(m as MinistryState).backlog = 0.0
	(state.ministries["Foreign Affairs"] as MinistryState).backlog = 5.0
	t.truth(MonthlyMoves.report(state, {"id": "ministry_review", "gov": true}).contains("…"),
		"backlog cut in Foreign Affairs (30) is elided")
	for id in ["regional_tour", "prefects_conference", "ministry_review"]:
		var line := MonthlyMoves.report(state, {"id": id, "gov": true})
		var result := line.substr(line.find(": ") + 2).trim_suffix(".")
		t.truth(result.length() <= MonthlyMoves.MAX_RESULT, "%s result fits 28 (%s)" % [id, result])


func _test_a_late_move_keeps_its_row_through_the_close(t) -> void:
	var state := _state()
	var id := String(MonthlyMoves.offered(state)[0]["id"])
	t.truth(MonthlyMoves.take(state, id).get("ok", false), "the move is taken")
	Agenda.reset_month(state)
	var taken: Array = state.campaign_meta["moves_taken"]
	t.equal(taken.size(), 1, "a row still waiting for its report survives the close")
	MonthlyMoves.report(state, {"id": id, "gov": true})
	t.truth(String(state.campaign_meta["moves_taken"][0]["result"]) != "", "and gets its result when the report comes")
	Agenda.reset_month(state)
	t.equal((state.campaign_meta["moves_taken"] as Array).size(), 0, "a row that has reported is cleared at the next close")


func _test_a_taken_move_keeps_its_sides_label(t) -> void:
	for role in ["government", "opposition"]:
		var state := _state(role)
		var offered := MonthlyMoves.offered(state)
		if offered.is_empty():
			t.truth(false, "%s: a move is on offer" % role)
			continue
		var shown := String(offered[0]["label"])
		t.equal(shown.begins_with("Campaign: "), role == "opposition", "%s: the offer reads as its side" % role)
		MonthlyMoves.take(state, String(offered[0]["id"]))
		var row: Dictionary = (state.campaign_meta["moves_taken"] as Array)[-1]
		t.equal(String(row["label"]), shown, "%s: the taken row keeps the offered label" % role)
		var beat: Array = Agenda._beats(state).filter(func(b): return b["kind"] == "move_reports")
		t.equal(String(beat[-1]["data"]["label"]), "%s reports" % shown, "%s: and so does its report beat" % role)


## Hovering a move shows what it will change.
func _test_moves_preview_their_effects(t) -> void:
	var gov := _state("government")
	for d in MonthlyMoves.DEFINITIONS:
		var rows := MonthlyMoves.preview(gov, String(d["id"]))
		t.truth(not rows.is_empty() and rows.all(func(r: Dictionary) -> bool: return int(r["tone"]) == 1),
			"%s previews its effects, all in the player's favour" % d["id"])
	var mods := gov.modifiers.size()
	MonthlyMoves._apply(gov, "spending_review")
	var m: Modifier = gov.modifiers[mods]
	t.equal(MonthlyMoves.preview(gov, "spending_review")[0]["text"],
		"Spending %+.0f M for %d months" % [m.magnitude, m.ramp_duration + m.hold_duration + m.decay_duration],
		"the spending row matches the modifier the move attaches")
	var opp := _state("opposition")
	t.equal(MonthlyMoves.preview(opp, "hardship_visit"), [{"text": "Campaign credibility %+.0f" % (MonthlyMoves.OPPOSITION_CREDIBILITY * 100.0), "tone": 1}],
		"in opposition a move previews the campaign credibility it earns")
	for row in MonthlyMoves.offered(gov):
		t.equal(row["effects_preview"], MonthlyMoves.preview(gov, String(row["id"])), "the offered %s row carries its preview" % row["id"])
func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_offers_follow_the_worst_problems(t)
	_test_every_move_works_on_its_problem(t)
	_test_cooldown_and_cost(t)
	_test_a_taken_move_keeps_its_sides_label(t)
	_test_moves_preview_their_effects(t)
	_test_only_takeable_moves_are_offered(t)
	_test_a_tour_has_a_lasting_effect(t)
	_test_focus_dimensions_coexist_and_cap(t)
	_test_opposition_campaigns_instead(t)
	_test_public_api_and_snapshot(t)
	_test_a_move_reports_back_days_later(t)
	_test_empty_reason(t)
	_test_a_report_after_a_change_of_office_is_overtaken(t)
	_test_results_fit_the_card(t)
	_test_a_late_move_keeps_its_row_through_the_close(t)
	quit(t.finish())
