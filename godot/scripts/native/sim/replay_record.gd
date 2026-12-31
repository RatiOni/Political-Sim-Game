class_name ReplayRecord
extends RefCounted

## One small record per month for the replay, kept in campaign_meta["replay"]
## (plain values, saved with the campaign; no format change). Written at the end
## of each month close, and rewritten when an election or a choice of partners
## changes that month. Reads the state only: no random draws, no other field.
## Months closed before this existed are simply not in the replay.

const KEY := "replay"


## The recorded months, oldest first (the live array, not a copy).
static func months(state: GameState) -> Array:
	return state.campaign_meta.get(KEY, [])


## Writes this month again if it is already recorded: a snap election in the
## middle of a month, or partners chosen after the close.
static func amend(state: GameState) -> void:
	var out := months(state)
	if not out.is_empty() and int(out[-1]["turn"]) == state.turn:
		out.pop_back()
		record(state)


static func record(state: GameState) -> void:
	var regions := {}
	for id: String in state.regions:
		var r: RegionState = state.regions[id]
		regions[id] = [r.pressure, r.population, r.development, r.unemployment, r.state_reach, r.control]
	var seats := {}
	var coalition: Array = []
	for f: Faction in state.country.factions:
		seats[f.id] = f.seats
		if f.in_coalition:
			coalition.append(f.id)
	var out := months(state)
	out.append({
		"turn": state.turn, "year": state.year, "month": state.month,
		"regions": regions,
		"insurgency": state.insurgency_pressure,
		"civil_war": state.civil_war,
		"vetrenka_status": String(state.campaign_meta.get("vetrenka_status", "")),
		"seats": seats,
		"ruling": state.ruling_faction_id,
		"coalition": coalition,
	})
	state.campaign_meta[KEY] = out
