extends RefCounted

## The morning-after table: what it needs beyond the desk's own list while a
## government is being formed (who leads each party, what it asks, why it would
## refuse). Empty at any other time.


static func read_model(state: GameState) -> Dictionary:
	if state.domestic == null or state.domestic.pending_formation.is_empty() or state.player == null:
		return {}
	var own := Elections._faction(state, state.player.faction_id)
	if own == null:
		return {}
	# Coming from opposition the cabinet is staffed only after forming, so no ask
	# is known yet: the table fills them from the recorded deal.
	var staffed := bool(state.domestic.pending_formation.get("was_governing", false))
	var total := 0
	var parties := {}
	for f in state.country.factions:
		total += f.seats
		if f != own and f.seats > 0:
			parties[f.id] = {"leader": f.leader, "demand": TrailDemands.demand_for(state, f) if staffed else {},
				"refusal": Elections.partner_refusal(own, f)}
	# The majority the coalition offers count (Elections.coalition_options).
	return {"total": total, "majority": total / 2 + 1, "parties": parties}
