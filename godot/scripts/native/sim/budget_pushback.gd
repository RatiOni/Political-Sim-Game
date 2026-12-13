class_name BudgetPushback
extends RefCounted

## Groups push back on the split: a bloc that lives on a line loses loyalty each
## month that line is funded well below the split at the last 1 January, and
## wins a little back while it is funded well above.
const DEADBAND := 0.05
const RATE := 0.02
const RECOVERY := 0.5
## Pushback alone never drives a bloc's loyalty below this.
const FLOOR := 0.05

const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")


static func _weighted(state: GameState, wing_id: String, sign: float) -> float:
	var budget := BudgetSimScript.ensure_budget_state(state)
	var weights: Dictionary = BudgetSimScript.priorities().get(wing_id, {})
	var total := 0.0
	for line_id: String in weights:
		var was := float(budget.reference.get(line_id, 0.0))
		if was <= 0.0:
			continue
		total += float(weights[line_id]) * maxf(0.0, sign * (was - float(budget.shares.get(line_id, was))) / was - DEADBAND)
	return total


## How far below its reference the bloc's lines are, past the dead band.
static func pain(state: GameState, wing_id: String) -> float:
	return _weighted(state, wing_id, 1.0)


## How far above its reference the bloc's lines are, past the dead band.
static func gain(state: GameState, wing_id: String) -> float:
	return _weighted(state, wing_id, -1.0)


## One month, after the lines have eased. Government and opposition alike.
static func monthly(state: GameState) -> void:
	for faction in state.country.factions:
		for wing in faction.wings:
			var lost := RATE * pain(state, wing.id)
			var won := RECOVERY * RATE * gain(state, wing.id)
			if lost > 0.0:
				CauseLedger.set_value(state, wing, "loyalty", minf(wing.loyalty, maxf(wing.loyalty - lost, FLOOR)),
					CauseLedger.cause("refused", "budget_lost"))
			if won > 0.0:
				CauseLedger.set_value(state, wing, "loyalty", minf(1.0, wing.loyalty + won), CauseLedger.cause("gave", "budget_won"))
				Favours.budget_won(state, wing)
