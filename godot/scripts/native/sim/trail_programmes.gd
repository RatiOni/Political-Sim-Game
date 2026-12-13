class_name TrailProgrammes
extends RefCounted
## The programme kind of the trail (slice 2, S2-1). A programme opens a
## commitment when it starts; its claim is the preview the player saw. Each
## month it runs credits that month's share at today's delivery quality; a
## frozen month (region not governed) credits nothing. The verdict reads the
## total against the most a perfect minister could deliver ("up to", frozen at
## the start), as laws are read ("kept" is measured against what is
## achievable). Judged at its duration; a programme gone before it finishes is
## broken. Observes only.


static func open(state: GameState, programme: RegionState.RegionalProgram, definition: Dictionary, region_name: String) -> Dictionary:
	var portfolio := String(definition.get("portfolio", ""))
	var claim := {
		"text": String(definition.get("body", "")),
		"preview": RegionalProgramActions.preview(state, programme.region_id, definition),
		"start_turn": state.turn, "review_turn": state.turn + programme.duration,
		"horizon_months": programme.duration,
		"who": who(programme.region_id, definition),
		"up_to": RegionsSim._delivery_ceiling(state, portfolio),
		"region_id": programme.region_id,
	}
	var cost := {"pc": 0.0, "money_m": programme.monthly_cost * programme.duration, "workload": MinistryGate.PROGRAMME_LOAD}
	var condition := {"portfolio": portfolio, "needs": ["ministry", "reach"]}
	var title := "%s in %s" % [String(definition.get("name", programme.program_id)), region_name]
	var row := Trail.open_record(state, "programme", programme.id, title, claim, cost, condition)
	row["reading"] = {"turn": state.turn, "share": 0.0, "ceiling": float(claim.up_to), "by_region": {programme.region_id: 0.0}, "by_group": {}, "months": 0}
	row["status"] = "delivering"
	return row


static func who(region_id: String, definition: Dictionary) -> Array:
	var out: Array = [{"kind": "region", "id": region_id}]
	var keys: Array = (definition.get("regional_support_deltas", {}) as Dictionary).keys()
	keys.sort()
	for key in keys:
		out.append({"kind": "party", "id": String(key), "side": "gains" if float(definition["regional_support_deltas"][key]) > 0.0 else "loses"})
	return out


static func find(state: GameState, id: String) -> RegionState.RegionalProgram:
	for p in state.regional_programs:
		if p.id == id:
			return p
	return null


## Credits the months the programme ran since the last reading, each at
## today's delivery quality (1.0 is perfect delivery of the whole effect).
static func sync(state: GameState, row: Dictionary) -> void:
	var claim: Dictionary = row.claim
	var reading: Dictionary = row.reading
	var programme := find(state, String(row.source_id))
	var months := int(claim.horizon_months)
	var ran := months if programme == null else programme.months_active
	if programme == null and not _completed(state, row):
		Trail.settle(state, row, "broken", "The programme stopped before it finished.")
		return
	var new_months := ran - int(reading.get("months", 0))
	if new_months > 0:
		var definition: Dictionary = RegionsSim._program_definitions().get(_program_id(row), {})
		var quality := RegionsSim._delivery_quality(state, String(definition.get("portfolio", "")))
		var share := minf(1.0, float(reading.share) + quality * float(new_months) / float(maxi(1, months)))
		row["reading"] = {"turn": state.turn, "share": share, "ceiling": float(claim.up_to), "by_region": {String(claim.region_id): share}, "by_group": {}, "months": ran}
	else:
		reading["turn"] = state.turn


static func _program_id(row: Dictionary) -> String:
	return String(row.source_id).get_slice(":", 0)


## A programme that left the active list on or after its last month.
static func _completed(state: GameState, row: Dictionary) -> bool:
	var region: RegionState = state.regions.get(String(row.claim.region_id))
	if region == null:
		return false
	return region.programmes_done.any(func(d: Dictionary) -> bool:
		return String(d["program_id"]) == _program_id(row) and int(d["month"]) >= int(row.claim.start_turn))
