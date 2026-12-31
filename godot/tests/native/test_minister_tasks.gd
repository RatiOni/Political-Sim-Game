extends SceneTree

## Lesson L4: ministers with a task, and the cabinet's price. Every task holds
## its load while it runs and moves its figure in its direction, scaled by the
## minister; nothing moves when it is off. An appointment's reward is paid once
## per party per term; a dismissal costs the outgoing minister's bloc and, soon
## after an appointment, the player's approval. Both branches in every test;
## every figure is read from the constant or the engine function that sets it.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const EPS := 1e-9
const STRONG := 0.9
const WEAK := 0.3
## A load far past any ministry's capacity, for the refusal and the delivery checks.
const OVERLOAD := 5.0
const LONG_RUN_MONTHS := 144
## Tasks that make an event come less often: their figure falls.
const FALLS := ["anti_corruption", "border_watch"]
## Months of approaches asked for when counting border warnings.
const WARNING_MONTHS := 600

## The events the long run below plays with. Its two runs part with every random
## draw, so an event added to the game would move them: they play only the events
## the bound was set against, and a new one never reaches them.
const LONG_RUN_EVENTS := [
	"labour_unrest_spreads", "border_incident", "cabinet_corruption_expose", "bumper_harvest",
	"currency_speculators_circle", "rivals_scandal", "trade_route_disruption", "bank_run", "strike_wave",
	"general_strike", "budget_windfall", "defection_drama", "government_policy_retreat",
	"opposition_alternative_tested", "opposition_by_election", "corruption_expose_media", "corruption_trial",
	"judicial_crisis", "media_empire", "spy_scandal", "refugee_crisis", "integration_debate",
	"student_movement", "faith_and_state", "natural_disaster", "assassination_scare",
	"party_leadership_challenge", "vetrenka_friction", "vetrenka_crossroads", "vetrenka_settled",
	"vetrenka_talks_fail", "vetrenka_retaken", "vetrenka_rout", "vetrenka_partition", "vetrenka_normalised",
	"vetrenka_backlash", "vasca_stirs", "vasca_crackdown_works", "vasca_crackdown_fails", "vasca_amnesty_holds",
	"vasca_regroups", "vasca_emboldened", "vasca_last_stand", "a_schemer_stirs", "a_schemer_confronted",
	"a_schemer_moves", "a_schemer_triumphant", "isf_review_crisis", "concert_delegation", "union_invitation",
	"union_pressure", "western_aid_strings", "aid_conditions_due", "neighbour_coup", "sanctions_coalition",
	"arms_offer", "rival_interests", "approach_alignment_offer", "approach_alignment_warning",
	"approach_alignment_demand", "approach_trade_offer", "approach_trade_warning", "governor_caps_land",
	"approach_trade_demand", "approach_quiet_offer", "approach_quiet_warning", "approach_quiet_demand",
	"approach_territory_offer", "approach_territory_warning", "approach_territory_demand",
	"approach_opposition_support", "approach_opposition_meeting", "approach_opposition_warning",
	"approach_crisis_border", "approach_crisis_trade", "approach_crisis_war", "kesla_spring_flood",
	"movement_formed", "movement_formed_opposition", "haldovo_pit_failing"]


static func _state(role := "government") -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	MinistriesSim.ensure_ministries(state)
	ForeignSim.ensure(state)
	for portfolio in CabinetActions.CORE_PORTFOLIOS:
		if CabinetActions._minister_for(state, portfolio) == null:
			var m := CabinetActions.generate_candidate(state, portfolio, CabinetActions._own_faction(state), false)
			state.ministers.append(m)
	return state


static func _portfolio_of(task_id: String) -> String:
	return String(MinisterTasks.entry(task_id).get("portfolio", ""))


static func _built_ids() -> Array[String]:
	var out: Array[String] = []
	for e in MinisterTasks.catalog():
		if not MinisterTasks.NOT_BUILT.has(String(e["id"])):
			out.append(String(e["id"]))
	return out


## The region with the worst figure among those the state governs.
static func _region(state: GameState, field: String, highest: bool) -> String:
	var pick := ""
	for id in state.regions:
		var r: RegionState = state.regions[id]
		if r.control != "state" or String(id) == MinisterTasks.VETRENKA:
			continue
		if pick == "" or (highest and float(r.get(field)) > float((state.regions[pick] as RegionState).get(field))) \
				or (not highest and float(r.get(field)) < float((state.regions[pick] as RegionState).get(field))):
			pick = String(id)
	return pick


