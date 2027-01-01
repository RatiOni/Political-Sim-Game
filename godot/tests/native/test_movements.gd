extends SceneTree

## L7 Movements, both branches of every rule. Figures are read from
## MovementsSim's constants and the sim, never restated. Hardship is held by
## hand and MovementsSim.monthly is called alone, so the household simulation
## cannot move the figure under the rule being tested.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const M = preload("res://scripts/native/sim/movements_sim.gd")
const SEED := 515151
const KEY := "zavost:urban_workers"


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_forms_from_sustained_hardship(t)
	_test_no_roll(t)
	_test_cap_strongest_first(t)
	_test_cooldown(t)
	_test_demand_choice(t)
	_test_meet(t)
	_test_meet_then_reversed(t)
	_test_refuse(t)
	_test_ignore(t)
	_test_support_only_for_lines(t)
	_test_line_reads_eased_share(t)
	_test_fade(t)
	_test_opposition(t)
	_test_champion_option_gated(t)
	_test_ai_line_floor(t)
	_test_save(t)
	_test_events_playable(t)
	_test_a_name_written_for_a_group_wins(t)
	_test_a_written_line_wins_and_english_stands_behind_it(t)
	_test_the_catalogue_holds_only_what_the_code_reads(t)
	_test_the_player_reads_these_lines(t)
	_test_one_movement_a_region(t)
	_test_a_line_demand_is_met_by_a_real_edit(t)
	_test_leaving_office(t)
	_test_taking_office(t)
	_test_one_government_to_another(t)
	_test_a_won_cause_frees_the_slot(t)
	_test_a_card_dies_with_its_movement(t)
	_test_the_ai_bill_is_announced(t)
	_test_the_head_count_is_in_people(t)
	quit(t.finish())


## A card's head count is the movement's size in people; region populations
## are kept in thousands.
func _test_the_head_count_is_in_people(t) -> void:
	var s := _live_formed()
	var m := _formed(s)
	var row: Dictionary = M.read_model(s, String(m.region_id))[0]
	var people := float(m.size) * float(s.country.population)
	t.truth(people >= 10000.0, "the case is a crowd, not a rounding (%.0f people)" % people)
	t.truth(absf(float(row.headcount) - people) <= maxf(1000.0, people * 0.02),
		"the head count is its size in people (%d against %.0f)" % [row.headcount, people])


static func _state(role := "government", seed := SEED) -> GameState:
	var s: GameState = Fixtures._state(role, seed)
	HouseholdsSim.ensure_households(s)
	s.turn = M.NO_MOVEMENT_BEFORE_TURN
	for h: HouseholdGroupState in s.households.values():
		h.hardship = 0.0
	return s


## One close of the movement pass with every held key at `value`.
static func _month(s: GameState, keys: Array, value: float) -> void:
	for k in keys:
		(s.households[k] as HouseholdGroupState).hardship = value
	s.turn += 1
	M.monthly(s)


static func _hold(s: GameState, keys: Array, value: float, months: int) -> void:
	for i in months:
		_month(s, keys, value)


static func _formed(s: GameState) -> Dictionary:
	var live := M.live(s)
	return {} if live.is_empty() else live[0]


static func _strain(s: GameState, m: Dictionary, part: String) -> float:
	for r: Dictionary in s.campaign_meta.get(RegionDecisions.STRAIN_KEY, []):
		if String(r.get("id", "")) == M._strain_id(m, part) and int(r.until_turn) >= s.turn:
			return float(r.amount)
	return 0.0


static func _live_formed(demand_kind := "") -> GameState:
	var s := _state()
	if demand_kind == "line":
		s.enacted_laws.append(LawActions.catalog_law("minimum_wage_act"))
		s.regional_programs.append(_programme("industrial_recovery", "zavost"))
	elif demand_kind == "programme":
		s.enacted_laws.append(LawActions.catalog_law("minimum_wage_act"))
	_hold(s, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)
	return s


static func _programme(id: String, region: String) -> RegionState.RegionalProgram:
	var p := RegionState.RegionalProgram.new()
	p.id = "%s:%s:0" % [id, region]
	p.program_id = id
	p.region_id = region
	p.duration = 12
	return p


func _test_forms_from_sustained_hardship(t) -> void:
	var s := _state()
	_hold(s, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS - 1)
	t.truth(M.live(s).is_empty(), "held at the threshold one month short: no movement")
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(M.live(s).size(), 1, "one more month: one forms")
	t.equal(String(_formed(s).key), KEY, "for the group that was held")
	var dip := _state()
	_hold(dip, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS - 1)
	_month(dip, [KEY], M.FORM_HARDSHIP - M.HYSTERESIS - 0.01)
	t.equal(int(M.data(dip).months_over[KEY]), 0, "a dip below the band resets the count")
	var inside := _state()
	_hold(inside, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS - 1)
	_month(inside, [KEY], M.FORM_HARDSHIP - M.HYSTERESIS * 0.5)
	t.equal(int(M.data(inside).months_over[KEY]), M.FORM_MONTHS - 1, "a dip inside the band keeps it")
	var early := _state()
	early.turn = 0
	_hold(early, [KEY], M.FORM_HARDSHIP, M.NO_MOVEMENT_BEFORE_TURN - 1)
	t.truth(M.live(early).is_empty(), "none in a campaign's first months")
	var sep := _state()
	sep.regions["zavost"].control = "separatist"
	_hold(sep, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)
	t.truth(M.live(sep).is_empty(), "none in a separatist region")


