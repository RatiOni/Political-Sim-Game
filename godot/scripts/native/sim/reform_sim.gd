class_name ReformSim
extends RefCounted
## Reform-objectives journal: live 0..1 diagnoses of seven national problems
## (port of the Python engine/reforms.py), one adopted objective at a time, and
## a deterministic verdict once the problem has measurably eased.

const MIN_MONTHS := 6
const ACHIEVED_SHARE := 0.6 # achieved when the score falls to 60% of its adoption value
const ACHIEVED_FLOOR := 0.15 # ...or below this, whichever is higher
const ACHIEVED_CAPITAL := 12.0


static func _catalog() -> Dictionary:
	var content := ContentRepository.load_all()
	return {} if content.has("error") else content.get("catalogs", {}).get("reform_objectives", {})


static func _definition(id: String) -> Dictionary:
	for row in _catalog().get("objectives", []):
		if String(row.get("id", "")) == id:
			return row
	return {}


static func _meta(state: GameState) -> Dictionary:
	if not (state.campaign_meta.get("reform") is Dictionary):
		state.campaign_meta["reform"] = {"active": null, "history": []}
	return state.campaign_meta["reform"]


static func _spread(values: Array) -> float:
	return (values.max() - values.min()) if not values.is_empty() else 0.0


static func _group_hardship(state: GameState, group_id: String) -> float:
	var total := 0.0
	var weights := 0.0
	for value in state.households.values():
		var h: HouseholdGroupState = value
		if h.group_id == group_id:
			var w := RegionsSim.population_weight(state, h.region_id) * h.population_share
			total += h.hardship * w
			weights += w
	return total / weights if weights > 0.0 else HouseholdsSim.national_hardship(state)


static func signals(state: GameState) -> Dictionary:
	var econ := state.country.economy
	var unemployment: Array = []
	var reach: Array = []
	var services: Array = []
	for id in state.regions:
		var r: RegionState = state.regions[id]
		unemployment.append(r.unemployment)
		reach.append(r.state_reach)
		services.append(HouseholdsSim.regional_service_access(state, id))
	var delivery := 0.75
	var backlog := 0.0
	if not state.ministries.is_empty():
		delivery = 0.0
		for m in state.ministries.values():
			delivery += (m as MinistryState).delivery
			backlog += (m as MinistryState).backlog
		delivery /= state.ministries.size()
		backlog /= state.ministries.size()
	var deficit_ratio := maxf(0.0, -econ.budget.balance()) / maxf(1.0, econ.budget.revenue)
	var real_income := 1.0
	var security := clampf(1.0 - econ.unemployment * 1.8, 0.0, 1.0)
	var hardship := clampf(0.16 + maxf(0.0, econ.unemployment - 0.06) * 1.8 + maxf(0.0, econ.inflation - 0.03) * 0.8, 0.0, 1.0)
	var access := clampf(0.35 + state.country.bureaucratic_capacity * 0.5, 0.0, 1.0)
	var rural := hardship
	if not state.households.is_empty():
		real_income = HouseholdsSim.national_real_income(state)
		security = HouseholdsSim._weighted(state, "employment_security")
		hardship = HouseholdsSim.national_hardship(state)
		access = HouseholdsSim.national_service_access(state)
		rural = _group_hardship(state, "rural_households")
	var overhead := 0.0
	for v in PoliticalCapital.upkeep(state).values():
		overhead += float(v)
	var s := {
		"inflation_pressure": (econ.inflation - 0.02) / 0.16,
		"real_income_loss": (1.0 - real_income) / 0.20,
		"household_hardship": (hardship - 0.18) / 0.52,
		"unemployment_pressure": (econ.unemployment - 0.05) / 0.20,
		"employment_insecurity": (0.82 - security) / 0.52,
		"regional_jobs_gap": _spread(unemployment) / 0.18,
		"service_access_gap": (0.85 - access) / 0.65,
		"public_delivery_gap": (0.90 - minf(HouseholdsSim.welfare_delivery(state), HouseholdsSim.education_delivery(state))) / 0.65,
		"regional_reach_gap": ((0.80 - reach.reduce(func(a, b): return a + b, 0.0) / reach.size()) / 0.65) if not reach.is_empty() else 0.0,
		"growth_gap": (0.04 - econ.growth_rate) / 0.12,
		"workforce_gap": (0.80 - econ.workforce_quality) / 0.65,
		"ministry_delivery_gap": (0.90 - delivery) / 0.65,
		"deficit_pressure": deficit_ratio / 0.40,
		"debt_pressure": (econ.public_debt_pct - 0.35) / 0.85,
		"governing_overhead": overhead / 24.0,
		"bureaucratic_gap": (0.90 - state.country.bureaucratic_capacity) / 0.70,
		"ministry_backlog": backlog / 5.0,
		"regional_service_gap": _spread(services) / 0.40,
		"rural_hardship": (rural - 0.18) / 0.55,
		"regional_pressure": (StabilitySim.national_pressure(state) - 0.25) / 0.65,
	}
	for key in s:
		s[key] = clampf(float(s[key]), 0.0, 1.0)
	return s