## A country whose relation has room for the whole of the task's gain.
static func _country(state: GameState) -> String:
	for c in state.world:
		if c.id == state.country.id or DiplomacySim.pair(state, c.id).is_empty():
			continue
		var score := (state.country.relations[c.id] as Country.BilateralRelation).score
		if DiplomacySim.warmth_cap(state, c) - score > MinisterTasks.tend_cap() and score + MinisterTasks.tend_cap() < 1.0:
			return c.id
	return ""


static func _target(state: GameState, task_id: String) -> String:
	match String(MinisterTasks.entry(task_id).get("target", "")):
		"region":
			return _region(state, "state_reach", false) if task_id == "reach_region" else _region(state, "unemployment", true)
		"ministry":
			return "Interior"
		"country":
			return _country(state)
	return ""


static func _set_task_for(state: GameState, task_id: String, competence: float) -> Dictionary:
	var portfolio := _portfolio_of(task_id)
	var m := CabinetActions._minister_for(state, portfolio)
	m.competence = competence
	m.trait_id = ""
	return MinisterTasks.set_task(state, portfolio, task_id, _target(state, task_id))


static func _pressure_sum(state: GameState) -> float:
	var total := 0.0
	for id in state.regions:
		total += (state.regions[id] as RegionState).pressure
	return total


static func _trade_sum(state: GameState) -> float:
	var total := 0.0
	for rel in state.country.relations.values():
		total += (rel as Country.BilateralRelation).trade_volume
	return total


## The figure the task moves, after the step of the month that moves it.
static func _figure(state: GameState, task_id: String, target: String) -> float:
	match task_id:
		"chase_arrears":
			MinisterTasks.monthly(state)
			return EconomySim._modifiers_sum(state, "budget_revenue")
		"court_investors":
			MinisterTasks.monthly(state)
			return EconomySim._modifiers_sum(state, "gdp_growth")
		"price_watch":
			MinisterTasks.monthly(state)
			return EconomySim._modifiers_sum(state, "inflation")
		"audit_ministry", "interior_backlog", "courts_backlog":
			var ministry := target if task_id == "audit_ministry" else String(MinisterTasks.OWN_DELIVERY[task_id])
			MinistryGate.commit(state, ministry, OVERLOAD, 3)
			return float(MinistriesSim.preview(state, ministry)["delivery"])
		"jobs_drive":
			RegionsSim.simulate(state)
			return (state.regions[target] as RegionState).unemployment
		"reach_region":
			RegionsSim.simulate(state)
			return (state.regions[target] as RegionState).state_reach
		"keep_order":
			RegionsSim.simulate(state)
			return _pressure_sum(state)
		"vetrenka_line":
			RegionsSim.simulate(state)
			return (state.regions[MinisterTasks.VETRENKA] as RegionState).pressure
		"anti_corruption":
			return PolicyConsequences.event_chance(state, EventsSim.event_by_id("cabinet_corruption_expose"))
		"border_watch":
			return float(_approaches(state).count("border_incident"))
		"army_reform":
			var m := CabinetActions._minister_for(state, _portfolio_of(task_id))
			if not m.task.is_empty():
				m.task["since"] = state.turn - MinisterTasks.ARMY_REFORM_MONTHS
			MinisterTasks.monthly(state)
			return float(MinistriesSim.operating_capacity(state, state.ministries[_portfolio_of(task_id)])[0])
		"tend_relation":
			MinisterTasks.monthly(state)
			return (state.country.relations[target] as Country.BilateralRelation).score
		"trade_missions":
			DiplomacySim.monthly(state)
			return _trade_sum(state)
		"concert_file":
			state.foreign.western_qualifying_months = 0
			MinisterTasks.after_qualifying_month(state)
			MinisterTasks.after_qualifying_month(state)
			return float(state.foreign.western_qualifying_months)
	return 0.0


## The approach ApproachSim books in each of WARNING_MONTHS months ("" for
## none), every month asked with nothing waiting and no cooldown running.
## `spent` collects what each month used up: the approach turn and cooldowns.
static func _approaches(state: GameState, spent: Array = []) -> Array[String]:
	var out: Array[String] = []
	var start := state.turn
	for i in range(WARNING_MONTHS):
		state.turn = ApproachSim.QUIET_MONTHS + 1 + i
		state.foreign.approach_last_turn = 0
		state.event_fire_history.clear()
		state.pending_situations.clear()
		state.campaign_meta.erase(Agenda.KEY)
		ApproachSim.monthly(state, [])
		spent.append([state.foreign.approach_last_turn, state.event_fire_history.keys()])
		var booked := Agenda._beats(state)
		out.append("" if booked.is_empty() else String(booked[0]["data"]["event_id"]))
	state.turn = start
	return out


