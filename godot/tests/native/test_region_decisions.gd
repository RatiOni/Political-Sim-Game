extends SceneTree

## The two regional decisions (owner brief, 10 Nov 2026), both branches each:
## the spring flood in Lower Kesla (freight embankment or village dykes, with
## or without resettlement) and the nearly worked-out pit at Haldovo (a winter
## of wages, a closure with a scheme, or no scheme). Every figure compared is
## read from RegionDecisions or from the simulation that computes it.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const RD = preload("res://scripts/native/sim/region_decisions.gd")
const FLOOD := "kesla_spring_flood"
const PIT := "haldovo_pit_failing"
const SEED := 515151


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_when_they_arrive(t)
	_test_flood_branches(t)
	_test_flood_works_fall_short(t)
	_test_resettlement(t)
	_test_winter_and_its_return(t)
	_test_closure_kept_and_broken(t)
	_test_events_are_playable(t)
	quit(t.finish())


static func _state() -> GameState:
	var s: GameState = Fixtures._state("government", SEED)
	HouseholdsSim.ensure_households(s)
	return s


## Lands the situation the way a drawn beat does, then answers it.
static func _decide(state: GameState, event_id: String, option_id: String) -> Dictionary:
	var arrived := EventsSim.arrive_beat(state, {"event_id": event_id, "target_country_id": "", "follows_on": false})
	if String(arrived["line"]) == "":
		return {"ok": false, "error": "did not land"}
	return EventActions.resolve(state, event_id, option_id)


static func _months(state: GameState, n: int) -> void:
	for i in n:
		NativeGameScript.next_month(state)


static func _h(state: GameState, region: String, group: String) -> HouseholdGroupState:
	return state.households["%s:%s" % [region, group]]


static func _row(state: GameState, prefix: String) -> Dictionary:
	for r in state.trail.records:
		if String(r.source_id).begins_with(prefix):
			return r
	return {}


func _test_when_they_arrive(t) -> void:
	var s := _state()
	s.month = 4
	t.truth(RD.condition_met(s, "kesla_spring_rising"), "the Kesla rises in spring")
	s.month = 7
	t.truth(not RD.condition_met(s, "kesla_spring_rising"), "and not in summer")
	s.month = 10
	s.turn = RD.PIT_EARLIEST_TURN
	t.truth(RD.condition_met(s, "haldovo_seams_failing"), "the pit question comes in autumn")
	s.turn = RD.PIT_EARLIEST_TURN - 1
	t.truth(not RD.condition_met(s, "haldovo_seams_failing"), "but not in a campaign's first months")
	s.turn = RD.PIT_EARLIEST_TURN
	s.campaign_meta[RD.PIT_KEY] = {"winters": 1}
	t.truth(not RD.condition_met(s, "haldovo_seams_failing"), "after a winter it returns only as the follow-up, never redrawn")
	s.campaign_meta.erase(RD.PIT_KEY)
	s.regions["mining_basin"].control = "separatist"
	t.truth(not RD.condition_met(s, "haldovo_seams_failing") and RD.subject(s, PIT).is_empty(), "no decision for a region the state does not govern")
	var opposition: GameState = Fixtures._state("opposition", SEED)
	opposition.month = 4
	t.truth(not RD.condition_met(opposition, "kesla_spring_rising"), "and none for the opposition")
	var fresh := _state()
	var arrived := EventsSim.arrive_beat(fresh, {"event_id": FLOOD, "target_country_id": "", "follows_on": false})
	t.truth(String(arrived["line"]).contains("Brodets"), "the flood lands naming Brodets: %s" % arrived["line"])
	var alert: Array = Alerts.rows(fresh).filter(func(r: Dictionary) -> bool: return String(r.event_id) == FLOOD)
	t.truth(not alert.is_empty() and String(alert[0].region_id) == "lower_kesla", "and its desk row opens Lower Kesla on the map")


