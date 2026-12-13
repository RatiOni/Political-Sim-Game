class_name BudgetActions
extends RefCounted

const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")

const MIN_LEVEL_MOVE := 0.005
const GOVERNMENT_ONLY := "Only the sitting government can change the budget."


# --- the twelve lines ---------------------------------------------------------

static func set_target(state: GameState, line_id: String, share: float) -> Dictionary:
	var refusal := _edit_refusal(state, line_id, share)
	if refusal != "":
		return _error(refusal)
	var budget := BudgetSimScript.ensure_budget_state(state)
	var next := BudgetSimScript.with_target(budget.targets, budget.locks, line_id, share)
	if absf(float(next[line_id]) - float(budget.targets[line_id])) < 1e-9:
		return {"ok": true, "unchanged": true}
	budget.targets = next
	state.campaign_meta["budget_edits"] = int(state.campaign_meta.get("budget_edits", 0)) + 1
	return {"ok": true, "message": "%s is now set to %.1f%%." % [_line_name(line_id), float(next[line_id]) * 100.0]}


static func preview_target(state: GameState, line_id: String, share: float) -> Dictionary:
	var refusal := _edit_refusal(state, line_id, share)
	if refusal != "":
		return _error(refusal)
	var budget := BudgetSimScript.ensure_budget_state(state)
	return {"ok": true, "targets": BudgetSimScript.with_target(budget.targets, budget.locks, line_id, share)}


static func set_lock(state: GameState, line_id: String, locked: bool) -> Dictionary:
	if state == null or state.player == null or state.country == null:
		return _error("No campaign is active.")
	if not state.player.in_government:
		return _error(GOVERNMENT_ONLY)
	var budget := BudgetSimScript.ensure_budget_state(state)
	if not budget.targets.has(line_id):
		return _error("Unknown budget line: %s." % line_id)
	var locks := budget.locks.duplicate()
	if locked:
		locks[line_id] = true
	else:
		locks.erase(line_id)
	budget.locks = locks
	return {"ok": true, "message": "%s %s." % [_line_name(line_id), "locked" if locked else "unlocked"]}


static func _edit_refusal(state: GameState, line_id: String, share: float) -> String:
	if state == null or state.player == null or state.country == null:
		return "No campaign is active."
	if not state.player.in_government:
		return GOVERNMENT_ONLY
	var budget := BudgetSimScript.ensure_budget_state(state)
	if not budget.targets.has(line_id):
		return "Unknown budget line: %s." % line_id
	if not is_finite(share) or share < 0.0 or share > 1.0:
		return "A share must be a number between 0 and 1."
	if budget.locks.get(line_id, false):
		return "%s is locked. Unlock it to move it." % _line_name(line_id)
	for key in budget.targets:
		if key != line_id and not budget.locks.get(key, false):
			return ""
	return "Every other line is locked, so nothing can give way."


# --- the spending level -------------------------------------------------------
# Set live, no vote: the target moves at once and level_actual eases toward it
# month by month (BudgetSim.EASE_UP / EASE_DOWN).

static func _level_refusal(state: GameState, level: float) -> String:
	if state == null or state.player == null or state.country == null:
		return "No campaign is active."
	if not state.player.in_government:
		return GOVERNMENT_ONLY
	if not is_finite(level):
		return "The spending level must be a number."
	return ""


static func _clamped_level(state: GameState, level: float) -> float:
	var budget := BudgetSimScript.ensure_budget_state(state)
	# Renewing today's level keeps it exact; the opening level is not on a step.
	var rounded := budget.spending_level if absf(level - budget.spending_level) < MIN_LEVEL_MOVE \
		else snappedf(level, BudgetSimScript.LEVEL_STEP)
	return clampf(rounded, BudgetSimScript.MIN_TOTAL_FACTOR, BudgetSimScript.MAX_TOTAL_FACTOR)


static func set_level(state: GameState, level: float) -> Dictionary:
	var refusal := _level_refusal(state, level)
	if refusal != "":
		return _error(refusal)
	var budget := BudgetSimScript.ensure_budget_state(state)
	var next := _clamped_level(state, level)
	if absf(next - budget.spending_level) < 1e-9:
		return {"ok": true, "unchanged": true, "level": next}
	budget.spending_level = next
	budget.source = "player"
	return {"ok": true, "level": next,
		"message": "Spending is now set to %.0f%% of forecast revenue." % (next * 100.0)}