func _test_no_roll(t) -> void:
	var a := _state("government", 11)
	var b := _state("government", 99)
	_hold(a, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)
	_hold(b, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)
	t.equal([_formed(a).key, _formed(a).demand], [_formed(b).key, _formed(b).demand], "two seeds, same state: the same movement and demand")


func _test_cap_strongest_first(t) -> void:
	var s := _state()
	var keys := ["zavost:urban_workers", "vashtera:urban_workers", "kelvet:pensioners"]
	_hold(s, keys, M.FORM_HARDSHIP, M.FORM_MONTHS)
	t.equal(M.live_count(s), M.MAX_LIVE, "MAX_LIVE + 1 ready: only MAX_LIVE form")
	var weights := keys.map(func(k: String) -> float:
		var h: HouseholdGroupState = s.households[k]
		return RegionsSim.population_weight(s, h.region_id) * h.population_share)
	var order := range(keys.size())
	order.sort_custom(func(x: int, y: int) -> bool: return weights[x] > weights[y])
	var formed := M.live(s).map(func(m: Dictionary) -> String: return String(m.key))
	t.truth(not keys[order[-1]] in formed and keys[order[0]] in formed, "the strongest form, the weakest waits")
	t.truth(int(M.data(s).months_over[keys[order[-1]]]) >= M.FORM_MONTHS, "and its count keeps running")


func _test_cooldown(t) -> void:
	var s := _live_formed()
	var m := _formed(s)
	M._end(s, M.data(s), m, "abandoned", "")
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.truth(M.live(s).is_empty(), "inside the cooldown the same key does not form again")
	s.turn = int(m.formed_turn) + M.KEY_COOLDOWN_MONTHS - 1
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(M.live(s).size(), 1, "once it has passed, it can")


func _test_demand_choice(t) -> void:
	var s := _state()
	t.equal(M.pick_demand(s, "zavost", "urban_workers").kind, "bill", "the first available row is chosen")
	s.enacted_laws.append(LawActions.catalog_law("minimum_wage_act"))
	t.equal(M.pick_demand(s, "zavost", "urban_workers").kind, "programme", "bill in force: the next row")
	s.regional_programs.append(_programme("security_stabilisation", "zavost"))
	t.equal(M.pick_demand(s, "zavost", "urban_workers").kind, "line", "region already has a programme: the next")
	var done := _state()
	done.enacted_laws.append(LawActions.catalog_law("minimum_wage_act"))
	done.regions["zavost"].programmes_done.append({"program_id": "industrial_recovery", "month": done.turn})
	t.equal(M.pick_demand(done, "zavost", "urban_workers").kind, "line", "a programme the region has finished is not asked for again")
	var budget := BudgetSim.ensure_budget_state(s)
	for id in budget.targets:
		budget.locks[id] = true
	t.truth(M.pick_demand(s, "zavost", "urban_workers").is_empty(), "nothing available: no demand")
	_hold(s, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)
	t.truth(M.live(s).is_empty() and int(M.data(s).months_over[KEY]) >= M.FORM_MONTHS, "so no movement; the count stays high")
	budget.locks = {}
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(M.live(s).size(), 1, "it forms the month something is available")


func _test_meet(t) -> void:
	var s := _live_formed()
	var m := _formed(s)
	t.truth(_strain(s, m, "live") > 0.0, "live and unanswered: a pressure strain")
	t.equal(Trail.find_open(s, "movement", String(m.id)).size() > 0, true, "and a trail record")
	s.enacted_laws.append(LawActions.catalog_law(String(m.demand.id)))
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(String(m.status), "met", "the demand delivered: met")
	t.equal(_strain(s, m, "live"), 0.0, "the live strain is gone")
	t.near(_strain(s, m, "met:urban_workers"), -M.MET_HARDSHIP, 1e-9, "group hardship relief")
	s.turn = int(m.met_turn) + M.REVERSAL_MONTHS - 1
	_month(s, [KEY], M.FORM_HARDSHIP)
	Trail.monthly(s)
	t.equal(String(_settled(s, m).get("verdict", "")), "kept", "held through the reversal window: kept")


func _test_meet_then_reversed(t) -> void:
	var s := _live_formed()
	var m := _formed(s)
	s.enacted_laws.append(LawActions.catalog_law(String(m.demand.id)))
	_month(s, [KEY], M.FORM_HARDSHIP)
	s.enacted_laws.pop_back()
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(String(_settled(s, m).get("verdict", "")), "broken", "met then repealed within the window: broken")


static func _settled(s: GameState, m: Dictionary) -> Dictionary:
	for r in s.trail.records:
		if String(r.kind) == "movement" and String(r.source_id) == String(m.id) and int(r.settled_turn) >= 0:
			return r
	return {}


func _test_refuse(t) -> void:
	var s := _live_formed("line")
	var m := _formed(s)
	var ruling := s.country.faction(s.ruling_faction_id)
	var before := ruling.support
	M.run(s, "movement_refuse", {"movement_id": m.id})
	t.equal(String(_settled(s, m).verdict), "broken", "refused: broken")
	t.near(_strain(s, m, "after"), M.REFUSED_PRESSURE, 1e-9, "refused pressure strain")
	t.near(ruling.support - before, -M.REFUSED_SUPPORT, 1e-6, "ruling support falls (line demand)")
	t.truth(_cause_kind(s, ruling) == "refused", "cause row kind refused")
	s.turn += M.REFUSED_MONTHS + 1
	t.equal(_strain(s, m, "after"), 0.0, "and the strain is gone after its months")