func _test_flood_branches(t) -> void:
	var calm := _state()
	var freight := _state()
	var villages := _state()
	var q := RD.works_quality(freight)
	var reach: float = freight.regions["lower_kesla"].state_reach
	t.truth(_decide(freight, FLOOD, "freight_first").get("ok", false), "the crews can hold the embankment")
	t.truth(_decide(villages, FLOOD, "villages_first").get("ok", false), "or the villages")
	t.near(RD.unemployment_shift(freight, "lower_kesla"), RD.FREIGHT_JOBS * (1.0 - q), 1e-12, "freight first: only the unheld part of the line costs jobs")
	t.near(RD.unemployment_shift(villages, "lower_kesla"), RD.FREIGHT_JOBS, 1e-12, "villages first: the line is cut")
	t.near(RD.unemployment_shift(villages, "kelvet"), RD.PORT_JOBS, 1e-12, "and Tavri's port loses cargo")
	t.near(RD.household_shift(freight, "lower_kesla", "rural_households", "service"), -RD.VILLAGE_SERVICE, 1e-12, "freight first: the villages flood")
	t.near(RD.household_shift(villages, "lower_kesla", "rural_households", "service"), -RD.VILLAGE_SERVICE * (1.0 - q), 1e-12, "villages first: only what the dykes fail to hold")
	t.near(reach - freight.regions["lower_kesla"].state_reach, RD.FREIGHT_REACH * (1.0 - q), 1e-12, "the roads into Brodets stay mostly open")
	t.near(reach - villages.regions["lower_kesla"].state_reach, RD.FREIGHT_REACH, 1e-12, "or go under")
	t.equal([RD.map_state(freight, "lower_kesla"), RD.map_state(villages, "lower_kesla"), RD.map_state(calm, "lower_kesla")],
		[{"flood": "villages_flooded"}, {"flood": "line_cut"}, {}], "the map can show which bank went under")
	_months(calm, 2)
	_months(freight, 2)
	_months(villages, 2)
	var rural := func(s: GameState) -> HouseholdGroupState: return _h(s, "lower_kesla", "rural_households")
	t.truth(rural.call(freight).service_access < rural.call(villages).service_access - 0.01, "two months on, flooded villages have lost services (%.3f vs %.3f)" % [rural.call(freight).service_access, rural.call(villages).service_access])
	t.truth(rural.call(freight).hardship > rural.call(calm).hardship + 0.005, "and their hardship has risen against a dry spring")
	t.truth(villages.regions["lower_kesla"].unemployment > freight.regions["lower_kesla"].unemployment + 0.002, "while a cut line costs Lower Kesla jobs (%.4f vs %.4f)" % [villages.regions["lower_kesla"].unemployment, freight.regions["lower_kesla"].unemployment])
	t.truth(villages.regions["kelvet"].unemployment > freight.regions["kelvet"].unemployment, "and Kelvet some")
	# Who experienced it: the dossier and the trail.
	var row := _row(freight, "kesla_flood:")
	t.truth(not row.is_empty() and String(row.kind) == "promise", "the choice is on the player's trail")
	t.truth(row.claim.who.any(func(w: Dictionary) -> bool: return String(w.id) == "rural_households" and String(w.side) == "loses"), "naming the rural families as the losers")
	var lines := RegionHistory.lines(NativeGameScript._build_snapshot(freight), _snap_region(freight, "lower_kesla"))
	t.truth(lines.any(func(l: String) -> bool: return l.contains("rail embankment")), "Lower Kesla's dossier says what was held: %s" % [lines])
	var kelvet_lines := RegionHistory.lines(NativeGameScript._build_snapshot(freight), _snap_region(freight, "kelvet"))
	t.truth(kelvet_lines.any(func(l: String) -> bool: return l.contains("embankment")), "and so does Kelvet's, whose port it served")
	_months(freight, RD.FLOOD_MONTHS - 2)
	row = _row(freight, "kesla_flood:")
	t.equal(String(row.status), Trail.verdict_for(q), "judged at the end of the season on how much held (%.2f)" % q)
	_months(freight, 1)
	t.near(RD.household_shift(freight, "lower_kesla", "rural_households", "service"), 0.0, 1e-12, "and after the season the villages' loss is over")


