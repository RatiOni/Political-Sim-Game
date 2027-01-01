extends SceneTree
## Trail slice 2a: the coalition deal is a commitment and each pivotal partner
## states one demand (S2-4 deal half, S2-9). Met earns loyalty; unmet draws a
## repair, withheld votes or a walk-out, by loyalty, never by chance.

const T = preload("res://scripts/native/testing/test_support.gd")
const E = preload("res://tests/native/test_events.gd")

const PARTNER := "social_democrats"
const EXTRA := "agrarian_union"


func _initialize() -> void:
	var t := T.new()
	_who_asks(t)
	_met(t)
	_withholds(t)
	_withholds_only_related(t)
	_repairs(t)
	_walks(t)
	_saves(t)
	quit(t.finish())


## A government of the player's party, the pivotal partner and a spare one.
static func _deal(loyalty: float) -> GameState:
	var state := E._state()
	for f in state.country.factions:
		f.in_coalition = f.id in [state.player.faction_id, PARTNER, EXTRA]
	state.country.faction(PARTNER).loyalty = loyalty
	var result := ElectionResult.new()
	result.turn = state.turn
	result.coalition_faction_ids.assign([state.player.faction_id, PARTNER, EXTRA])
	TrailDemands.open_deal(state, result)
	return state


static func _row(state: GameState) -> Dictionary:
	return state.trail.records.filter(func(r: Dictionary) -> bool: return String(r.kind) == "deal")[-1]


static func _demand(state: GameState) -> Dictionary:
	return _row(state).claim.demands[0]


static func _to_deadline(state: GameState) -> void:
	state.turn = int(_demand(state).deadline_turn)
	Trail.monthly(state)


func _who_asks(t) -> void:
	var state := _deal(0.3)
	var demands: Array = _row(state).claim.demands
	t.equal(demands.map(func(d: Dictionary) -> String: return String(d.faction_id)), [PARTNER], "only the pivotal partner states a demand; a spare partner states none")
	t.equal(String(demands[0].kind), "programme", "a partner already in the cabinet asks for a programme")
	t.equal(String(demands[0].region_id), TrailDemands._stronghold(state, PARTNER), "in its strongest region")
	t.equal(int(demands[0].deadline_turn), state.turn + TrailReactors.DEMAND_MONTHS, "with a deadline")
	var options := TrailDemands.for_coalition(state, [state.player.faction_id, PARTNER, EXTRA])
	t.equal(options.size(), 1, "the formation screen shows the same one demand")
	t.truth(String(options[0].if_unmet).contains("next bill that touches them"), "and says plainly what an unmet demand risks: a related bill, not any bill")
	t.truth(_row(state).claim.preview.any(func(r: Dictionary) -> bool: return String(r.text) == String(demands[0].if_unmet)), "the deal row says it too")
	state.ministers = state.ministers.filter(func(m: Minister) -> bool: return m.faction_id != PARTNER)
	t.equal(String(TrailDemands.demand_for(state, state.country.faction(PARTNER)).kind), "ministry", "a partner with no minister asks for one")
	var before = state.to_dict()["rng"]
	TrailDemands.for_coalition(state, [state.player.faction_id, PARTNER])
	Trail.monthly(state)
	t.equal(state.to_dict()["rng"], before, "demands draw no random numbers")


func _met(t) -> void:
	var state := _deal(0.3)
	BudgetSim.ensure_budget_state(state)
	MinistriesSim.ensure_ministries(state)
	var content := ContentRepository.load_all()
	var region := String(_demand(state).region_id)
	var started := false
	for o in RegionalProgramActions.options_for(state, region, content):
		if bool(o["eligible"]) and not started:
			started = bool(RegionalProgramActions.start(state, region, String(o["id"]), content).get("ok", false))
	t.truth(started, "sanity: a programme starts in %s" % region)
	var loyalty := state.country.faction(PARTNER).loyalty
	state.turn += 1
	Trail.monthly(state)
	t.equal(String(_demand(state).status), "met", "starting the programme meets the demand")
	t.near(state.country.faction(PARTNER).loyalty, loyalty + TrailReactors.DEMAND_MET_LOYALTY, 1e-9, "and the partner's loyalty rises once")
	t.near(float(_row(state).reading.share), 1.0, 1e-9, "the deal reads fully kept")
	state.turn += 1
	Trail.monthly(state)
	t.near(state.country.faction(PARTNER).loyalty, loyalty + TrailReactors.DEMAND_MET_LOYALTY, 1e-9, "and only once")