static func _cause_kind(s: GameState, f: Faction) -> String:
	var rows: Array = CauseLedger.memory(s, f)
	return "" if rows.is_empty() else String(rows[0].kind)


func _test_ignore(t) -> void:
	var s := _live_formed("line")
	var m := _formed(s)
	var ruling := s.country.faction(s.ruling_faction_id)
	var before := ruling.support
	s.turn = int(m.deadline_turn) - 1
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(String(_settled(s, m).report), M.line("trail", "ignored"), "unmet at the deadline: broken, with the ignored report")
	t.near(_strain(s, m, "after"), M.IGNORED_PRESSURE, 1e-9, "ignored pressure strain")
	t.near(ruling.support - before, -M.IGNORED_SUPPORT, 1e-6, "costs more than refusing")
	t.truth(M.IGNORED_SUPPORT > M.REFUSED_SUPPORT and M.IGNORED_PRESSURE > M.REFUSED_PRESSURE, "silence is never the safe option")
	t.equal(_cause_kind(s, ruling), "broke", "cause row kind broke")
	var told := TrailText.sentences(s, _settled(s, m))
	t.truth(told[0].begins_with("They raised it in")
			and not told.any(func(x: String) -> bool: return x.contains("committed") or x.contains("took effect")),
		"the record does not call an ignored demand your commitment")


func _test_support_only_for_lines(t) -> void:
	var line := _live_formed("line")
	var lm := _formed(line)
	var ruling := line.country.faction(line.ruling_faction_id)
	var before := ruling.support
	BudgetSim.ensure_budget_state(line).shares[String(lm.demand.id)] = float(lm.demand.target)
	_month(line, [KEY], M.FORM_HARDSHIP)
	t.near(ruling.support - before, M.MET_SUPPORT, 1e-6, "a met line demand moves support")
	var bill := _live_formed()
	var bm := _formed(bill)
	var r2 := bill.country.faction(bill.ruling_faction_id)
	var b2 := r2.support
	bill.enacted_laws.append(LawActions.catalog_law(String(bm.demand.id)))
	_month(bill, [KEY], M.FORM_HARDSHIP)
	t.equal(String(bm.status), "met", "a bill demand is met")
	t.near(r2.support, b2, 1e-9, "but moves no support (its own verdict pays that)")
	var cap := _live_formed("line")
	M.data(cap)["cap"] = {"term": cap.last_election_turn, "moved": {cap.ruling_faction_id: M.TERM_SUPPORT_CAP}}
	var r3 := cap.country.faction(cap.ruling_faction_id)
	var b3 := r3.support
	M.run(cap, "movement_refuse", {"movement_id": _formed(cap).id})
	t.near(r3.support, b3, 1e-9, "past the term cap: nothing more moves")


func _test_line_reads_eased_share(t) -> void:
	var s := _live_formed("line")
	var m := _formed(s)
	var budget := BudgetSim.ensure_budget_state(s)
	var id := String(m.demand.id)
	budget.targets = BudgetSim.with_target(budget.targets, budget.locks, id, float(m.demand.target))
	budget.shares[id] = float(m.demand.target) - M.DEMAND_LINE_STEP
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(String(m.status), "live", "the target set but the share not yet eased: not met")
	budget.shares[id] = float(m.demand.target)
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(String(m.status), "met", "the eased share there: met")
	budget.shares[id] = float(m.demand.target) - M.DEMAND_LINE_STEP
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(String(_settled(s, m).get("verdict", "")), "broken", "the eased share falls back within the window: broken")


func _test_fade(t) -> void:
	var s := _live_formed()
	var m := _formed(s)
	_hold(s, [KEY], M.FORM_HARDSHIP - M.HYSTERESIS - 0.01, M.FADE_MONTHS - 1)
	t.equal(M.live(s).size(), 1, "low for FADE_MONTHS - 1: still live")
	var support := s.country.faction(s.ruling_faction_id).support
	_month(s, [KEY], M.FORM_HARDSHIP - M.HYSTERESIS - 0.01)
	t.truth(M.live(s).is_empty() and String(_settled(s, m).verdict) == "abandoned", "one more: it fades, no verdict against you")
	t.near(s.country.faction(s.ruling_faction_id).support, support, 1e-9, "fading costs nothing")