static func diagnose(state: GameState, id: String, live: Dictionary = {}) -> Dictionary:
	var definition := _definition(id)
	if definition.is_empty():
		return {}
	var sig := live if not live.is_empty() else signals(state)
	var labels: Dictionary = _catalog().get("signal_labels", {})
	var score := 0.0
	var leading: Array = []
	for pair in definition.get("signals", []):
		var value := float(sig.get(String(pair[0]), 0.0))
		score += value * float(pair[1])
		leading.append({"signal": pair[0], "label": labels.get(pair[0], String(pair[0]).replace("_", " ")),
			"value": value, "contribution": value * float(pair[1])})
	leading.sort_custom(func(a, b): return a["contribution"] > b["contribution"])
	score = clampf(score, 0.0, 1.0)
	return {"id": id, "name": definition.get("name", id), "portfolio": definition.get("portfolio", ""),
		"body": definition.get("body", ""), "score": score, "urgency": urgency(score), "leading": leading.slice(0, 3)}


static func ranked(state: GameState) -> Array:
	var live := signals(state)
	var out: Array = []
	for row in _catalog().get("objectives", []):
		var d := diagnose(state, String(row["id"]), live)
		d["effects_preview"] = preview(state, d)
		out.append(d)
	out.sort_custom(func(a, b): return a["score"] > b["score"] or (a["score"] == b["score"] and a["id"] < b["id"]))
	return out


## Hover rows [{text, tone}]. Adopting changes no figure directly: the journal
## pays only when the problem eases, and says so.
static func preview(state: GameState, diagnosis: Dictionary) -> Array:
	var out: Array = []
	if state.player.in_government:
		out.append({"text": "%s workload %+.2f for %d months" % [MinistryGate.REFORM_PORTFOLIO, MinistryGate.REFORM_LOAD, MinistryGate.REFORM_MONTHS], "tone": -1})
	var score := float(diagnosis["score"])
	out.append({"text": "Political capital %+.0f if this problem falls from %d%% to %d%%, after at least %d months" % [ACHIEVED_CAPITAL, roundi(score * 100.0), roundi(maxf(ACHIEVED_FLOOR, score * ACHIEVED_SHARE) * 100.0), MIN_MONTHS], "tone": 1})
	out.append({"text": "No effect by itself, so your laws, budget and moves have to ease it", "tone": 0})
	return out


static func urgency(score: float) -> String:
	if score >= 0.70: return "Critical"
	if score >= 0.50: return "Pressing"
	if score >= 0.30: return "Material"
	return "Long-term"


