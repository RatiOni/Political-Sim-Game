class_name BudgetEffects
extends RefCounted

## What a change in a line's share does to real people, in numbers.

## A line's share must move this many points in a month to be reported.
const MIN_POINTS := 0.5
## The same pass-through as HouseholdsSim gives welfare into income.
const PASS_THROUGH := 0.38
const PASS_THROUGH_GROUPS := ["pensioners", "insecure_households"]

const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")


static func _catalogs() -> Dictionary:
	return ContentRepositoryScript.load_all().get("catalogs", {})


## The share of the country's people in this group, over all regions.
static func national_share(state: GameState, group_id: String) -> float:
	if state.country == null or state.country.id != "ardenia":
		return 0.0
	# From the catalogue, so it reads the same before the households are seeded.
	var total := 0.0
	var shares: Dictionary = _catalogs().get("household_groups", {}).get("regional_shares", {})
	for rid: String in shares:
		if state.regions.has(rid):
			total += RegionsSim.population_weight(state, rid) * float(shares[rid].get(group_id, 0.0))
	return total



## Change in a line's money against its opening norm for each unit of share.
static func _ratio_per_share(state: GameState, line_id: String, catalogs: Dictionary, level: float) -> float:
	var norm_total := state.country.economy.expected_primary_spending()
	if norm_total <= 0.0:
		norm_total = state.active_budget.expenditure()
	var catalogue_share := 0.0
	for line: Dictionary in catalogs.get("budget", {}).get("envelopes", []):
		if String(line["id"]) == line_id:
			catalogue_share = float(line["share"])
	if norm_total <= 0.0 or catalogue_share <= 0.0:
		return 0.0
	return BudgetSimScript.pool(state, level) / (norm_total * catalogue_share)


## What moving `line_id` from one share to another does: {line_id, points,
## direction, groups: [{group_id, people, income_pct}]}. The groups are the ones
## the line reaches, those with the largest income change first.
static func entry(state: GameState, line_id: String, from_share: float, to_share: float,
		level: float = -1.0) -> Dictionary:
	var catalogs := _catalogs()
	var pool_level := state.active_budget.level_actual if level < 0.0 else level
	var delta_ratio := (to_share - from_share) * _ratio_per_share(state, line_id, catalogs, pool_level)
	var reach: Dictionary = catalogs.get("budget", {}).get("reach", {}).get(line_id, {})
	var definitions := {}
	for definition: Dictionary in catalogs.get("household_groups", {}).get("groups", []):
		definitions[String(definition["id"])] = definition
	var groups: Array = []
	for group_id: String in reach:
		var weight := float(reach[group_id])
		var people := int(round(float(state.country.population) * national_share(state, group_id) * weight))
		if people <= 0 or not definitions.has(group_id):
			continue
		var income := 0.0
		if line_id in HouseholdsSim.WELFARE_LINES and group_id in PASS_THROUGH_GROUPS:
			income = delta_ratio * weight * float(definitions[group_id]["welfare_dependence"]) * PASS_THROUGH * 100.0
		groups.append({"group_id": group_id, "people": people, "income_pct": income})
	groups.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if absf(float(a["income_pct"])) != absf(float(b["income_pct"])):
			return absf(float(a["income_pct"])) > absf(float(b["income_pct"]))
		return int(a["people"]) > int(b["people"]))
	var points := (to_share - from_share) * 100.0
	return {"line_id": line_id, "points": absf(points), "direction": "up" if points > 0.0 else "down", "groups": groups}


## One entry for every line whose actual share moved at least MIN_POINTS since
## `before_shares`, the biggest move first.
static func report(state: GameState, before_shares: Dictionary) -> Array:
	var out: Array = []
	if state.active_budget == null:
		return out
	for line_id: String in state.active_budget.shares:
		var now := float(state.active_budget.shares[line_id])
		var was := float(before_shares.get(line_id, now))
		if absf(now - was) * 100.0 >= MIN_POINTS - 1e-9:
			out.append(entry(state, line_id, was, now))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["points"]) > float(b["points"]))
	return out


