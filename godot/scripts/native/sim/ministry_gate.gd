class_name MinistryGate
extends RefCounted
## The third currency: ministry capacity. Not a pool but a gate. An action that
## names a portfolio is allowed when (workload + added) / capacity <= 1.0.
## Short-lived loads (a reform, an appointment) are kept as commitments in
## campaign_meta and counted by MinistriesSim.workload_breakdown.

const KEY := "ministry_commitments"
const PROGRAMME_LOAD := 0.18 # running workload per programme (MinistriesSim._programme_workload reads this)
const REFORM_LOAD := 0.10
const REFORM_MONTHS := 6
const REFORM_PORTFOLIO := "Finance"
const CABINET_LOAD := 0.05
const CABINET_MONTHS := 1


static func commitments_for(state: GameState, portfolio: String) -> float:
	var total := 0.0
	for row in state.campaign_meta.get(KEY, []):
		if String(row["portfolio"]) == portfolio and int(row["until_turn"]) > state.turn:
			total += float(row["load"])
	return total


static func commit(state: GameState, portfolio: String, added: float, months: int) -> void:
	var rows: Array = (state.campaign_meta.get(KEY, []) as Array).filter(
		func(r) -> bool: return int(r["until_turn"]) > state.turn)
	rows.append({"portfolio": portfolio, "load": added, "until_turn": state.turn + months})
	state.campaign_meta[KEY] = rows


static func load_of(state: GameState, portfolio: String) -> Dictionary:
	var p := MinistriesSim.preview(state, portfolio)
	var capacity := maxf(0.01, float(p["capacity"]))
	return {"load": float(p["workload"]) / capacity, "capacity": capacity, "workload": float(p["workload"])}


## "" when the ministry can take the extra work, else the refusal the UI shows.
static func reason(state: GameState, portfolio: String, added: float) -> String:
	var m := load_of(state, portfolio)
	var after := (float(m["workload"]) + added) / float(m["capacity"])
	if after <= 1.0:
		return ""
	return "%s would reach %d%% workload. Fund it, appoint a stronger minister, or wait." % [portfolio, roundi(after * 100.0)]


## Snapshot contract: {portfolio: {load, capacity, workload}}.
static func read_model(state: GameState) -> Dictionary:
	var out := {}
	for portfolio in MinistriesSim.CORE_PORTFOLIOS:
		out[portfolio] = load_of(state, portfolio)
	return out