func _test_flood_works_fall_short(t) -> void:
	# A strong Interior: an able, loyal minister and a ministry delivering in full.
	var good := _state()
	for m in good.ministers:
		if m.portfolio == RD.WORKS_PORTFOLIO:
			m.competence = 1.0
			m.loyalty = 1.0
			m.trait_id = ""
	MinistriesSim.ensure_ministries(good)
	good.ministries[RD.WORKS_PORTFOLIO].delivery = 1.0
	# A gutted one: no minister and an overloaded ministry.
	var weak := _state()
	weak.ministers = weak.ministers.filter(func(m) -> bool: return m.portfolio != RD.WORKS_PORTFOLIO)
	MinistriesSim.ensure_ministries(weak)
	weak.ministries[RD.WORKS_PORTFOLIO].delivery = 0.2
	var q_good := RD.works_quality(good)
	var q_weak := RD.works_quality(weak)
	t.truth(q_good >= Trail.KEPT_AT and q_weak < Trail.KEPT_AT, "a strong Interior holds most of the bank, a gutted one far less (%.2f vs %.2f)" % [q_good, q_weak])
	_decide(good, FLOOD, "villages_first")
	_decide(weak, FLOOD, "villages_first")
	t.truth(RD.household_shift(weak, "lower_kesla", "rural_households", "service") < RD.household_shift(good, "lower_kesla", "rural_households", "service"),
		"so the villages they chose to defend still take more water")
	_months(good, RD.FLOOD_MONTHS)
	_months(weak, RD.FLOOD_MONTHS)
	t.equal(String(_row(good, "kesla_flood:").status), Trail.verdict_for(q_good), "a good season is judged %s" % Trail.verdict_for(q_good))
	t.equal(String(_row(weak, "kesla_flood:").status), Trail.verdict_for(q_weak), "a weak one %s" % Trail.verdict_for(q_weak))
	t.truth(String(_row(good, "kesla_flood:").status) == "kept" and String(_row(weak, "kesla_flood:").status) != "kept", "so the same choice can be kept or fall short")
	t.truth(String(_row(weak, "kesla_flood:").report).contains("%"), "and the report says how much held: %s" % _row(weak, "kesla_flood:").report)


func _test_resettlement(t) -> void:
	var dykes := _state()
	var moved := _state()
	var pc := moved.player.political_capital
	var cost := float(EventsSim.option_by_id(EventsSim.event_by_id(FLOOD), "resettle")["pc_cost"])
	_decide(dykes, FLOOD, "villages_first")
	t.truth(_decide(moved, FLOOD, "resettle").get("ok", false), "the government can pay to move the lowest farms")
	t.near(pc - moved.player.political_capital, cost, 1e-9, "for the political capital it costs")
	var booked: Array = moved.modifiers.filter(func(m: Modifier) -> bool: return m.source_id.begins_with("kesla_flood:"))
	t.truth(booked.size() == 1 and is_equal_approx(booked[0].magnitude, RD.RESETTLE_MONTHLY * 12.0) and booked[0].hold_duration == RD.RESETTLE_PAY_MONTHS,
		"and the payments are booked as spending")
	t.truth(dykes.modifiers.all(func(m: Modifier) -> bool: return not m.source_id.begins_with("kesla_flood:")), "defending the dykes alone books none")
	_months(dykes, 3)
	_months(moved, 3)
	t.truth(_h(moved, "lower_kesla", "rural_households").hardship < _h(dykes, "lower_kesla", "rural_households").hardship - 0.003,
		"the moved families are better off (%.3f vs %.3f)" % [_h(moved, "lower_kesla", "rural_households").hardship, _h(dykes, "lower_kesla", "rural_households").hardship])
	t.truth(_h(moved, "lower_kesla", "rural_households").service_access > _h(dykes, "lower_kesla", "rural_households").service_access, "with better services")
	t.truth(moved.country.economy.budget.expenditure > dykes.country.economy.budget.expenditure, "and the budget pays for it")