## Puts each month's moves on the wire and returns the largest one for the digest.
## A move with no income effect has nothing plain to say, so it stays off the wire.
static func announce(state: GameState, changes: Array) -> String:
	var catalogs := _catalogs()
	var names := {}
	for definition: Dictionary in catalogs.get("household_groups", {}).get("groups", []):
		names[String(definition["id"])] = String(definition["name"]).to_lower()
	var labels := {}
	for line: Dictionary in BudgetSimScript.lines():
		labels[String(line["id"])] = String(line["name"])
	var largest := ""
	for change: Dictionary in changes:
		if change["groups"].is_empty() or snappedf(absf(float(change["groups"][0]["income_pct"])), 0.1) == 0.0:
			continue
		var group: Dictionary = change["groups"][0]
		var points := maxi(1, roundi(float(change["points"])))
		var text := Voice.say(state, "budget_change", {"line": labels.get(change["line_id"], change["line_id"]),
			"direction": change["direction"], "points": "%d point%s" % [points, "" if points == 1 else "s"],
			"income": "%.1f" % absf(float(group["income_pct"])), "people": _thousands(int(group["people"])),
			"group": names.get(group["group_id"], group["group_id"])})
		if largest == "":
			largest = text
	return largest


## What this month's movement on a line will do, for the line's hover:
## {reaches, does, annoys, effects: [{label, text, tone}]}. The numbers come
## from the same entry() the next month's report uses, over the same move.
static func hover(state: GameState, line_id: String) -> Dictionary:
	var catalogs := _catalogs()
	var budget := state.active_budget
	var out := {"reaches": [], "does": "", "annoys": [], "effects": []}
	for line: Dictionary in BudgetSimScript.lines():
		if String(line["id"]) == line_id:
			out["does"] = String(line["body"])
	var names := {}
	for definition: Dictionary in catalogs.get("household_groups", {}).get("groups", []):
		names[String(definition["id"])] = String(definition["name"])
	for group_id: String in catalogs.get("budget", {}).get("reach", {}).get(line_id, {}):
		if names.has(group_id) and national_share(state, group_id) > 0.0 \
				and float(catalogs["budget"]["reach"][line_id][group_id]) > 0.0:
			out["reaches"].append(names[group_id])
	var priorities := BudgetSimScript.priorities()
	for faction in state.country.factions:
		for wing in faction.wings:
			if float(priorities.get(wing.id, {}).get(line_id, 0.0)) > 0.0:
				out["annoys"].append(wing.name)
	if budget == null:
		return out
	var from_share := float(budget.shares.get(line_id, 0.0))
	var to_share := BudgetSimScript.ease_toward(from_share, float(budget.targets.get(line_id, from_share)), BudgetSimScript.SNAP_SHARE)
	if absf(to_share - from_share) * 100.0 < MIN_POINTS - 1e-9:
		return out
	var level := BudgetSimScript.ease_toward(budget.level_actual, budget.spending_level, BudgetSimScript.SNAP_LEVEL)
	var moved := entry(state, line_id, from_share, to_share, level)
	for group: Dictionary in moved["groups"]:
		var income := float(group["income_pct"])
		var up: bool = income > 0.0 if income != 0.0 else moved["direction"] == "up"
		var text := "%s people" % _thousands(int(group["people"]))
		if income != 0.0:
			text += ", income %s%.1f%%" % ["+" if income > 0.0 else "-", absf(income)]
		out["effects"].append({"label": names.get(String(group["group_id"]), String(group["group_id"])),
			"text": text, "tone": "good" if up else "bad"})
	return out


static func _thousands(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits[i]
	return out


const SECURITY_LINES := ["police", "courts"]
const SECURITY_WEIGHT := 0.02
const SECURITY_CAP := 0.05


## Police and courts money against the rest of the domestic budget, so a rising
## or falling total (felt through welfare and works already) is not counted
## twice and hands-off play stays at exactly 1.
static func security_ratio(state: GameState) -> float:
	if state.active_budget == null:
		return 1.0
	var catalogs := _catalogs()
	var overall: float = HouseholdsSim._lines_ratio(state, HouseholdsSim.DOMESTIC_LINES, catalogs)
	return HouseholdsSim._lines_ratio(state, SECURITY_LINES, catalogs) / maxf(0.01, overall)


## What thin (or thick) policing adds to every region's pressure target.
static func security_pressure(state: GameState) -> float:
	return clampf((1.0 - security_ratio(state)) * SECURITY_WEIGHT, -SECURITY_CAP, SECURITY_CAP)
