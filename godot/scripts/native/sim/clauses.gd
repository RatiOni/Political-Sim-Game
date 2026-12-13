class_name Clauses
extends RefCounted
## Reusable bill clauses: additive effect fragments plus an ideology shift.
## Composition is pure and order-independent (ids are sorted), and the composed
## effects are stored on the Law, so repeal reverses exactly what passage applied.
## Loyalty keys are literal party ids, never roles (repeal resolves both the same way).

const MAX_PER_BILL := 3
const NUMERIC_KEYS := ["gdp_growth_delta", "unemployment_delta", "inflation_delta",
	"budget_revenue_delta", "budget_expenditure_delta", "one_time_debt_pct_delta"]
const DICT_KEYS := ["faction_loyalty_deltas", "faction_power_deltas"]


static func catalog() -> Array:
	var content := ContentRepository.load_all()
	return [] if content.has("error") else content.get("catalogs", {}).get("clauses", [])


static func find(id: String) -> Dictionary:
	for row in catalog():
		if String(row.get("id", "")) == id:
			return row
	return {}


static func applies_to(clause: Dictionary, law: Law) -> bool:
	var portfolios: Array = clause.get("portfolios", [])
	return portfolios.is_empty() or portfolios.has(law.portfolio)


static func reason(law: Law, ids: Array) -> String:
	if ids.size() > MAX_PER_BILL:
		return "A bill can carry at most %d clauses." % MAX_PER_BILL
	var seen := {}
	for id in ids:
		if seen.has(id):
			return "A clause can only be attached once."
		seen[id] = true
		var clause := find(String(id))
		if clause.is_empty():
			return "Unknown clause '%s'." % id
		if not applies_to(clause, law):
			return "%s does not fit a %s bill." % [clause.get("name", id), law.portfolio if law.portfolio != "" else "general"]
	return ""


static func pc_cost(ids: Array) -> float:
	var total := 0.0
	for id in ids:
		total += float(find(String(id)).get("pc_cost", 0.0))
	return total


static func compose(base: Law, ids: Array) -> Law:
	var law := Law.from_dict(base.to_dict())
	var sorted := ids.duplicate()
	sorted.sort()
	law.clause_ids.clear()
	for id in sorted:
		var clause := find(String(id))
		if clause.is_empty():
			continue
		law.clause_ids.append(String(id))
		var shift: Dictionary = clause.get("ideology", {})
		law.ideology_economic = clampf(law.ideology_economic + float(shift.get("economic", 0.0)), -1.0, 1.0)
		law.ideology_social = clampf(law.ideology_social + float(shift.get("social", 0.0)), -1.0, 1.0)
		var fragment: Dictionary = clause.get("effects", {})
		# Delivery-aware clauses can author source-linked institutional channels.
		if fragment.has("modifiers"):
			var modifiers: Array = law.effects.get("modifiers", []).duplicate(true)
			modifiers.append_array((fragment["modifiers"] as Array).duplicate(true))
			law.effects["modifiers"] = modifiers
		for key in NUMERIC_KEYS:
			if fragment.has(key):
				law.effects[key] = float(law.effects.get(key, 0.0)) + float(fragment[key])
		for key in DICT_KEYS:
			var merged: Dictionary = (law.effects.get(key, {}) as Dictionary).duplicate()
			var add: Dictionary = fragment.get(key, {})
			for faction_id in add:
				merged[faction_id] = float(merged.get(faction_id, 0.0)) + float(add[faction_id])
			law.effects[key] = merged
	return law


## Read-model rows for the drafting screen.
static func rows_for(law: Law) -> Array:
	var out: Array = []
	for clause in catalog():
		if applies_to(clause, law):
			out.append(String(clause["id"]))
	return out