static func _direction(task_id: String) -> float:
	if FALLS.has(task_id):
		return -1.0
	return signf(float(MinisterTasks.LEVELS[task_id])) if MinisterTasks.LEVELS.has(task_id) else 1.0


## The figure in a fresh campaign whose minister for the task has `competence`:
## mode "off" (no task, but the same load), "on", or "cleared" (set, then cleared).
static func _run(task_id: String, competence: float, mode: String) -> float:
	var s := _state()
	var portfolio := _portfolio_of(task_id)
	if mode == "off":
		var m := CabinetActions._minister_for(s, portfolio)
		m.competence = competence
		m.trait_id = ""
		MinistryGate.commit(s, portfolio, MinisterTasks.TASK_LOAD, 1)
	else:
		_set_task_for(s, task_id, competence)
		if mode == "cleared":
			MinisterTasks.set_task(s, portfolio, "")
	return _figure(s, task_id, _target(s, task_id))


func _test_each_task_moves_its_figure(t) -> void:
	for id in _built_ids():
		var dir := _direction(id)
		t.truth(bool(_set_task_for(_state(), id, WEAK).get("ok", false)), "%s: the task can be set" % id)
		var off := _run(id, STRONG, "off")
		var strong := _run(id, STRONG, "on") - off
		t.truth(strong * dir > 0.0, "%s: with the task on, its figure moves its way (by %.6f)" % [id, strong])
		t.near(_run(id, STRONG, "cleared"), off, EPS, "%s: and set then cleared, it does not move at all" % id)
		if id == "concert_file":
			t.pending("%s: a weak minister does less" % id, "a qualifying month is whole: the file is unscaled")
			continue
		var weak := _run(id, WEAK, "on") - _run(id, WEAK, "off")
		t.truth(absf(weak) < absf(strong), "%s: a weak minister's effect is smaller than a strong one's (%.6f, %.6f)" % [id, weak, strong])


## The watch takes border warnings away, the share the engine says, and leaves
## every other approach as it was.
func _test_the_watch_only_stops_warnings(t) -> void:
	var plain_spent := []
	var plain := _approaches(_state(), plain_spent)
	var s := _state()
	_set_task_for(s, "border_watch", STRONG)
	var watched_spent := []
	var watched := _approaches(s, watched_spent)
	t.truth(watched_spent == plain_spent, "a stopped warning still spends the month and the cooldown")
	t.truth(plain.count("border_incident") > 0, "sanity: border warnings come with no watch")
	t.truth(range(plain.size()).all(func(i: int) -> bool:
		return watched[i] == plain[i] or (plain[i] == "border_incident" and watched[i] == "")),
		"the watch stops border warnings and changes no other approach")
	var kept := float(watched.count("border_incident")) / maxf(1.0, plain.count("border_incident"))
	var share := MinisterTasks.event_factor(s, "border_incident")
	t.near(kept, share, 0.1, "and lets through the share the task says (%.2f of %.2f)" % [kept, share])