func _test_winter_and_its_return(t) -> void:
	var paid := _state()
	var shut := _state()
	paid.month = 10
	t.truth(_decide(paid, PIT, "keep_working").get("ok", false), "the pit can be paid through the winter")
	_decide(shut, PIT, "let_close")
	t.truth(paid.modifiers.any(func(m: Modifier) -> bool: return m.source_id.begins_with("haldovo_winter:") and is_equal_approx(m.magnitude, RD.WINTER_MONTHLY * 12.0) and m.hold_duration == RD.WINTER_MONTHS),
		"its wages are booked as spending for the winter")
	t.truth(Agenda.has_kind(paid, "follow_up", "event_id", PIT), "and the question is booked to come back")
	t.near(RD.unemployment_shift(paid, "mining_basin"), 0.0, 1e-12, "a working pit costs no jobs this winter")
	t.near(RD.unemployment_shift(shut, "mining_basin"), RD.CLOSURE_JOBS, 1e-12, "a closed one does")
	t.equal([RD.map_state(paid, "mining_basin"), RD.map_state(shut, "mining_basin"), RD.map_state(_state(), "mining_basin")],
		[{"pit": "paid_winter"}, {"pit": "closed"}, {}], "and whether the pit head is paid, shut or not yet in question")
	_months(paid, 3)
	_months(shut, 3)
	var miners := func(s: GameState) -> HouseholdGroupState: return _h(s, "mining_basin", "urban_workers")
	t.truth(miners.call(paid).hardship < miners.call(shut).hardship - 0.01, "the miners are far better off paid than laid off (%.3f vs %.3f)" % [miners.call(paid).hardship, miners.call(shut).hardship])
	t.truth(paid.regions["mining_basin"].unemployment < shut.regions["mining_basin"].unemployment, "and the Basin has fewer jobless")
	t.equal(shut.households["mining_basin:salaried_middle"].hardship > paid.households["mining_basin:salaried_middle"].hardship, true, "the town hall feels a closure, not a paid winter")
	t.truth(_row(shut, "haldovo_").is_empty(), "letting it close promises nothing, so the trail holds nothing")
	var log_lines := RD.log_for(shut, "mining_basin")
	t.truth(log_lines.size() == 1 and String(log_lines[0].text).contains("no scheme"), "but the dossier says what happened")
	_months(paid, RD.WINTER_MONTHS - 3)
	t.equal(String(_row(paid, "haldovo_winter:").status), "kept", "the winter's wages were paid: kept")
	_months(paid, 12 - RD.WINTER_MONTHS + 2)
	var asked := paid.event_history.filter(func(e: Dictionary) -> bool: return String(e.event_id) == PIT).size() \
		+ paid.pending_situations.filter(func(s) -> bool: return s.event_id == PIT).size()
	t.truth(asked >= 2, "a year later the pit question is back (%d times)" % asked)