func _test_opposition(t) -> void:
	var s := _state("opposition")
	_hold(s, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)
	var m := _formed(s)
	t.truth(not m.is_empty() and String(m.demand.kind) != "programme", "a movement forms out of office, never on a programme only a government can launch")
	t.truth(Trail.find_open(s, "movement", String(m.id)).is_empty(), "no trail record against the opposition player")
	t.truth(Agenda.has_kind(s, "follow_up", "event_id", "movement_formed_opposition"), "the opposition situation is queued")
	var pc := s.player.political_capital
	var own := s.country.faction(s.player.faction_id).support
	M.run(s, "movement_leave", {"movement_id": m.id})
	t.truth(is_equal_approx(s.player.political_capital, pc) and is_equal_approx(s.country.faction(s.player.faction_id).support, own), "leaving it costs nothing")
	t.equal(M.champion_reason(s, String(m.id)), "", "champion allowed on a live, unmet movement")
	var gov := _live_formed()
	t.truth(M.champion_reason(gov, String(_formed(gov).id)) != "", "refused in government")
	t.truth(M.champion_reason(s, "nope") != "", "refused for a movement that is not live")
	s.player.political_capital = M.CHAMPION_COST
	t.truth(bool(M.champion(s, String(m.id)).ok) and is_zero_approx(s.player.political_capital), "champion charges its cost")
	t.truth(M.champion_reason(s, String(m.id)) != "", "one at a time")
	var region: RegionState = s.regions["zavost"]
	var share := float(region.party_support.get(s.player.faction_id, 0.0))
	var months := int(ceil(M.CHAMPION_REGION_CAP / M.CHAMPION_MONTHLY)) + 2
	for i in months:
		if M.live(s).is_empty():
			break
		_month(s, [KEY], M.FORM_HARDSHIP)
	t.truth(float(m.champion_gain) <= M.CHAMPION_REGION_CAP + 1e-9 and float(m.champion_gain) > 0.0, "champion credit grows, capped")
	t.truth(float(region.party_support.get(s.player.faction_id, 0.0)) > share - 1e-9, "the player's support in the region does not fall for it")
	t.truth(String(m.answer) in ["ai_meet", "ai_refuse"], "the AI government answers")
	var again := _state("opposition")
	_hold(again, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS + 1)  # the AI answers the month after forming
	t.truth(String(_formed(again).answer) != "", "the AI has answered")
	t.equal(String(_formed(again).answer), String(_formed(_opp_copy()).answer), "deterministically")
	# The AI answers a line demand by its ruling party's lean.
	var ai := _state("opposition")
	ai.enacted_laws.append(LawActions.catalog_law("minimum_wage_act"))
	_hold(ai, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS + 1)
	var am := _formed(ai)
	var ruling := ai.country.faction(ai.ruling_faction_id)
	var on_side: bool = ruling.ideology.economic <= M.AI_LINE_LEAN and BudgetSim.AI_LEFT_TILT.has(String(am.demand.id))
	t.equal(String(am.answer), "ai_meet" if on_side else "ai_refuse", "a line demand is met only when the ruling party's budget leans that way")
	var left := _state("opposition")
	left.enacted_laws.append(LawActions.catalog_law("minimum_wage_act"))
	left.country.faction(left.ruling_faction_id).ideology.economic = M.AI_LINE_LEAN
	_hold(left, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS + 1)
	var lm := _formed(left)
	var tilted: bool = String(lm.demand.kind) == "line" and BudgetSim.AI_LEFT_TILT.has(String(lm.demand.id))
	t.truth(tilted, "the left-leaning case raises a tilted line demand")
	t.equal(String(lm.answer), "ai_meet", "a left-leaning ruling party meets a line demand its budget tilts towards")
	var locked := _state("opposition")
	locked.enacted_laws.append(LawActions.catalog_law("minimum_wage_act"))
	locked.country.faction(locked.ruling_faction_id).ideology.economic = M.AI_LINE_LEAN
	_hold(locked, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)  # formed; answered next month
	var lid := String(_formed(locked).demand.id)
	var desk := BudgetSim.ensure_budget_state(locked)
	desk.locks[lid] = true
	var was := float(desk.targets[lid])
	_month(locked, [KEY], M.FORM_HARDSHIP)
	t.truth(float(desk.targets[lid]) > was, "a line locked on the player's desk still moves when the government meets it")
	var before := ruling.support
	ai.turn = int(am.deadline_turn) - 1
	BudgetSim.ensure_budget_state(ai).shares[String(am.demand.id)] = 0.0
	_month(ai, [KEY], M.FORM_HARDSHIP)
	var ended: Dictionary = M.data(ai).history[-1]
	t.equal(String(ended.verdict), "broken", "unmet at the deadline: the verdict is the government's")
	t.truth(ruling.support < before, "and the penalty lands on the ruling party")


static func _opp_copy() -> GameState:
	var s := _state("opposition")
	_hold(s, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS + 1)
	return s


## The situation's Champion option: allowed and charged when it can be taken;
## disabled, refused and uncharged when champion_reason refuses.
func _test_champion_option_gated(t) -> void:
	var event := EventsSim.event_by_id("movement_formed_opposition")
	var option := EventsSim.option_by_id(event, "champion")
	var s := _state("opposition")
	_hold(s, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)
	var m := _formed(s)
	var subject := {"movement_id": String(m.id)}
	s.player.political_capital = EventsSim.option_cost(option) * 2.0
	t.equal(EventActions.option_reason(s, option, "", event, subject), "", "a championable movement: the option is open")
	var arrived := EventsSim.arrive_beat(s, {"event_id": "movement_formed_opposition", "target_country_id": "", "follows_on": true, "subject": subject})
	t.truth(String(arrived.line) != "", "the situation lands")
	var pc := s.player.political_capital
	t.truth(bool(EventActions.resolve(s, "movement_formed_opposition", "champion").ok), "Champion is taken")
	t.near(pc - s.player.political_capital, EventsSim.option_cost(option), 1e-9, "and charged")
	t.equal(String(M.data(s).championed), String(m.id), "the movement is championed")
	# Already championed: the same movement cannot be taken up twice.
	var reason := EventActions.option_reason(s, option, "", event, subject)
	t.equal(reason, M.champion_reason(s, String(m.id)), "refused: the option carries champion_reason")
	t.truth(reason != "", "and is disabled")
	EventsSim.arrive_beat(s, {"event_id": "movement_formed_opposition", "target_country_id": "", "follows_on": true, "subject": subject})
	pc = s.player.political_capital
	t.truth(not bool(EventActions.resolve(s, "movement_formed_opposition", "champion").ok), "resolve refuses it")
	t.near(s.player.political_capital, pc, 1e-9, "and charges nothing")


