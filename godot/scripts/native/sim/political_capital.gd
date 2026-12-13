class_name PoliticalCapital
extends RefCounted

const BASE_REGEN := 5.0
const MIN_REGEN := 1.0
const SOFT_LIMIT := 80.0
const ABSOLUTE_LIMIT := 140.0
const ABOVE_SOFT_REGEN_FACTOR := 0.25
const PC_UPKEEP_LAW := 0.9
## A player law costs upkeep only while it beds in; afterwards it is settled.
## Treaties and sanctions are paid in diplomatic standing, not here.
const SETTLE_MONTHS := 12

static func _unsettled(state: GameState) -> Array[Law]:
	var out: Array[Law] = []
	for law in state.enacted_laws:
		if law.proposed_by == state.player.faction_id and state.turn - law.enacted_turn < SETTLE_MONTHS:
			out.append(law)
	return out

static func upkeep(state: GameState) -> Dictionary:
	return {"laws": _unsettled(state).size() * PC_UPKEEP_LAW}

static func unsettled_laws(state: GameState) -> Array:
	var out: Array = []
	for law in _unsettled(state):
		out.append({"name": law.name, "settles_turn": law.enacted_turn + SETTLE_MONTHS})
	return out

## Snapshot contract: {value, gain, breakdown: {base, terms}, unsettled_laws}.
static func breakdown(state: GameState) -> Dictionary:
	var preview := regeneration_preview(state)
	return {"value": state.player.political_capital, "gain": float(preview["regen"]),
		"breakdown": {"base": BASE_REGEN, "terms": {"mandate": preview["mandate"],
			"coalition": preview["coalition"], "stability": preview["stability"],
			"laws in their first year": -float(preview["commitments"])}},
		"unsettled_laws": unsettled_laws(state)}

static func _total_upkeep(state: GameState) -> float:
	var total := 0.0
	for value in upkeep(state).values():
		total += float(value)
	return total

static func regeneration_preview(state: GameState) -> Dictionary:
	var coalition_loyalty := 0.0
	var members := 0
	for faction in state.country.factions:
		if faction.in_coalition:
			coalition_loyalty += faction.loyalty
			members += 1
	if members > 0:
		coalition_loyalty /= float(members)
	var mandate := (state.player.approval - 0.5) * 6.0
	var coalition := coalition_loyalty * 3.0
	var stability := (state.stability_value - 0.5) * 4.0
	var commitments := _total_upkeep(state)
	var raw := BASE_REGEN + mandate + coalition + stability - commitments
	var normal_regen := maxf(MIN_REGEN, raw)
	var factor := ABOVE_SOFT_REGEN_FACTOR if state.player.political_capital >= SOFT_LIMIT else 1.0
	return {"base": BASE_REGEN, "mandate": mandate, "coalition": coalition,
		"stability": stability, "commitments": commitments, "raw": raw,
		"soft_limit_factor": factor, "regen": normal_regen * factor,
		"soft_limited": factor < 1.0}

static func regenerate(state: GameState) -> void:
	var preview := regeneration_preview(state)
	state.player.political_capital = minf(ABSOLUTE_LIMIT,
		state.player.political_capital + float(preview["regen"]))