func _test_the_levels_are_the_engines(t) -> void:
	var s := _state()
	var twin := _state()
	_set_task_for(s, "court_investors", STRONG)
	MinisterTasks.monthly(s)
	var m := CabinetActions._minister_for(s, "Economy")
	var level := float(MinisterTasks.LEVELS["court_investors"]) * MinisterTasks.scale(s, m)
	t.near(EconomySim._modifiers_sum(s, "gdp_growth") - EconomySim._modifiers_sum(twin, "gdp_growth"), level, EPS,
		"the growth task holds its level times the minister's scale")
	MinisterTasks.monthly(s)
	t.near(EconomySim._modifiers_sum(s, "gdp_growth") - EconomySim._modifiers_sum(twin, "gdp_growth"), level, EPS,
		"and holds it, not more, the month after (a level, not an accumulation)")
	var c := _state()
	c.foreign.western_qualifying_months = 0
	_set_task_for(c, "concert_file", STRONG)
	MinisterTasks.after_qualifying_month(c)
	MinisterTasks.after_qualifying_month(c)
	t.equal(c.foreign.western_qualifying_months, MinisterTasks.CONCERT_EXTRA_PER_YEAR, "the Concert file adds its month once a year")
	t.truth(MinisterTasks.CONCERT_EXTRA_PER_YEAR < OrientationSim.QUALIFYING_SETBACK, "below one setback, so never a milestone alone")
	c.year += 1
	MinisterTasks.after_qualifying_month(c)
	t.equal(c.foreign.western_qualifying_months, 2 * MinisterTasks.CONCERT_EXTRA_PER_YEAR, "and again the next year")
	var tend := _state()
	_set_task_for(tend, "tend_relation", STRONG)
	var target := _target(tend, "tend_relation")
	t.truth(target != "", "sanity: a country with room to warm")
	if target != "":
		var start := (tend.country.relations[target] as Country.BilateralRelation).score
		for i in range(MinisterTasks.TEND_MONTHS * 3):
			MinisterTasks.monthly(tend)
		t.truth((tend.country.relations[target] as Country.BilateralRelation).score - start <= MinisterTasks.tend_cap() + EPS,
			"tending a relation gains at most half a summit's step")
	var army := _state()
	_set_task_for(army, "army_reform", STRONG)
	MinisterTasks.monthly(army)
	t.near(MinisterTasks.capacity_bonus(army, "Defense"), 0.0, EPS, "army reform pays nothing before its year")
	t.truth(not CabinetActions._minister_for(army, "Defense").task.is_empty(), "and keeps running")
	CabinetActions._minister_for(army, "Defense").task["since"] = army.turn - MinisterTasks.ARMY_REFORM_MONTHS
	MinisterTasks.monthly(army)
	t.truth(MinisterTasks.capacity_bonus(army, "Defense") > 0.0
		and MinisterTasks.capacity_bonus(army, "Defense") <= float(MinisterTasks.LEVELS["army_reform"]) + EPS,
		"at its year it pays once, at most its level")
	t.truth(CabinetActions._minister_for(army, "Defense").task.is_empty(), "and the task is done")


func _test_each_task_holds_its_load(t) -> void:
	for id in _built_ids():
		var portfolio := _portfolio_of(id)
		var s := _state()
		var twin := _state()
		var before := MinistryGate.commitments_for(s, portfolio)
		_set_task_for(s, id, STRONG)
		t.near(MinistryGate.commitments_for(s, portfolio) - before, MinisterTasks.TASK_LOAD, EPS, "%s: the task loads %s at once" % [id, portfolio])
		for state in [s, twin]:
			state.turn += 1
			MinisterTasks.monthly(state)
		t.near(MinistryGate.commitments_for(s, portfolio) - MinistryGate.commitments_for(twin, portfolio), MinisterTasks.TASK_LOAD, EPS,
			"%s: and holds it the next month, against a cabinet with no task" % id)
		MinisterTasks.set_task(s, portfolio, "")
		for state in [s, twin]:
			state.turn += 1
			MinisterTasks.monthly(state)
		t.near(MinistryGate.commitments_for(s, portfolio), MinistryGate.commitments_for(twin, portfolio), EPS, "%s: stopped, the load is gone" % id)


func _test_an_overloaded_ministry_refuses(t) -> void:
	for id in _built_ids():
		var portfolio := _portfolio_of(id)
		var s := _state()
		MinistryGate.commit(s, portfolio, OVERLOAD, 12)
		var res := _set_task_for(s, id, STRONG)
		t.truth(not bool(res.get("ok", true)), "%s: an overloaded %s refuses the task" % [id, portfolio])
		t.equal(String(res.get("error", "")), MinistryGate.reason(s, portfolio, MinisterTasks.TASK_LOAD), "%s: with the gate's own reason" % id)
		t.truth(CabinetActions._minister_for(s, portfolio).task.is_empty(), "%s: and sets nothing" % id)
		t.truth(bool(_set_task_for(_state(), id, STRONG).get("ok", false)), "%s: a ministry with room takes it" % id)