func _test_closure_kept_and_broken(t) -> void:
	var kept := _state()
	var cut := _state()
	var none := _state()
	for line in [RD.PENSION_LINE, RD.RETRAIN_LINE]:
		BudgetActions.set_target(cut, line, float(cut.active_budget.targets[line]) * 0.4)
	_decide(kept, PIT, "managed_closure")
	_decide(cut, PIT, "managed_closure")
	_decide(none, PIT, "let_close")
	t.truth(kept.modifiers.any(func(m: Modifier) -> bool: return m.source_id.begins_with("haldovo_closure:") and m.hold_duration == RD.OBLIGATION_MONTHS),
		"the scheme is booked for its two years")
	t.equal(String(kept.campaign_meta[RD.PIT_KEY]["status"]), "closed", "and the pit is shut")
	t.truth(not RD.condition_met(kept, "haldovo_seams_failing"), "so the question never returns")
	_months(kept, 6)
	_months(cut, 6)
	_months(none, 6)
	var p_kept := float(_row(kept, "haldovo_closure:").reading.pensions)
	var p_cut := float(_row(cut, "haldovo_closure:").reading.pensions)
	t.truth(p_cut < p_kept - 0.1, "cutting the pensions line cuts the early pensions paid (%.2f vs %.2f)" % [p_cut, p_kept])
	var pensioners := func(s: GameState) -> float: return _h(s, "mining_basin", "pensioners").hardship
	var miners := func(s: GameState) -> float: return _h(s, "mining_basin", "urban_workers").hardship
	var town := func(s: GameState) -> float: return _h(s, "mining_basin", "salaried_middle").hardship
	t.truth(pensioners.call(kept) < pensioners.call(cut), "pensioners are better off with the fund paid (%.3f vs %.3f)" % [pensioners.call(kept), pensioners.call(cut)])
	t.truth(pensioners.call(kept) < pensioners.call(none), "and than with no scheme at all")
	t.truth(miners.call(kept) < miners.call(none), "retrained miners are better off than laid-off ones (%.3f vs %.3f)" % [miners.call(kept), miners.call(none)])
	t.truth(kept.regions["mining_basin"].unemployment < none.regions["mining_basin"].unemployment, "and fewer are jobless")
	t.truth(absf(town.call(kept) - town.call(none)) < 0.01, "the town hall loses the pit's taxes either way (%.3f vs %.3f)" % [town.call(kept), town.call(none)])
	_months(kept, RD.OBLIGATION_MONTHS - 6)
	_months(cut, RD.OBLIGATION_MONTHS - 6)
	var share_kept := float(_row(kept, "haldovo_closure:").reading.share)
	var share_cut := float(_row(cut, "haldovo_closure:").reading.share)
	t.equal(String(_row(kept, "haldovo_closure:").status), Trail.verdict_for(share_kept), "after two years a funded scheme is judged on what it paid: %s (%.2f)" % [Trail.verdict_for(share_kept), share_kept])
	t.equal(String(_row(cut, "haldovo_closure:").status), Trail.verdict_for(share_cut), "an unfunded one too: %s (%.2f)" % [Trail.verdict_for(share_cut), share_cut])
	t.truth(Trail.verdict_for(share_kept) != Trail.verdict_for(share_cut), "and the two verdicts differ")
	t.truth(String(_row(cut, "haldovo_closure:").report).contains("Pensions were paid at"), "the report says what reached people")
	t.near(RD.unemployment_shift(kept, "mining_basin"), 0.0, 1e-12, "the closure's effects end with the scheme")


func _test_events_are_playable(t) -> void:
	for id in RD.EVENTS:
		var event := EventsSim.event_by_id(id)
		t.truth(EventsSim.is_playable(event), "%s is playable" % id)
		t.truth(String(event.get("condition", "")) in RD.CONDITIONS, "%s arrives only on its own condition" % id)
		t.truth(int(event.get("cooldown", 0)) >= EventsSim.ARC_COOLDOWN_BELOW or bool(event.get("once", false)), "%s is rare, never monthly" % id)
		for o in event["options"]:
			var rows := RD.preview_rows(_state(), String(o["on_apply"]), RD.subject(_state(), id))
			t.truth(not rows.is_empty(), "%s / %s says what it will do" % [id, o["id"]])


static func _snap_region(state: GameState, id: String) -> Dictionary:
	for r in NativeGameScript._build_snapshot(state)["regions"]:
		if String(r["id"]) == id:
			return r
	return {}