## A line the AI raised to meet a movement survives the fiscal-year AI budget
## through the reversal window, and is free once the window closes.
func _test_ai_line_floor(t) -> void:
	var s := _state("opposition")
	s.enacted_laws.append(LawActions.catalog_law("minimum_wage_act"))
	_hold(s, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)
	var m := _formed(s)
	var id := String(m.demand.id)
	m["answer"] = "ai_meet"  # the rule's outcome is tested elsewhere; here, its floor
	var budget := BudgetSim.ensure_budget_state(s)
	budget.shares[id] = float(m.demand.target)
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(String(m.status), "met", "the AI's line is met")
	budget.shares[id] = 0.0
	budget.targets[id] = 0.0
	budget.locks[id] = true  # a lock left on the player's desk does not hold the government
	BudgetSim.enact_ai_budget(s)
	t.truth(float(budget.targets[id]) >= float(m.demand.target) - 1e-9, "inside the window the AI budget keeps the line")
	budget.shares[id] = float(budget.targets[id])
	s.turn = int(m.met_turn) + M.REVERSAL_MONTHS - 1
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(String(M.data(s).history[-1].verdict), "kept", "held through the window: kept")
	t.truth(M.ai_line_floors(s).is_empty(), "the window closed: no floor left")
	var free := BudgetSim.ai_targets(s)
	BudgetSim.enact_ai_budget(s)
	t.near(float(budget.targets[id]), float(free[id]), 1e-9, "the line is free to move again")


func _test_save(t) -> void:
	var s := _live_formed()
	var back := GameState.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	t.equal(String(M.live(back)[0].id), String(_formed(s).id), "a live movement survives the round trip")
	var old := s.to_dict()
	(old["campaign_meta"] as Dictionary).erase(M.KEY)
	var loaded := GameState.from_dict(old)
	t.truth(M.live(loaded).is_empty() and int(M.data(loaded).months_over.get(KEY, 0)) == 0, "an old save loads with no movements and counters at 0")
	M.monthly(loaded)
	t.truth(M.live(loaded).is_empty(), "and none forms straight after loading")


func _test_events_playable(t) -> void:
	for id in M.EVENTS:
		t.truth(EventsSim.is_playable(EventsSim.event_by_id(id)), "%s is playable" % id)
	t.equal(EventsSim.event_by_id("movement_formed").default_option_id, "ignore", "the lapse default is Ignore")


# --- The wording: movements.json and household_groups.json "names" are the catalogue's ---------

## The shipped catalogue is read-only, so a case swaps in an editable copy of it and puts the
## original back afterwards (the returned dictionary).
static func _swap_catalogs(edit: Callable) -> Dictionary:
	ContentRepository.load_all()
	var shipped: Dictionary = ContentRepository._shipped_cache
	var copy: Dictionary = shipped.duplicate(true)
	edit.call(copy["catalogs"])
	ContentRepository._shipped_cache = copy
	return shipped


static func _group_name(id: String) -> String:
	for g: Dictionary in ContentRepository.load_all().get("catalogs", {}).get("household_groups", {}).get("groups", []):
		if String(g.id) == id:
			return String(g.name)
	return ""


func _test_a_name_written_for_a_group_wins(t) -> void:
	var region := TrailText.region_name("zavost")
	var original := _swap_catalogs(func(c: Dictionary) -> void:
		c["household_groups"]["movements"]["names"] = {"group": "Shared {region} {group}", "region": "Wide {region}",
			"by_group": {"urban_workers": "The {group} of {region}"}})
	t.equal(M.name_for("zavost", "urban_workers"), "The %s of %s" % [_group_name("urban_workers"), region], "a name written for the group wins")
	t.equal(M.name_for("zavost", "salaried_middle"), "Shared %s %s" % [region, _group_name("salaried_middle")], "a group with none takes the shared template")
	t.equal(M.name_for("zavost", ""), "Wide %s" % region, "and the region-wide movement keeps its own, whatever is written for groups")
	_swap_catalogs(func(c: Dictionary) -> void:
		c["household_groups"]["movements"]["names"].erase("by_group"))
	t.equal(M.name_for("zavost", "urban_workers"), "Shared %s %s" % [region, _group_name("urban_workers")], "with no by_group at all every group takes the shared template")
	ContentRepository._shipped_cache = original


func _test_a_written_line_wins_and_english_stands_behind_it(t) -> void:
	var fields := {"movement": "Karsen Front", "region": "Karsen", "demand": "pass the bill", "cost": "6"}
	for section in M.LINES:
		for key in M.LINES[section]:
			t.truth(not M.line(section, key, fields).contains("{"), "%s.%s fills from the fields its call supplies" % [section, key])
	var original := _swap_catalogs(func(c: Dictionary) -> void:
		c["movements"] = {"log": {"faded": "{movement} gave up."}, "reasons": {"needs_capital": "It costs {cost}."}})
	t.equal(M.line("log", "faded", {"movement": "X"}), "X gave up.", "a line the catalogue has wins, its field filled")
	t.equal(M.line("reasons", "needs_capital", {"cost": "6"}), "It costs 6.", "in any section")
	t.equal(M.line("log", "met", {"movement": "X"}), String(M.LINES["log"]["met"]).format({"movement": "X"}), "a line it lacks falls back to the English")
	t.equal(M.line("trail", "faded"), String(M.LINES["trail"]["faded"]), "in a section it lacks altogether too")
	ContentRepository._shipped_cache = original