func _test_government_only_and_ends(t) -> void:
	var opp := _state("opposition")
	t.truth(not bool(MinisterTasks.set_task(opp, "Economy", "court_investors").get("ok", true)), "in opposition no task can be set")
	var gov := _state()
	var untasked := _state()
	_set_task_for(gov, "court_investors", STRONG)
	MinisterTasks.monthly(gov)
	t.truth(not CabinetActions._minister_for(gov, "Economy").task.is_empty(), "in government the task runs")
	gov.player.in_government = false
	MinisterTasks.monthly(gov)
	t.truth(CabinetActions._minister_for(gov, "Economy").task.is_empty(), "out of office, it ends")
	t.near(EconomySim._modifiers_sum(gov, "gdp_growth"), EconomySim._modifiers_sum(untasked, "gdp_growth"), EPS, "and its level goes")
	var swap := _state()
	_set_task_for(swap, "court_investors", STRONG)
	var load := MinistryGate.commitments_for(swap, "Economy")
	t.truth(bool(_set_task_for(swap, "price_watch", STRONG).get("ok", false)), "the player can change the task")
	t.near(MinistryGate.commitments_for(swap, "Economy"), load, EPS, "and a change keeps the one load")
	t.equal(String(CabinetActions._minister_for(swap, "Economy").task["id"]), "price_watch", "the new task replaces the old")
	var appointee := _state()
	_set_task_for(appointee, "court_investors", STRONG)
	var c := CabinetActions.generate_candidate(appointee, "Economy", CabinetActions._own_faction(appointee), false)
	appointee.cabinet_shortlists["Economy"] = [c]
	CabinetActions.appoint(appointee, "Economy", c.id)
	t.truth(CabinetActions._minister_for(appointee, "Economy").task.is_empty(), "a task ends when its minister leaves")
	t.truth(not bool(MinisterTasks.set_task(_state(), "Economy", "chase_arrears").get("ok", true)), "a task of another portfolio is refused")
	t.truth(not bool(MinisterTasks.set_task(_state(), "Economy", "jobs_drive", "nowhere").get("ok", true)), "and so is a task with an unknown target")
	t.truth(MinisterTasks.entry("prepare_budget").is_empty(), "a catalogued task with nothing to act on is not offered")


func _test_read_model_and_save(t) -> void:
	var s := _state()
	var row: Dictionary = CabinetActions.read_model(s)["portfolios"][CabinetActions.CORE_PORTFOLIOS.find("Economy")]
	t.equal(row["task"], null, "a minister with no task shows none")
	var ids: Array = (row["tasks_available"] as Array).map(func(r): return String(r["id"]))
	var expected: Array = MinisterTasks.for_portfolio("Economy").map(func(e): return String(e["id"]))
	t.equal(ids, expected, "the row offers its portfolio's tasks")
	t.truth((row["tasks_available"] as Array).all(func(r): return bool(r["eligible"]) and float(r["load"]) == MinisterTasks.TASK_LOAD),
		"each priced at the task load and open")
	_set_task_for(s, "court_investors", STRONG)
	row = CabinetActions.read_model(s)["portfolios"][CabinetActions.CORE_PORTFOLIOS.find("Economy")]
	t.equal(String(row["task"]["id"]), "court_investors", "a set task shows on its row")
	t.equal(String(row["task"]["effect_line"]), String(MinisterTasks.entry("court_investors")["line"]), "with its catalogue line")
	var m := CabinetActions._minister_for(s, "Economy")
	t.equal(Minister.from_dict(m.to_dict()).task, m.task, "a task survives a save")
	var bare := CabinetActions._minister_for(s, "Finance")
	t.truth(not bare.to_dict().has("task"), "a minister with no task saves as before")
	t.equal(Minister.from_dict(bare.to_dict()).task, {}, "and loads with none")


## A party other than the player's, with seats and blocs.
static func _other_party(state: GameState) -> Faction:
	for f in state.country.factions:
		if f.id != state.player.faction_id and f.seats > 0 and not f.wings.is_empty():
			return f
	return null


static func _appoint_from(state: GameState, portfolio: String, party: Faction) -> Dictionary:
	var c := CabinetActions.generate_candidate(state, portfolio, party, false)
	c.trait_id = ""
	state.cabinet_shortlists[portfolio] = [c]
	return CabinetActions.appoint(state, portfolio, c.id)


static func _reward(party: Faction) -> float:
	return CabinetActions.APPOINT_REWARD_COALITION if party.in_coalition else CabinetActions.APPOINT_REWARD_OUTSIDE


