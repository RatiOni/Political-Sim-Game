extends RefCounted

## Election night's read model: the newest election, region by region, safest
## first and closest last. Reads only; everything it hands out is a copy.


static func read_model(state: GameState) -> Dictionary:
	if state.election_history.is_empty():
		return {}
	var result: ElectionResult = state.election_history[-1]
	var declarations: Array = []
	var outside: Array = []
	var weights := {}
	var weight_total := 0.0
	var ids: Array = result.regional_vote_share.keys()
	ids.sort()
	for id: String in ids:
		if float(result.regional_access.get(id, 0.0)) <= 0.0:
			outside.append(id)
			continue
		var turnout := float(result.regional_turnout.get(id, 0.0))
		weights[id] = turnout * RegionsSim.population_weight(state, id)
		weight_total += weights[id]
		var shares: Dictionary = (result.regional_vote_share[id] as Dictionary).duplicate()
		declarations.append({"id": id, "shares": shares, "turnout": turnout, "margin": _margin(shares)})
	for row: Dictionary in declarations:
		# The region's part of the votes cast, so the running total ends on the count.
		row["cast"] = result.total_cast * float(weights[row["id"]]) / maxf(weight_total, 1e-9)
	declarations.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["margin"] > b["margin"] or (a["margin"] == b["margin"] and String(a["id"]) < String(b["id"])))
	var chamber := 0
	for seats in result.final_seats.values():
		chamber += int(seats)
	return {
		"count": state.election_history.size(), "year": result.year, "month": result.month,
		"was_snap": result.was_snap, "turnout": result.turnout, "seats": chamber,
		"final_seats": result.final_seats.duplicate(), "seat_changes": result.seat_changes.duplicate(),
		"votes": result.votes.duplicate(), "vote_share": result.vote_share.duplicate(),
		"declarations": declarations, "outside": outside, "order": _left_to_right(state),
	}


## The count after the first `declared` regions of a read model: votes, their
## total and the seats counted so far, shared on those votes. The last count is
## the real result.
static func running(model: Dictionary, declared: int) -> Dictionary:
	var rows: Array = model["declarations"]
	var votes := {}
	for id in model["final_seats"]:
		votes[id] = 0.0
	var total := 0.0
	var all := 0.0
	for i in rows.size():
		var row: Dictionary = rows[i]
		all += float(row["cast"])
		if i >= declared:
			continue
		total += float(row["cast"])
		for id in row["shares"]:
			votes[id] = float(votes.get(id, 0.0)) + float(row["shares"][id]) * float(row["cast"])
	if declared >= rows.size():
		return {"votes": model["votes"].duplicate(), "total": total, "seats": model["final_seats"].duplicate()}
	# Only the seats counted so far, so no early region hands anyone a majority.
	var counted := roundi(float(model["seats"]) * total / all) if all > 0.0 else 0
	return {"votes": votes, "total": total, "seats": Elections.allocate_seats(votes, counted)}


static func _margin(shares: Dictionary) -> float:
	var sorted: Array = shares.values()
	sorted.sort()
	if sorted.is_empty():
		return 0.0
	return float(sorted[-1]) - (float(sorted[-2]) if sorted.size() > 1 else 0.0)


## Party ids from the economic left to the right: the order they sit in.
static func _left_to_right(state: GameState) -> Array:
	var factions: Array = state.country.factions.duplicate()
	factions.sort_custom(func(a: Faction, b: Faction) -> bool:
		return a.ideology.economic < b.ideology.economic or (a.ideology.economic == b.ideology.economic and a.id < b.id))
	return factions.map(func(f: Faction) -> String: return f.id)