func _withholds(t) -> void:
	var state := _deal(0.3)
	state.player.political_capital = 200.0
	LawActions.propose(state, "minimum_wage_act")
	var before := _votes_for(state)
	t.truth(before > 0, "sanity: the partner would vote for the wage law (%d)" % before)
	_to_deadline(state)
	t.equal(String(_demand(state).status), "withholding", "unmet, a partner of middling loyalty withholds its votes")
	t.equal(_votes_for(state), 0, "and the law desk's vote preview shows it voting against")
	LawActions.vote(state)
	t.equal(String(_demand(state).status), "withheld", "the withheld votes are spent on that one bill")
	t.equal(TrailDemands.withholding(state), [] as Array[String], "and the next bill gets them back")
	t.truth(state.country.faction(PARTNER).in_coalition, "it stays in the coalition")


## Review S9: a partner withholds only on a related bill (one that moves its
## loyalty). An unrelated bill is voted as usual and the grievance waits.
func _withholds_only_related(t) -> void:
	var state := _deal(0.3)
	state.player.political_capital = 200.0
	_to_deadline(state)
	t.equal(String(_demand(state).status), "withholding", "sanity: the partner is withholding")
	var land := LawActions.catalog_laws().filter(func(l: Law) -> bool: return l.id == "land_reform_act")[0] as Law
	var wage := LawActions.catalog_laws().filter(func(l: Law) -> bool: return l.id == "minimum_wage_act")[0] as Law
	t.truth(not TrailDemands.related(land, PARTNER) and TrailDemands.related(wage, PARTNER), "land reform does not touch the partner; the wage law does")
	t.equal(TrailDemands.withholding(state, land), [] as Array[String], "an unrelated bill is not withheld")
	t.equal(TrailDemands.withholding(state, wage), [PARTNER] as Array[String], "a related bill is")
	LawActions.propose(state, "land_reform_act")
	LawActions.vote(state)
	t.equal(String(_demand(state).status), "withholding", "voting an unrelated bill spends nothing")
	LawActions.propose(state, "minimum_wage_act")
	t.equal(_votes_for(state), 0, "the next related bill is withheld")


static func _votes_for(state: GameState) -> int:
	for row in LawActions.projection(state, state.pending_law)["breakdown"]:
		if String(row["faction_id"]) == PARTNER:
			return int(row["votes_for"])
	return -1


func _repairs(t) -> void:
	var state := _deal(0.5)
	_to_deadline(state)
	t.equal(String(_demand(state).status), "repair", "a loyal partner asks for a repair first")
	t.equal(int(_demand(state).deadline_turn), state.turn + TrailReactors.REPAIR_MONTHS, "with a shorter deadline")
	_to_deadline(state)
	t.equal(String(_demand(state).status), "withholding", "unmet again, it withholds")


func _walks(t) -> void:
	var state := _deal(0.05)
	_to_deadline(state)
	var row := _row(state)
	t.equal(String(_demand(state).status), "walked", "a disloyal partner walks out")
	t.truth(not state.country.faction(PARTNER).in_coalition, "and leaves the coalition")
	t.truth(not state.ministers.any(func(m: Minister) -> bool: return m.faction_id == PARTNER), "taking its ministers with it")
	t.equal(String(row.status), "broken", "the deal is broken")
	var kept := _deal(0.9)
	kept.country.faction(EXTRA).in_coalition = false
	kept.turn += 1
	Trail.monthly(kept)
	t.equal(String(_row(kept).status), "broken", "any partner leaving breaks the deal")


func _saves(t) -> void:
	var state := _deal(0.3)
	var copy := GameState.from_dict(state.to_dict())
	t.equal(_row(copy).claim.demands, _row(state).claim.demands, "demands survive a reload")
	var fresh := E._state()
	t.equal(TrailDemands.withholding(fresh), [] as Array[String], "a game with no deal has no demands")