func _test_reward_once_per_party_per_term(t) -> void:
	var s := _state()
	var party := _other_party(s)
	t.truth(party != null, "sanity: another party with seats and blocs")
	if party == null:
		return
	party.loyalty = 0.3
	var before := party.loyalty
	t.truth(bool(_appoint_from(s, "Finance", party).get("ok", false)), "a minister of the party is appointed")
	t.near(party.loyalty - before, _reward(party), EPS, "the first appointment this term pays the party")
	before = party.loyalty
	_appoint_from(s, "Justice", party)
	t.near(party.loyalty - before, 0.0, EPS, "a second from the same party this term pays nothing")
	t.truth(CabinetActions.reward_paid(s, party.id), "the party is marked paid for the term")
	s.turn += 1
	s.last_election_turn = s.turn
	t.truth(not CabinetActions.reward_paid(s, party.id), "an election starts a new term")
	before = party.loyalty
	_appoint_from(s, "Interior", party)
	t.near(party.loyalty - before, _reward(party), EPS, "a new term pays again")


## A coalition partner other than the player's party (any other party with seats if none).
static func _partner(state: GameState) -> Faction:
	var fallback: Faction = null
	for f in state.country.factions:
		if f.id == state.player.faction_id or f.seats <= 0 or f.wings.is_empty():
			continue
		if f.in_coalition:
			return f
		if fallback == null:
			fallback = f
	return fallback


## Replaces the Finance minister and returns {ok, bloc_fall, party_fall, lines}.
## kind: "own" (by one of the same party), "partner" or "partner_favour" (a
## partner's minister replaced by one of the player's party).
static func _dismissal(kind: String) -> Dictionary:
	var s := _state()
	var old := CabinetActions._minister_for(s, "Finance")
	if kind != "own":
		old.faction_id = _partner(s).id
	var party := CabinetActions._faction(s, old.faction_id)
	var bloc := party.dominant_wing()
	bloc.loyalty = 0.5
	party.loyalty = 0.5
	if kind == "partner_favour":
		Favours.make(s, bloc, Favours.OWED_TO_YOU, "promise_kept")
	var news := _dismissal_lines(s).size()
	var incoming := party if kind == "own" else CabinetActions._own_faction(s)
	var c := CabinetActions.generate_candidate(s, "Finance", incoming, false)
	c.trait_id = ""
	s.cabinet_shortlists["Finance"] = [c]
	var res := CabinetActions.appoint(s, "Finance", c.id, bloc.id if kind == "partner_favour" else "")
	var reward := 0.0 if kind != "own" or party.id == s.player.faction_id else _reward(party)
	var lines := _dismissal_lines(s)
	return {"ok": bool(res.get("ok", false)), "bloc_fall": 0.5 - bloc.loyalty,
		"party_fall": 0.5 + reward - party.loyalty, "new_lines": lines.size() - news,
		"named": String(lines.back()["fields"]["minister"]) == old.name if not lines.is_empty() else false,
		"favour_spent": Favours.live(s, bloc.id, Favours.OWED_TO_YOU).is_empty()}


func _test_dismissal_costs_the_bloc(t) -> void:
	var own := _dismissal("own")
	var partner := _dismissal("partner")
	var favoured := _dismissal("partner_favour")
	t.truth(own["ok"] and partner["ok"] and favoured["ok"], "sanity: all three dismissals are made")
	t.near(float(own["bloc_fall"]), CabinetActions.DISMISSAL_COST, EPS, "dismissing a minister of the same party costs its dominant bloc")
	t.near(float(own["party_fall"]), 0.0, EPS, "but not the party: its post stays with it")
	t.near(float(partner["bloc_fall"]), CabinetActions.DISMISSAL_COST, EPS, "a partner's minister dismissed: its bloc pays")
	t.near(float(partner["party_fall"]), CabinetActions.PARTY_CHANGE_COST, EPS, "and without a favour its party resents losing the post")
	t.near(float(favoured["bloc_fall"]), CabinetActions.DISMISSAL_COST, EPS, "with a favour called in, the bloc still pays")
	t.near(float(favoured["party_fall"]), 0.0, EPS, "but the party-level cost is waived")
	t.truth(bool(favoured["favour_spent"]), "and the favour is spent")
	for row in [own, partner, favoured]:
		t.equal(int(row["new_lines"]), 1, "each dismissal makes one minister_dismissed press line")
		t.truth(bool(row["named"]), "naming the minister")


static func _dismissal_lines(state: GameState) -> Array:
	return state.monthly_news.filter(func(item) -> bool: return String(item["key"]) == "minister_dismissed")