## What `written` (movements.json) holds that the game does not read: unknown sections or keys,
## and any {field} the call for that key does not supply (the English line's own fields).
static func _strays(written: Dictionary) -> Array:
	var field := RegEx.create_from_string("\\{(\\w+)\\}")
	var out := []
	for section in written:
		if String(section).begins_with("_"):
			continue  # "_note": documentation, not a line
		if not M.LINES.has(section):
			out.append(section)
			continue
		for key in written[section]:
			if String(key).begins_with("_"):
				continue
			if not M.LINES[section].has(key):
				out.append("%s.%s" % [section, key])
				continue
			var allowed := {}
			for hit in field.search_all(String(M.LINES[section][key])):
				allowed[hit.get_string(1)] = true
			for hit in field.search_all(String(written[section][key])):
				if not allowed.has(hit.get_string(1)):
					out.append("%s.%s uses {%s}" % [section, key, hit.get_string(1)])
	return out


func _test_the_catalogue_holds_only_what_the_code_reads(t) -> void:
	var catalogs: Dictionary = ContentRepository.load_all().get("catalogs", {})
	t.equal(_strays(catalogs.get("movements", {})), [], "movements.json holds only lines the game reads, with only the fields each call supplies")
	var groups := {}
	for g: Dictionary in catalogs.get("household_groups", {}).get("groups", []):
		groups[String(g.id)] = true
	var unknown := []
	for id in M._catalog().get("names", {}).get("by_group", {}):
		if not groups.has(String(id)):
			unknown.append(id)
	t.equal(unknown, [], "every name written for a group is for a group that exists")
	t.equal(_strays({"_note": "x", "log": {"faded": "{moovement} gave up.", "nope": "x"}, "bogus": {"a": "b"}}),
		["log.faded uses {moovement}", "log.nope", "bogus"], "and the check catches a stray field, key and section, and lets a note through")
	# Every line() call in the module names a line that exists, and every line is asked for.
	var source := FileAccess.get_file_as_string("res://scripts/native/sim/movements_sim.gd")
	var asked := {}
	for hit in RegEx.create_from_string("[^\\w]line\\(\"(\\w+)\", \"(\\w+)\"").search_all(source):
		asked["%s.%s" % [hit.get_string(1), hit.get_string(2)]] = true
	var have := {}
	for section in M.LINES:
		for key in M.LINES[section]:
			have["%s.%s" % [section, key]] = true
	var missing := asked.keys().filter(func(k: String) -> bool: return not have.has(k))
	var unused := have.keys().filter(func(k: String) -> bool: return not asked.has(k))
	t.equal([missing, unused], [[], []], "every line the code asks for exists, and none is left unasked")


## Each place the player reads one of these lines takes it from line().
func _test_the_player_reads_these_lines(t) -> void:
	var s := _state()
	_hold(s, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS - 1)
	(s.households[KEY] as HouseholdGroupState).hardship = M.FORM_HARDSHIP
	s.turn += 1
	var notes := M.monthly(s)
	var m := _formed(s)
	var region := TrailText.region_name("zavost")
	var formed := M.line("log", "formed", {"movement": m.name, "region": region, "demand": M.demand_text(s, m)})
	t.truth(formed in notes, "forming says its line in the month's notes")
	t.truth(RegionDecisions.log_for(s, "zavost").any(func(r: Dictionary) -> bool: return r.text == formed), "and in the region's log")
	var row := Trail.find_open(s, "movement", String(m.id))
	t.equal(row.title, M.line("trail", "title", {"movement": m.name}), "the trail row's title")
	t.equal(row.claim.text, M.line("trail", "claim", {"movement": m.name, "demand": M.demand_text(s, m)}), "and its claim")
	t.equal(M.run(s, "movement_meet", {"movement_id": m.id}), M.line("messages", "meet", {"demand": M.demand_text(s, m)}), "Meet's answer")
	t.equal(M.champion_reason(s, String(m.id)), M.line("reasons", "only_opposition"), "in government a champion is refused with the only-opposition reason")

	var refused := _live_formed("line")
	var rm := _formed(refused)
	t.equal(M.run(refused, "movement_refuse", {"movement_id": rm.id}), M.line("messages", "refuse", {"movement": rm.name}), "Refuse's answer")
	t.equal(String(_settled(refused, rm).report), M.line("trail", "refused"), "its settle report")
	t.truth(RegionDecisions.log_for(refused, "zavost").any(func(r: Dictionary) -> bool: return r.text == M.line("log", "refused", {"movement": rm.name})),
		"and its log line")

	var opp := _state("opposition")
	_hold(opp, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)
	var om := _formed(opp)
	t.equal(M.champion_reason(opp, "nope"), M.line("reasons", "not_live"), "a movement that is not live")
	opp.player.political_capital = 0.0
	t.equal(String(M.champion(opp, String(om.id)).error), M.line("reasons", "needs_capital", {"cost": "%.0f" % M.CHAMPION_COST}), "without the capital")
	opp.player.political_capital = M.CHAMPION_COST
	t.equal(String(M.champion(opp, String(om.id)).message), M.line("messages", "champion", {"movement": om.name}), "Champion's message")
	t.equal(M.champion_reason(opp, String(om.id)), M.line("reasons", "already_champion"), "and a second time")
