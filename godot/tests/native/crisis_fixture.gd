extends RefCounted

## Shared by the slice 4 tests. Nothing here is production code.


static func state(seed: int = 424242, role: String = "government") -> GameState:
	var made: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {
		"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": role, "seed": seed})
	made.rng = SimRng.from_seed(seed)
	BudgetSim.ensure_budget_state(made)
	ForeignSim.ensure(made)
	return made


## A standing feud, as WorldSim.update_arcs would hold it.
static func feud(state: GameState, a: String, b: String) -> void:
	state.world_arcs[WorldSim.arc_key(a, b)] = "feud"
	for pair in [[a, b], [b, a]]:
		var from := state.world_country(String(pair[0]))
		if from != null and from.relations.has(String(pair[1])):
			(from.relations[String(pair[1])] as Country.BilateralRelation).score = -1.0


## A bare open crisis: no effects, no words, no backers.
static func open(state: GameState, kind: String, a: String, b: String) -> Dictionary:
	state.foreign.crisis_seq += 1
	var row := ForeignState.new_crisis("crisis:%d" % state.foreign.crisis_seq, kind, a, b, state.turn)
	state.foreign.crises.append(row)
	return row


static func defection(country_id: String, from: String, to: String, cause: String = "offer") -> Dictionary:
	return {"id": "defection:1", "country_id": country_id, "from": from, "to": to, "cause": cause,
		"turn": 30, "day_index": 900, "date_text": "3 Jul", "leader": "Leader", "statement": "Said."}