func _test_revolving_door(t) -> void:
	var s := _state()
	var own := CabinetActions._own_faction(s)
	_appoint_from(s, "Economy", own)
	s.player.approval = 0.5
	_appoint_from(s, "Economy", own)
	t.near(0.5 - s.player.approval, CabinetActions.REVOLVING_DOOR_APPROVAL, EPS, "dismissing a minister within the revolving-door months costs approval")
	s.campaign_meta["reshuffled_Economy"] = s.turn - CabinetActions.REVOLVING_DOOR_MONTHS
	s.player.approval = 0.5
	_appoint_from(s, "Economy", own)
	t.near(s.player.approval, 0.5, EPS, "after them, it costs none")
	var fresh := _state()
	fresh.player.approval = 0.5
	_appoint_from(fresh, "Economy", own)
	t.near(fresh.player.approval, 0.5, EPS, "nor does replacing the starting cabinet")


## The events sim keeps its own index of the catalogue, so it is cleared with it.
static func _use_content(content: Dictionary) -> void:
	ContentRepository._shipped_cache = content
	EventsSim._by_id = {}


## min and max of each figure over a long run, with tasks on or none. A minister
## holds one task, so with tasks each holds its portfolio's tasks in turn, a
## year each: every task runs, each for four years of the twelve.
static func _long_run(with_tasks: bool) -> Dictionary:
	var s := _state()
	s.player.political_capital = 1000.0
	var out := {}
	for i in range(LONG_RUN_MONTHS):
		if not s.domestic.pending_formation.is_empty():
			break
		if with_tasks and s.player.in_government:
			for portfolio in CabinetActions.CORE_PORTFOLIOS:
				var m := CabinetActions._minister_for(s, portfolio)
				var tasks := MinisterTasks.for_portfolio(portfolio)
				if m != null and not tasks.is_empty() and (i % 12 == 0 or m.task.is_empty()):
					var id := String(tasks[int(i / 12.0) % tasks.size()]["id"])
					MinisterTasks.set_task(s, portfolio, id, _target(s, id))
		NativeGameScript.next_month(s)
		var e := s.country.economy
		var figures := {"growth": e.growth_rate, "inflation": e.inflation, "unemployment": e.unemployment,
			"debt": e.public_debt_pct, "approval": s.player.approval}
		for k in figures:
			var lo_hi: Array = out.get(k, [INF, -INF])
			out[k] = [minf(float(lo_hi[0]), float(figures[k])), maxf(float(lo_hi[1]), float(figures[k]))]
	return out


func _test_long_run_bound(t) -> void:
	# Each figure's tolerance is the level of the task that moves it most directly.
	var tolerance := {"growth": "court_investors", "inflation": "price_watch", "unemployment": "jobs_drive",
		"debt": "chase_arrears", "approval": "keep_order"}
	var shipped := ContentRepository.load_all()
	var pinned := shipped.duplicate(true)
	var catalog: Dictionary = pinned["catalogs"]["events"]
	catalog["events"] = catalog["events"].filter(func(e: Dictionary) -> bool: return e["id"] in LONG_RUN_EVENTS)
	_use_content(pinned)
	var none := _long_run(false)
	var all := _long_run(true)
	_use_content(shipped)
	for k in tolerance:
		var tol := absf(float(MinisterTasks.LEVELS[tolerance[k]]))
		t.truth(float(all[k][0]) >= float(none[k][0]) - tol and float(all[k][1]) <= float(none[k][1]) + tol,
			"%s stays in its no-task range over %d months: [%.4f, %.4f] against [%.4f, %.4f]" % [k, LONG_RUN_MONTHS,
			all[k][0], all[k][1], none[k][0], none[k][1]])


func _initialize() -> void:
	var t = TestSupportScript.new()
	t.truth(not ContentRepository.load_all().has("error"), "content loads for minister task tests")
	_test_each_task_moves_its_figure(t)
	_test_the_watch_only_stops_warnings(t)
	_test_the_levels_are_the_engines(t)
	_test_each_task_holds_its_load(t)
	_test_an_overloaded_ministry_refuses(t)
	_test_government_only_and_ends(t)
	_test_read_model_and_save(t)
	_test_reward_once_per_party_per_term(t)
	_test_dismissal_costs_the_bloc(t)
	_test_revolving_door(t)
	_test_long_run_bound(t)
	quit(t.finish())