## One movement to a region: its own group and the whole region ready together make one.
func _test_one_movement_a_region(t) -> void:
	var s := _state()
	var keys: Array = s.households.keys().filter(func(k: String) -> bool: return k.begins_with("zavost:"))
	keys.append("kelvet:pensioners")
	s.regions["zavost"].pressure = M.FORM_PRESSURE  # the region as a whole is ready too
	_hold(s, keys, M.FORM_HARDSHIP, M.FORM_MONTHS)
	t.truth(int(M.data(s).months_over["zavost:"]) >= M.FORM_MONTHS, "the whole region is ready")
	var where := M.live(s).map(func(m: Dictionary) -> String: return String(m.region_id))
	t.equal(where.count("zavost"), 1, "one movement in a region, however many of its keys are ready")
	t.truth("kelvet" in where, "another region is free to form")


## A line demand is met through the budget itself, inside the time the movement gives.
func _test_a_line_demand_is_met_by_a_real_edit(t) -> void:
	var s := _live_formed("line")
	var m := _formed(s)
	var id := String(m.demand.id)
	t.truth(bool(BudgetActions.set_target(s, id, float(m.demand.target)).get("ok", false)), "the budget desk takes the demanded share")
	var months := 0
	while String(m.status) == "live" and months < M.DEMAND_MONTHS:
		BudgetSim.monthly(s)
		_month(s, [KEY], M.FORM_HARDSHIP)
		months += 1
	t.equal(String(m.status), "met", "the share eases in before the deadline (%d months)" % months)


## Another party takes office; `player_governs` puts the player's party in instead.
static func _change_government(s: GameState, player_governs: bool) -> void:
	if player_governs:
		s.ruling_faction_id = s.player.faction_id
	else:
		for f in s.country.factions:
			if f.id != s.ruling_faction_id and f.id != s.player.faction_id:
				s.ruling_faction_id = f.id
				break
	s.player.in_government = player_governs


## Leaving office: the old government's promise closes without blame, or stays kept if it had
## been met, and the new government gets the full time and its own answer.
func _test_leaving_office(t) -> void:
	var s := _live_formed()
	var m := _formed(s)
	m["answer"] = "meet"
	s.turn += M.DEMAND_MONTHS - 2  # near the old deadline
	var support := s.country.faction(s.player.faction_id).support
	_change_government(s, false)
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(String(_settled(s, m).get("verdict", "")), "abandoned", "the open promise closes as dropped, not broken")
	t.equal(M.live(s).size(), 1, "the movement lives on for the new government")
	t.equal(int(m.deadline_turn), s.turn + M.DEMAND_MONTHS, "with the full time again")
	t.truth(String(m.answer) in ["ai_meet", "ai_refuse"], "and the new government's own answer")
	t.truth(Agenda.has_kind(s, "follow_up", "event_id", "movement_formed_opposition"), "the player, now out, hears of it")
	t.near(s.country.faction(s.player.faction_id).support, support, 1e-9, "leaving office costs nothing")
	var met := _live_formed("line")
	var mm := _formed(met)
	BudgetSim.ensure_budget_state(met).shares[String(mm.demand.id)] = float(mm.demand.target)
	_month(met, [KEY], M.FORM_HARDSHIP)
	_change_government(met, false)
	_month(met, [KEY], M.FORM_HARDSHIP)
	t.equal(String(_settled(met, mm).get("verdict", "")), "kept", "a demand met in office stays the player's")
	var late := _live_formed()
	var ldm := _formed(late)
	late.enacted_laws.append(LawActions.catalog_law(String(ldm.demand.id)))  # passed, the month not closed yet
	_change_government(late, false)
	_month(late, [KEY], M.FORM_HARDSHIP)
	t.equal(String(_settled(late, ldm).get("verdict", "")), "kept", "met in the month the player left counts as kept")
	var launch := _live_formed("programme")
	var lm := _formed(launch)
	t.equal(String(lm.demand.kind), "programme", "guard: a programme demand")
	_change_government(launch, false)
	_month(launch, [KEY], M.FORM_HARDSHIP)
	t.truth(M.live(launch).is_empty() and String(_settled(launch, lm).get("verdict", "")) == "abandoned"
		and is_zero_approx(_strain(launch, lm, "after")), "a programme only the player could launch lapses without a penalty")