static func adopt(state: GameState, id: String) -> Dictionary:
	var diagnosis := diagnose(state, id)
	if diagnosis.is_empty():
		return {"ok": false, "error": "That reform objective does not exist."}
	var active: Variant = _meta(state)["active"]
	if active is Dictionary and active["objective_id"] == id:
		return {"ok": false, "error": "That is already your active reform objective."}
	# In government a reform loads Finance; an opposition programme does no executive work.
	if state.player.in_government:
		var overloaded := MinistryGate.reason(state, MinistryGate.REFORM_PORTFOLIO, MinistryGate.REFORM_LOAD)
		if overloaded != "":
			return {"ok": false, "error": overloaded}
		MinistryGate.commit(state, MinistryGate.REFORM_PORTFOLIO, MinistryGate.REFORM_LOAD, MinistryGate.REFORM_MONTHS)
	var meta := _meta(state)
	if active is Dictionary:
		_close(state, "replaced")
	meta["active"] = {"objective_id": id, "adopted_turn": state.turn, "adopted_year": state.year,
		"adopted_month": state.month, "adopted_score": diagnosis["score"], "role": "government" if state.player.in_government else "opposition"}
	return {"ok": true, "message": "%s adopted as the active %s objective — %s urgency." % [
		diagnosis["name"], "government" if state.player.in_government else "opposition", String(diagnosis["urgency"]).to_lower()]}


static func _close(state: GameState, outcome: String) -> void:
	var meta := _meta(state)
	var active: Dictionary = meta["active"]
	var entry := active.duplicate()
	entry["closed_turn"] = state.turn
	entry["outcome"] = outcome
	(meta["history"] as Array).append(entry)
	meta["active"] = null


## Monthly: closes the active objective as achieved once its problem has eased.
static func review(state: GameState) -> Array[String]:
	var active: Variant = _meta(state)["active"]
	if not (active is Dictionary) or state.turn - int(active["adopted_turn"]) < MIN_MONTHS:
		return [] as Array[String]
	var diagnosis := diagnose(state, String(active["objective_id"]))
	if diagnosis.is_empty() or float(diagnosis["score"]) > maxf(ACHIEVED_FLOOR, float(active["adopted_score"]) * ACHIEVED_SHARE):
		return [] as Array[String]
	_close(state, "achieved")
	state.player.political_capital = minf(PoliticalCapital.ABSOLUTE_LIMIT, state.player.political_capital + ACHIEVED_CAPITAL)
	return ["REFORM ACHIEVED — %s: the problem has measurably eased (%d%% → %d%%)." % [
		diagnosis["name"], roundi(float(active["adopted_score"]) * 100.0), roundi(float(diagnosis["score"]) * 100.0)]] as Array[String]


## Snapshot contract: {active: null|{objective_id, name, adopted_turn, adopted_score, current_score, progress, urgency, leading},
## objectives: [diagnosis], history: [{objective_id, adopted_turn, closed_turn, outcome}], adopt_cost}.
static func read_model(state: GameState) -> Dictionary:
	var meta: Dictionary = state.campaign_meta.get("reform", {"active": null, "history": []})
	var active: Variant = meta.get("active")
	var active_view: Variant = null
	if active is Dictionary:
		var d := diagnose(state, String(active["objective_id"]))
		var start := float(active["adopted_score"])
		active_view = active.duplicate()
		active_view.merge({"name": d.get("name", ""), "current_score": d.get("score", 0.0), "urgency": d.get("urgency", ""),
			"leading": d.get("leading", []), "progress": (start - float(d.get("score", start))) / start if start > 0.0 else 0.0})
	return {"active": active_view, "objectives": ranked(state),
		"history": (meta.get("history", []) as Array).duplicate(true), "currency": "ministry",
		"portfolio": MinistryGate.REFORM_PORTFOLIO, "added_load": MinistryGate.REFORM_LOAD,
		"adopt_reason": MinistryGate.reason(state, MinistryGate.REFORM_PORTFOLIO, MinistryGate.REFORM_LOAD) if state.player.in_government else ""}
