class_name BudgetSim
extends RefCounted

## How far the spending level can go. It is set live; the easing below is its
## only rate limit.
const MIN_TOTAL_FACTOR := 0.15
const MAX_TOTAL_FACTOR := 3.0
const LEVEL_STEP := 0.01
## No single line may be dragged above this share of the pool. The
## page's scale (BudgetLineBar.SCALE) matches it.
const MAX_LINE_SHARE := 0.40
## Weight of a pensioner against one person's health or welfare cost in the
## starting split of Health and Welfare. A tuning guess.
const PENSION_HEAD_COST := 3.5
const SHARE_STEP := 0.001
## Each month a line (and the level) closes this fraction of its gap.
## Cuts are faster than rises. The 12-year tests tune these two.
const EASE_UP := 0.25
const EASE_DOWN := 0.50
## A move "shows" once this fraction of its gap is left: 5 months up, 2 down.
const SHOWN_RESIDUAL := 0.25
const SNAP_SHARE := 0.0005
const SNAP_LEVEL := 0.0005

const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")

const AI_RIGHT_TILT := {"state_administration": -0.02, "industry_and_jobs": -0.04,
	"healthcare": -0.03, "pensions": -0.03, "social_support": -0.03}
const AI_LEFT_TILT := {"education": 0.03, "healthcare": 0.04, "pensions": 0.04,
	"social_support": 0.04, "industry_and_jobs": 0.03}


static func lines() -> Array:
	var catalogs: Dictionary = ContentRepositoryScript.load_all().get("catalogs", {})
	var found: Variant = catalogs.get("budget", {}).get("envelopes", [])
	return found if found is Array else []


static func line_ids() -> Array[String]:
	var out: Array[String] = []
	for line: Dictionary in lines():
		out.append(String(line["id"]))
	return out


## Which lines each bloc lives on: {wing_id: {line_id: weight}}.
static func priorities() -> Dictionary:
	var catalogs: Dictionary = ContentRepositoryScript.load_all().get("catalogs", {})
	var found: Variant = catalogs.get("budget", {}).get("priorities", {})
	return found if found is Dictionary else {}


static func start_shares() -> Dictionary:
	var out := {}
	for line: Dictionary in lines():
		out[String(line["id"])] = float(line["share"])
	return out


## What the twelve lines divide: the level's share of revenue, less the
## interest that comes off the top, plus the spending laws have added.
static func pool(state: GameState, level: float) -> float:
	var econ := state.country.economy
	return maxf(0.0, level * econ.budget.revenue - econ.debt_service + econ.law_expenditure)


static func level_for_total(econ: Economy, total: float) -> float:
	if econ.budget == null or econ.budget.revenue <= 0.0:
		return 1.0
	return clampf((total + econ.debt_service - econ.law_expenditure) / econ.budget.revenue,
		MIN_TOTAL_FACTOR, MAX_TOTAL_FACTOR)


static func ease_toward(actual: float, target: float, snap: float) -> float:
	var gap := target - actual
	if absf(gap) <= snap:
		return target
	return actual + gap * (EASE_UP if gap > 0.0 else EASE_DOWN)


static func months_to_show(up: bool) -> int:
	var fraction := EASE_UP if up else EASE_DOWN
	return ceili(log(SHOWN_RESIDUAL) / log(1.0 - fraction) - 1e-9)


## Months until a gap closes completely (the last month snaps).
static func months_to_settle(gap: float) -> int:
	var size := absf(gap)
	if size <= SNAP_SHARE:
		return 0
	var fraction := EASE_UP if gap > 0.0 else EASE_DOWN
	return maxi(0, ceili(log(SNAP_SHARE / size) / log(1.0 - fraction) - 1e-9)) + 1


## The new targets after `id` is dragged to `share`: the unlocked others give
## way in proportion, so the total stays 1, and none passes MAX_LINE_SHARE.
## Returns a new dictionary. A locked line, or one with nothing free to give
## way, returns the targets unchanged.
static func with_target(targets: Dictionary, locks: Dictionary, id: String, share: float) -> Dictionary:
	var out := targets.duplicate()
	if not targets.has(id) or locks.get(id, false):
		return out
	var locked_sum := 0.0
	var free: Array[String] = []
	for key: String in targets:
		if key == id:
			continue
		if locks.get(key, false):
			locked_sum += float(targets[key])
		else:
			free.append(key)
	if free.is_empty():
		return out
	var room := 1.0 - locked_sum
	var lowest := maxf(0.0, room - float(free.size()) * MAX_LINE_SHARE)
	var highest := minf(MAX_LINE_SHARE, room)
	if lowest > highest:
		return out
	var wanted := clampf(snappedf(share, SHARE_STEP), lowest, highest)
	out[id] = wanted
	var given := _give_way(targets, free, room - wanted)
	for key in given:
		out[key] = given[key]
	return out


## Shares `amount` over `lines` in proportion to their targets; a line that
## would pass the cap stops there and the excess goes to the rest.
static func _give_way(targets: Dictionary, lines: Array[String], amount: float) -> Dictionary:
	var out := {}
	var open := lines.duplicate()
	var left := amount
	while not open.is_empty():
		var weight := 0.0
		for key in open:
			weight += float(targets[key])
		var even := weight <= 1e-12
		var capped: Array[String] = []
		for key in open:
			var part := left / float(open.size()) if even else float(targets[key]) * left / weight
			if part > MAX_LINE_SHARE:
				capped.append(key)
		if capped.is_empty():
			for key in open:
				out[key] = left / float(open.size()) if even else float(targets[key]) * left / weight
			break
		for key in capped:
			out[key] = MAX_LINE_SHARE
			left -= MAX_LINE_SHARE
			open.erase(key)
	return out


