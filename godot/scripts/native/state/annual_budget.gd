class_name AnnualBudget
extends RefCounted

## The running budget: `targets` (what the government wants, summing to 1),
## `shares` (what each line gets now, as a share of the pool; sums to <= 1
## while a cut outpaces a rise), `allocations` (shares x pool, in M).
## A historical budget carries only `spending_level`.

var year: int
var allocations: Dictionary = {}
var targets: Dictionary = {}
var shares: Dictionary = {}
## The split as it stood at the last 1 January; a cut is measured against it.
var reference: Dictionary = {}
var locks: Dictionary = {}
var spending_level: float = 0.0
var level_actual: float = 0.0
var status: String = "draft"
var source: String = "inherited"
var proposed_by: String = ""
var proposed_turn: int = -1
var forecast_revenue: float = 0.0
var supplements: Dictionary = {}


func expenditure() -> float:
	var keys := allocations.keys()
	keys.sort()
	var total := 0.0
	for key in keys:
		total += float(allocations[key])
	return total


func portfolio_supplement(portfolio: String) -> float:
	return float(supplements.get(portfolio, 0.0))


func to_dict() -> Dictionary:
	return {
		"year": year,
		"allocations": allocations.duplicate(true),
		"targets": targets.duplicate(true),
		"shares": shares.duplicate(true),
		"reference": reference.duplicate(true),
		"locks": locks.duplicate(true),
		"spending_level": spending_level,
		"level_actual": level_actual,
		"status": status,
		"source": source,
		"proposed_by": proposed_by,
		"proposed_turn": proposed_turn,
		"forecast_revenue": forecast_revenue,
		"supplements": supplements.duplicate(true),
	}


static func _dict_field(data: Dictionary, key: String) -> Dictionary:
	var value: Variant = data.get(key, {})
	return (value as Dictionary).duplicate(true) if value is Dictionary else {}


static func from_dict(data: Dictionary) -> AnnualBudget:
	if not (data is Dictionary):
		push_error("AnnualBudget.from_dict: expected a Dictionary, got %s" % [data])
		return null
	var b := AnnualBudget.new()
	b.year = GameState._int_field(data, "year", 0)
	b.allocations = _dict_field(data, "allocations")
	b.targets = _dict_field(data, "targets")
	b.shares = _dict_field(data, "shares")
	b.reference = _dict_field(data, "reference")
	b.locks = _dict_field(data, "locks")
	b.spending_level = float(data.get("spending_level", 0.0))
	b.level_actual = float(data.get("level_actual", b.spending_level))
	b.status = String(data.get("status", "draft"))
	b.source = String(data.get("source", "inherited"))
	b.proposed_by = String(data.get("proposed_by", ""))
	b.proposed_turn = GameState._int_field(data, "proposed_turn", -1)
	b.forecast_revenue = float(data.get("forecast_revenue", 0.0))
	var supplements_data: Variant = data.get("supplements", {})
	if data.has("supplements") and not (supplements_data is Dictionary):
		push_error("AnnualBudget.from_dict: malformed 'supplements', expected a Dictionary, got %s" % [supplements_data])
		return null
	b.supplements = supplements_data.duplicate(true)
	return b
