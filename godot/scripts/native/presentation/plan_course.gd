class_name PlanCourse
extends RefCounted
## Lesson L5: "Plan and course" in Records. Your programme (the reform
## objectives, or the opposition's pledges) and three bearings worked out from
## what has actually been enacted, started and drifted. Read only, stores nothing.

## Damping for Market or state: the first law moves the line a little, a pattern a lot.
const LAW_DAMPING := 3.0
## Floor for Central or regional spending, in yearly money: three times the
## largest programme's yearly cost (140 a month), so one programme reads n <= 25.
const SPENDING_FLOOR := 5040.0
const SERVING_SHOWN := 6
const CLOSED_SHOWN := 2


static func build(state: GameState) -> Dictionary:
	return {"plan": plan(state), "course": course(state)}


## ---- Your programme ----

static func plan(state: GameState) -> Array:
	if not state.player.in_government:
		return [{"objective_id": "", "name": "", "state": "platform", "serving": _pledges(state),
			"shadow": _shadow(state)}]
	var model := ReformSim.read_model(state)
	var rows: Array = []
	var active: Variant = model.get("active")
	if active is Dictionary:
		rows.append(_objective_row(state, String(active["objective_id"]), "active",
			float(active.get("adopted_score", 0.0)), float(active.get("current_score", 0.0))))
	var history: Array = model.get("history", [])
	for i in range(history.size() - 1, maxi(-1, history.size() - 1 - CLOSED_SHOWN), -1):
		var h: Dictionary = history[i]
		var now := float(ReformSim.diagnose(state, String(h["objective_id"])).get("score", 0.0))
		rows.append(_objective_row(state, String(h["objective_id"]), String(h.get("outcome", "closed")),
			float(h.get("adopted_score", now)), now))
	return rows


static func _objective_row(state: GameState, id: String, standing: String, start: float, now: float) -> Dictionary:
	var definition := _objective(id)
	return {"objective_id": id, "name": String(definition.get("name", id)), "state": standing,
		"score_start": start, "score_now": now, "serving": _serving(state, String(definition.get("portfolio", "")))}


static func _objective(id: String) -> Dictionary:
	var catalog: Dictionary = ContentRepository.load_all().get("catalogs", {}).get("reform_objectives", {})
	for row in catalog.get("objectives", []):
		if String(row.get("id", "")) == id:
			return row
	return {}


## What serves an objective: laws, a bill and programmes of the same portfolio, newest first.
static func _serving(state: GameState, portfolio: String) -> Array:
	var out: Array = []
	if portfolio == "":
		return out
	if state.pending_law != null and state.pending_law.portfolio == portfolio:
		out.append({"kind": "bill", "id": state.pending_law.id, "name": state.pending_law.name, "status": "before_parliament"})
	for i in range(state.enacted_laws.size() - 1, -1, -1):
		var law: Law = state.enacted_laws[i]
		if law.portfolio == portfolio:
			out.append({"kind": "law", "id": law.id, "name": law.name, "status": _status(state, "law", law.id)})
	var definitions := _programmes()
	for i in range(state.regional_programs.size() - 1, -1, -1):
		var p: RegionState.RegionalProgram = state.regional_programs[i]
		var d: Dictionary = definitions.get(p.program_id, {})
		if String(d.get("portfolio", "")) == portfolio:
			out.append({"kind": "programme", "id": p.id, "name": String(d.get("name", p.program_id)), "status": _status(state, "programme", p.id)})
	return out.slice(0, SERVING_SHOWN)


static func _status(state: GameState, kind: String, source_id: String) -> String:
	var id := Trail.id_for(state, kind, source_id)
	for r in state.trail.records:
		if int(r["id"]) == id and id != 0:
			return String(r["status"])
	return "in_force"


static func _pledges(state: GameState) -> Array:
	var out: Array = []
	for p in state.opposition.pledges:
		var law := LawActions.catalog_law(String(p["bill_id"]))
		out.append({"kind": "pledge", "id": String(p["bill_id"]), "name": "" if law == null else law.name, "status": String(p["status"])})
	return out.slice(0, SERVING_SHOWN)


## The engine's shadow programme, less the bill already before parliament: that
## one is on the opposition desk, not being weighed.
static func _shadow(state: GameState) -> Dictionary:
	var shadow := OppositionSim.shadow_programme(state)
	var pending := state.opposition.government_bill
	if pending != null:
		shadow["government_shortlist"] = (shadow["government_shortlist"] as Array).filter(
			func(bill: Dictionary) -> bool: return bill["id"] != pending.id)
	return shadow


static func _programmes() -> Dictionary:
	return ContentRepository.load_all().get("catalogs", {}).get("regions_and_programs", {}).get("regional_programs", {})


## ---- The country's course ----

static func _mover(key: String) -> String:
	return String(ContentRepository.load_all().get("catalogs", {}).get("bearings", {}).get("movers", {}).get(key, key))