static func ensure_budget_state(state: GameState) -> AnnualBudget:
	if state.active_budget == null:
		state.active_budget = _opening_budget(state)
	if state.active_budget.reference.is_empty():
		state.active_budget.reference = state.active_budget.shares.duplicate()
	return state.active_budget


static func _opening_budget(state: GameState) -> AnnualBudget:
	var econ := state.country.economy
	var shares := start_shares()
	var total := maxf(0.0, econ.structural_expenditure)
	var b := AnnualBudget.new()
	b.year = state.year
	b.status = "active"
	b.source = "inherited"
	b.forecast_revenue = econ.budget.revenue
	b.targets = shares.duplicate()
	b.shares = shares.duplicate()
	for id in shares:
		b.allocations[id] = total * float(shares[id])
	b.spending_level = level_for_total(econ, total)
	b.level_actual = b.spending_level
	return b


## One month: the level and every line close their gap, then money follows.
## Called first in the close, so ministries and households read this month's.
static func monthly(state: GameState) -> void:
	var b := ensure_budget_state(state)
	b.forecast_revenue = state.country.economy.budget.revenue
	b.level_actual = ease_toward(b.level_actual, b.spending_level, SNAP_LEVEL)
	for id: String in b.targets:
		b.shares[id] = ease_toward(float(b.shares.get(id, 0.0)), float(b.targets[id]), SNAP_SHARE)
	_spend_no_more_than_the_pool(b)
	var total := pool(state, b.level_actual)
	for id: String in b.shares:
		b.allocations[id] = total * float(b.shares[id])
	BudgetPushback.monthly(state)


## A sliver gained snaps in at once while the line cut for it is still half way,
## which spends past the pool and a save refuses it: the cut lines give up the
## excess, so a small cut simply arrives early.
static func _spend_no_more_than_the_pool(b: AnnualBudget) -> void:
	var excess := -1.0
	var leaving := 0.0
	for id: String in b.shares:
		excess += float(b.shares[id])
		leaving += maxf(0.0, float(b.shares[id]) - float(b.targets.get(id, 0.0)))
	if excess <= 1e-6 or leaving <= 0.0:
		return
	# Never more than the whole gap, or rounding can leave a line just below zero.
	var part := minf(1.0, excess / leaving)
	for id: String in b.shares:
		b.shares[id] = float(b.shares[id]) - maxf(0.0, float(b.shares[id]) - float(b.targets.get(id, 0.0))) * part


static func process_fiscal_year(state: GameState) -> void:
	var active := ensure_budget_state(state)
	if state.month == 1 and active.year < state.year:
		_open_fiscal_year(state, active)
	var before := active.shares.duplicate()
	monthly(state)
	# The month's moves in numbers, for the wire and the report to read.
	var changes := BudgetEffects.report(state, before)
	if changes.is_empty():
		state.campaign_meta.erase("budget_changes")
		state.campaign_meta.erase("budget_change_note")
	else:
		state.campaign_meta["budget_changes"] = changes
		state.campaign_meta["budget_change_note"] = BudgetEffects.announce(state, changes)


static func _open_fiscal_year(state: GameState, active: AnnualBudget) -> void:
	active.year = state.year
	active.reference = active.shares.duplicate()
	if not state.player.in_government:
		enact_ai_budget(state)


static func enact_ai_budget(state: GameState) -> void:
	var active := ensure_budget_state(state)
	active.targets = ai_targets(state)
	# L7: a movement line the AI met holds its share through the reversal window.
	for floor_row: Dictionary in MovementsSim.ai_line_floors(state):
		if float(active.targets.get(floor_row.id, 0.0)) < float(floor_row.share):
			active.targets = with_target(active.targets, {}, String(floor_row.id), float(floor_row.share))
	active.source = "government_ai"


static func ai_targets(state: GameState) -> Dictionary:
	var active := ensure_budget_state(state)
	var economic := 0.0
	var social := 0.0
	for f in state.country.factions:
		if f.id == state.ruling_faction_id:
			economic = f.ideology.economic
			social = f.ideology.social
			break
	var changes := {}
	if economic >= 0.2:
		changes = AI_RIGHT_TILT.duplicate()
		if social < 0.0:
			changes["defence"] = 0.03
	elif economic <= -0.2:
		changes = AI_LEFT_TILT.duplicate()
		if social > -0.4:
			changes["defence"] = -0.03
	var reference := _reference_shares(state)
	var tilted := {}
	var total := 0.0
	for id: String in active.targets:
		tilted[id] = float(reference.get(id, active.targets[id])) * (1.0 + float(changes.get(id, 0.0)))
		total += float(tilted[id])
	var out := {}
	for id in tilted:
		out[id] = float(tilted[id]) / total if total > 0.0 else float(active.targets[id])
	return out


## Each ruling party tilts around the split it inherited, so a long run of
## tilts does not compound.
static func _reference_shares(state: GameState) -> Dictionary:
	var reference: Variant = state.campaign_meta.get("ai_budget_reference", {})
	if not (reference is Dictionary) or String(reference.get("party", "")) != state.ruling_faction_id \
			or not (reference.get("shares", null) is Dictionary):
		reference = {"party": state.ruling_faction_id, "shares": state.active_budget.shares.duplicate()}
		state.campaign_meta["ai_budget_reference"] = reference
	return reference["shares"]
