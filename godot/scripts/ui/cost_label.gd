class_name CostLabel
extends RefCounted

## One price per action, in the currency that pays for it: `12 PC`, or
## `Interior workload +12%`. Rows from before the three currencies carried a
## `pc_cost`, which still reads as capital. A free action shows no price.

static func text(row: Dictionary) -> String:
	var currency := String(row.get("currency", "pc"))
	if currency == "ministry":
		var added := float(row.get("added_load", 0.0))
		if is_zero_approx(added):
			return ""
		# Where the engine says what the ministry's share of capacity becomes,
		# say that: the unit of the capacity gauge above, not a bare "+0.10"
		# (review of 8294f68).
		if row.has("load_after"):
			return "%s to %d%% of capacity" % [PortfolioName.of(row.get("portfolio", "")), roundi(float(row["load_after"]) * 100.0)]
		return "%s workload %+d%%" % [PortfolioName.of(row.get("portfolio", "")), roundi(added * 100.0)]
	var cost := float(row.get("cost", row.get("pc_cost", 0.0)))
	if is_zero_approx(cost):
		return ""
	return "%s PC" % _amount(cost)


## `Label — 12 PC`, or just `Label` when the action is free.
static func with(label: String, row: Dictionary) -> String:
	var price := text(row)
	return label if price == "" else "%s — %s" % [label, price]


static func _amount(cost: float) -> String:
	return "%.0f" % cost if is_equal_approx(cost, roundf(cost)) else "%.1f" % cost