## Taking office: the demand becomes the new government's to answer, and what the last one did
## is not credited to it.
func _test_taking_office(t) -> void:
	var s := _opp_copy()  # out of office, the government has answered
	var m := _formed(s)
	_change_government(s, true)
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.truth(not Trail.find_open(s, "movement", String(m.id)).is_empty(), "the new government's promise is on the trail")
	t.equal(String(m.answer), "", "the old government's answer does not bind it")
	t.equal(int(m.deadline_turn), s.turn + M.DEMAND_MONTHS, "with a fresh deadline")
	t.truth(Agenda.has_kind(s, "follow_up", "event_id", "movement_formed"), "and it is asked")
	var done := _state("opposition")
	done.enacted_laws.append(LawActions.catalog_law("minimum_wage_act"))
	_hold(done, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)  # formed this month: not yet answered
	var dm := _formed(done)
	t.equal(String(dm.demand.kind), "line", "guard: a line demand")
	BudgetSim.ensure_budget_state(done).shares[String(dm.demand.id)] = float(dm.demand.target)  # the last government got there
	_change_government(done, true)
	var own := done.country.faction(done.player.faction_id).support
	_month(done, [KEY], M.FORM_HARDSHIP)
	t.equal(String(dm.status), "met", "a demand the last government met is met")
	t.truth(Trail.find_open(done, "movement", String(dm.id)).is_empty(), "it is not the new government's promise")
	t.near(done.country.faction(done.player.faction_id).support, own, 1e-9, "and earns it nothing")
	var late := _state("opposition")
	_hold(late, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)
	var lm := _formed(late)
	late.player.political_capital = M.CHAMPION_COST
	M.champion(late, String(lm.id))
	late.turn = int(lm.deadline_turn) - 2  # near the end of the old government's time
	_change_government(late, true)
	_month(late, [KEY], M.FORM_HARDSHIP)
	late.turn = int(lm.deadline_turn)
	t.truth(_strain(late, lm, "live") > 0.0, "a championed demand carried into office keeps its pressure to the new deadline")


## One government to another, the player out of both: a new answer and a new deadline; while the
## player stays in office the movement stays theirs.
func _test_one_government_to_another(t) -> void:
	var s := _opp_copy()
	var m := _formed(s)
	m["deadline_turn"] = s.turn + 2
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(int(m.deadline_turn), s.turn + 1, "the same government keeps its deadline")
	_change_government(s, false)
	_month(s, [KEY], M.FORM_HARDSHIP)
	t.equal(int(m.deadline_turn), s.turn + M.DEMAND_MONTHS, "a new one gets the full time")
	var own := _live_formed()
	var om := _formed(own)
	var deadline := int(om.deadline_turn)
	for f in own.country.factions:
		if f.id != own.ruling_faction_id:
			own.ruling_faction_id = f.id  # a coalition change: the player still governs
			break
	_month(own, [KEY], M.FORM_HARDSHIP)
	t.equal(int(om.deadline_turn), deadline, "while the player stays in office it stays their promise")


## A championed demand that is met frees the championing slot at once, credit paid.
func _test_a_won_cause_frees_the_slot(t) -> void:
	var s := _state("opposition")
	var keys := [KEY, "kelvet:pensioners"]
	_hold(s, keys, M.FORM_HARDSHIP, M.FORM_MONTHS)
	var mine: Dictionary = M.live(s).filter(func(m: Dictionary) -> bool: return String(m.key) == KEY)[0]
	var other: Dictionary = M.live(s).filter(func(m: Dictionary) -> bool: return String(m.key) != KEY)[0]
	s.player.political_capital = M.CHAMPION_COST
	M.champion(s, String(mine.id))
	t.equal(M.champion_reason(s, String(other.id)), M.line("reasons", "other_champion"), "one cause at a time")
	var before := s.opposition.credibility
	s.enacted_laws.append(LawActions.catalog_law(String(mine.demand.id)))
	_month(s, keys, M.FORM_HARDSHIP)
	t.truth(String(mine.status) == "met" and s.opposition.credibility > before, "the championed demand is met and credited")
	t.equal(M.champion_reason(s, String(other.id)), "", "another cause can be taken up during the reversal window")


## A card that cannot land waits for a later month only while its movement is still asking.
func _test_a_card_dies_with_its_movement(t) -> void:
	var s := _live_formed()
	var m := _formed(s)
	var beat := {"event_id": "movement_formed", "target_country_id": "", "follows_on": true, "subject": M._subject(s, m)}
	_change_government(s, false)  # the government's card cannot land in opposition
	var waiting := s.scheduled_events.size()
	EventsSim.arrive_beat(s, beat)
	t.equal(s.scheduled_events.size(), waiting + 1, "a live movement's card waits")
	M._end(s, M.data(s), m, "abandoned", "")
	EventsSim.arrive_beat(s, beat)
	t.equal(s.scheduled_events.size(), waiting + 1, "an ended movement's card is dropped, not kept to come back")


## A demanded bill the AI government brings is reported like any other government bill;
## one that would worsen the books and jobs it refuses.
func _test_the_ai_bill_is_announced(t) -> void:
	_demanded_bill(t, true)
	_demanded_bill(t, false)


static func _demanded_bill(t, sound: bool) -> void:
	var s := _state("opposition")
	var econ := s.country.economy
	econ.unemployment = 0.05 if sound else OppositionSim.UNEMPLOYMENT_ALARM
	econ.budget.expenditure = econ.budget.revenue + (-1000.0 if sound else 1000.0)
	var law := LawActions.catalog_law("minimum_wage_act")
	var ruling := s.country.faction(s.ruling_faction_id)
	ruling.wings.clear()  # its ideology is then the bill's own, so it brings the bill
	ruling.ideology.economic = law.ideology_economic
	ruling.ideology.social = law.ideology_social
	_hold(s, [KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)  # formed; answered next month
	s.turn += 1
	var notes := M.monthly(s)
	t.equal(String(_formed(s).answer), "ai_meet" if sound else "ai_refuse", "the government takes up a demanded bill it can afford")
	t.equal(notes.any(func(n: String) -> bool: return n.contains(law.name)), sound, "and the month's notes say so only then")