## The hover for set_level: what the level would be and what it would leave.
static func preview_level(state: GameState, level: float) -> Dictionary:
	var refusal := _level_refusal(state, level)
	if refusal != "":
		return _error(refusal)
	var econ := state.country.economy
	var next := _clamped_level(state, level)
	return {"ok": true, "preview": {"level": next,
		"active_level": BudgetSimScript.ensure_budget_state(state).spending_level,
		"pool": BudgetSimScript.pool(state, next),
		"forecast_revenue": econ.budget.revenue, "interest": econ.debt_service,
		"balance_at_level": econ.budget.revenue * (1.0 - next) - econ.law_expenditure - _standing_measures(econ)}}


# --- the read model -------------------------------------------------------------

static func read_model(state: GameState) -> Dictionary:
	if state == null or state.player == null or state.country == null:
		return _error("No campaign is active.")
	var budget := BudgetSimScript.ensure_budget_state(state)
	var econ := state.country.economy
	var history: Array = []
	for record in state.budget_history:
		history.append(record.to_dict())
	var edit_reason := "" if state.player.in_government else GOVERNMENT_ONLY
	var interest_share := econ.debt_service / maxf(1.0, econ.budget.expenditure)
	var gap := budget.spending_level - budget.level_actual
	return {
		"ok": true, "year": budget.year,
		"edits": int(state.campaign_meta.get("budget_edits", 0)),
		"level": {"current": budget.spending_level, "target": budget.spending_level, "actual": budget.level_actual,
			"min": BudgetSimScript.MIN_TOTAL_FACTOR, "max": BudgetSimScript.MAX_TOTAL_FACTOR,
			"step": BudgetSimScript.LEVEL_STEP,
			"trend": ("up" if gap > 0.0 else "down") if absf(gap) > BudgetSimScript.SNAP_LEVEL else ""},
		"money": {"forecast_revenue": econ.budget.revenue, "interest": econ.debt_service,
			"pool": BudgetSimScript.pool(state, budget.level_actual), "programme_spending": budget.expenditure(),
			"measures": _standing_measures(econ), "spending": econ.budget.expenditure,
			"balance": econ.budget.revenue - econ.budget.expenditure, "debt_pct": econ.public_debt_pct,
			"interest_share": interest_share},
		"lines": _line_rows(state, budget),
		"interest_line": {"name": String(_interest_catalog().get("name", "Interest on the debt")),
			"body": String(_interest_catalog().get("body", "")),
			"money": econ.debt_service, "share": interest_share},
		"actions": {
			"set_target": {"eligible": edit_reason == "", "disabled_reason": edit_reason},
			"set_lock": {"eligible": edit_reason == "", "disabled_reason": edit_reason},
			"set_level": {"eligible": edit_reason == "", "disabled_reason": edit_reason}},
		"government_budget": state.player.in_government,
		"active": budget.to_dict(), "history": history,
	}


static func _line_rows(state: GameState, budget: AnnualBudget) -> Array:
	var target_pool := BudgetSimScript.pool(state, budget.spending_level)
	var rows: Array = []
	for line: Dictionary in BudgetSimScript.lines():
		var id := String(line["id"])
		var gap := float(budget.targets.get(id, 0.0)) - float(budget.shares.get(id, 0.0))
		var moving := absf(gap) > BudgetSimScript.SNAP_SHARE
		rows.append({"id": id, "name": String(line["name"]), "body": String(line["body"]),
			"portfolio": String(line["portfolio"]),
			"target_share": float(budget.targets.get(id, 0.0)), "actual_share": float(budget.shares.get(id, 0.0)),
			"target_money": float(budget.targets.get(id, 0.0)) * target_pool,
			"actual_money": float(budget.allocations.get(id, 0.0)),
			"trend": ("up" if gap > 0.0 else "down") if moving else "",
			"months_left": BudgetSimScript.months_to_settle(gap) if moving else 0,
			"locked": bool(budget.locks.get(id, false)),
			"hover": BudgetEffects.hover(state, id)})
	return rows


## Standing modifiers on the books: programme costs, loans, treaties.
static func _standing_measures(econ: Economy) -> float:
	return econ.budget.expenditure - econ.structural_expenditure - econ.debt_service


static func _line_name(line_id: String) -> String:
	for line: Dictionary in BudgetSimScript.lines():
		if String(line["id"]) == line_id:
			return String(line["name"])
	return line_id


static func _interest_catalog() -> Dictionary:
	return ContentRepositoryScript.load_all().get("catalogs", {}).get("budget", {}).get("interest", {})


static func _error(message: String) -> Dictionary:
	return {"ok": false, "error": message}
