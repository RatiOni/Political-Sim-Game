class_name EffectBundle
extends RefCounted


const ROLE_AXIS := {
	"@labour": ["economic", -1.0],
	"@business": ["economic", 1.0],
	"@nationalist": ["social", -1.0],
	"@reform": ["social", 1.0],
	"@agrarian": [],
	"@establishment": [],
}


static func resolve_faction(state: GameState, key: String) -> Faction:
	if not key.begins_with("@"):
		for f in state.country.factions:
			if f.id == key:
				return f
		return null
	var axis: Array = ROLE_AXIS.get(key, [])
	var best: Faction = null
	var best_score := -INF
	for f in state.country.factions:
		if f.role != key:
			continue
		var score := _axis_score(f, axis) if not axis.is_empty() else float(f.seats)
		if score > best_score:
			best = f
			best_score = score
	if best != null or axis.is_empty():
		return best
	for f in state.country.factions:
		var score := _axis_score(f, axis)
		if score > 0.0 and score > best_score:
			best = f
			best_score = score
	return best


static func _axis_score(f: Faction, axis: Array) -> float:
	if axis.is_empty() or f.ideology == null:
		return 0.0
	var value: float = f.ideology.economic if axis[0] == "economic" else f.ideology.social
	return value * float(axis[1])


## Undoes the lasting structural part of apply() (repeal). Current values are left
## to converge on the restored structure; one-time debt is not refunded.
static func reverse_structural(state: GameState, effects: Dictionary) -> void:
	var economy := state.country.economy
	var growth := float(effects.get("gdp_growth_delta", 0.0))
	economy.structural_growth_offset -= growth
	economy.structural_growth_rate -= growth
	economy.structural_unemployment = clampf(economy.structural_unemployment - float(effects.get("unemployment_delta", 0.0)), 0.0, 1.0)
	economy.structural_inflation -= float(effects.get("inflation_delta", 0.0))
	economy.structural_revenue -= float(effects.get("budget_revenue_delta", 0.0))
	economy.law_expenditure -= float(effects.get("budget_expenditure_delta", 0.0))


static func apply(state: GameState, effects: Dictionary, source: String, source_id: String, lasting := true) -> void:
	var economy := state.country.economy
	var growth := float(effects.get("gdp_growth_delta", 0.0))
	var unemployment := float(effects.get("unemployment_delta", 0.0))
	var inflation := float(effects.get("inflation_delta", 0.0))
	var revenue := float(effects.get("budget_revenue_delta", 0.0))
	var expenditure := float(effects.get("budget_expenditure_delta", 0.0))
	if lasting:
		economy.structural_growth_offset += growth
	economy.structural_growth_rate += growth
	economy.growth_rate += growth
	economy.structural_unemployment = clampf(economy.structural_unemployment + unemployment, 0.0, 1.0)
	economy.unemployment = clampf(economy.unemployment + unemployment, 0.0, 1.0)
	economy.structural_inflation += inflation
	economy.inflation += inflation
	economy.structural_revenue += revenue
	economy.law_expenditure += expenditure
	economy.budget.revenue += revenue
	economy.budget.expenditure += expenditure
	economy.public_debt_pct = maxf(0.0, economy.public_debt_pct +
		float(effects.get("one_time_debt_pct_delta", 0.0)))

	var loyalty: Dictionary = effects.get("faction_loyalty_deltas", {})
	# A situation's choice reads as how it ended; a passed law as a vote.
	var from_event := source_id.begins_with("event:")
	var why := CauseLedger.cause("event" if from_event else "vote", "event_effect" if from_event else "law_effect", source_id, source)
	for key in loyalty:
		var faction := resolve_faction(state, String(key))
		if faction != null:
			CauseLedger.shift(state, faction, "loyalty", float(loyalty[key]), why)
	var power: Dictionary = effects.get("faction_power_deltas", {})
	for key in power:
		var faction := resolve_faction(state, String(key))
		if faction != null:
			faction.power = clampf(faction.power + float(power[key]), 0.0, 1.0)

	for raw in effects.get("modifiers", []):
		if raw is Dictionary:
			state.modifiers.append(_modifier_from(raw, source, source_id))


static func _modifier_from(raw: Dictionary, source: String, source_id: String) -> Modifier:
	var modifier := Modifier.new()
	modifier.id = String(raw.get("id", ""))
	modifier.source = String(raw.get("source", source))
	modifier.target = String(raw.get("target", ""))
	modifier.magnitude = float(raw.get("magnitude", 0.0))
	modifier.onset_delay = int(raw.get("onset_delay", 0))
	modifier.ramp_duration = int(raw.get("ramp_duration", 1))
	modifier.hold_duration = -1 if raw.get("hold_duration", null) == null else int(raw["hold_duration"])
	modifier.decay_duration = int(raw.get("decay_duration", 0))
	modifier.age = int(raw.get("age", 0))
	modifier.source_id = source_id
	modifier.portfolio = "" if raw.get("portfolio", null) == null else String(raw["portfolio"])
	modifier.institutional = bool(raw.get("institutional", true))
	return modifier