static func course(state: GameState) -> Array:
	var words: Dictionary = ContentRepository.load_all().get("catalogs", {}).get("bearings", {})
	var by_id := {}
	for b in words.get("bearings", []):
		by_id[String(b["id"])] = b
	var reading := String(words.get("reading", "{n} toward {pole}"))
	return [
		_bearing(by_id.get("market_state", {}), reading, _market_state(state)),
		_bearing(by_id.get("centre_regions", {}), reading, _centre_regions(state)),
		_bearing(by_id.get("concert_krasova", {}), reading, _concert_krasova(state)),
	]


## {x in -1..1, movers: [{label, amount}]} -> the row the view reads.
static func _bearing(words: Dictionary, reading: String, lean: Dictionary) -> Dictionary:
	var x := clampf(float(lean["x"]), -1.0, 1.0)
	var p := 50.0 + 50.0 * x
	var n := roundi(absf(p - 50.0) * 2.0)
	var pole := String(words.get("high", "")) if x > 0.0 else String(words.get("low", ""))
	var line := String(words.get("even", "")) if n == 0 else reading.format({"n": n, "pole": pole})
	return {"id": String(words.get("id", "")), "name": String(words.get("name", "")), "p": p, "lean": n,
		"pole": "" if n == 0 else pole, "reading": line, "movers": _shares(lean["movers"])}


## Each mover's share of the total pull, in whole percent summing to 100.
static func _shares(movers: Array) -> Array:
	var total := 0.0
	for m in movers:
		total += absf(float(m["amount"]))
	if total <= 0.0:
		return []
	var parts: Array[float] = []
	for m in movers:
		parts.append(absf(float(m["amount"])) / total * 100.0)
	var whole := CauseLedger._whole(parts, 100)
	var out: Array = []
	for i in movers.size():
		out.append({"label": String(movers[i]["label"]), "amount": float(movers[i]["amount"]), "share": whole[i]})
	return out


## Toward the state is +: minus each law's economic lean, weighted by how much of it was delivered.
static func _market_state(state: GameState) -> Dictionary:
	var movers: Array = []
	var sum := 0.0
	for law in state.enacted_laws:
		var pull := -law.ideology_economic * _delivered(state, law.id)
		sum += pull
		if pull != 0.0:
			movers.append({"label": law.name, "amount": pull})
	return {"x": sum / (float(state.enacted_laws.size()) + LAW_DAMPING), "movers": movers}


static func _delivered(state: GameState, law_id: String) -> float:
	var id := Trail.id_for(state, "law", law_id)
	for r in state.trail.records:
		if int(r["id"]) == id and id != 0:
			var share := Trail.measured(r)
			return 1.0 if share < 0.0 else clampf(share, 0.0, 1.0)
	return 1.0


## Toward the regions is +: programme money against the rise in central offices.
static func _centre_regions(state: GameState) -> Dictionary:
	var movers: Array = []
	var regions := 0.0
	var definitions := _programmes()
	for p: RegionState.RegionalProgram in state.regional_programs:
		var yearly: float = p.monthly_cost * 12.0
		regions += yearly
		movers.append({"label": String(definitions.get(p.program_id, {}).get("name", p.program_id)), "amount": yearly})
	var centre := 0.0
	if state.active_budget != null:
		var opening := 0.0
		for line in BudgetSim.lines():
			if String(line.get("id", "")) == "state_administration":
				opening = float(line.get("share", 0.0))
		var rise := (float(state.active_budget.shares.get("state_administration", opening)) - opening) * state.active_budget.expenditure()
		if rise > 0.0:
			centre += rise
			movers.append({"label": _mover("state_administration"), "amount": -rise})
	for law in state.enacted_laws:
		var cost := float(law.effects.get("budget_expenditure_delta", 0.0))
		if law.portfolio == "Interior" and cost > 0.0:
			centre += cost
			movers.append({"label": law.name, "amount": -cost})
	return {"x": (regions - centre) / (regions + centre + SPENDING_FLOOR), "movers": movers}


## Toward Krasova is +: the drift of Ardenia's two shares since the start.
static func _concert_krasova(state: GameState) -> Dictionary:
	var shares: Dictionary = state.foreign.influence.get(state.country.id, {})
	var start: Dictionary = SphereSim.START_OVERRIDES.get(state.country.id, {})
	if shares.is_empty() or start.is_empty():
		return {"x": 0.0, "movers": []}
	var concert := float(shares.get("concert", 0.0)) - float(start.get("concert", 0.0))
	var krasova := float(shares.get("krasova", 0.0)) - float(start.get("krasova", 0.0))
	var movers: Array = []
	if concert != 0.0:
		movers.append({"label": _mover("concert_share"), "amount": -concert})
	if krasova != 0.0:
		movers.append({"label": _mover("krasova_share"), "amount": krasova})
	return {"x": krasova - concert, "movers": movers}
