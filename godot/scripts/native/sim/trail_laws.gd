class_name TrailLaws
extends RefCounted
## The law kind of the trail. A bill opens a commitment when it is tabled; the
## delivery clock starts when it passes; a defeat or withdrawal drops it and a
## repeal breaks it. Delivery itself is read by LawDelivery, the same figures
## the law desk prints.


static func open(state: GameState, law: Law, pc_cost: float) -> Dictionary:
	var claim := {
		"text": law.description,
		"covers": _covers(state, law.id),
		"preview": OptionPreview.rows(state, {"id": law.id, "effects": law.effects}, ""),
		"start_turn": -1, "review_turn": -1,
		"horizon_months": horizon_months(law),
		"who": who(state, law),
		"up_to": LawDelivery.ceiling(state, law.id),
	}
	var cost := {"pc": pc_cost, "money_m": float(law.effects.get("budget_expenditure_delta", 0.0)), "workload": 0.0}
	var condition := {"portfolio": law.portfolio, "needs": ["vote", "ministry"]}
	return Trail.open_record(state, "law", law.id, law.name, claim, cost, condition)


static func horizon_months(law: Law) -> int:
	var months := LawDelivery.completion_months(law.id)
	return Trail.INSTANT_REVIEW_MONTHS if months <= 0 else months


static func who(state: GameState, law: Law) -> Array:
	var out: Array = []
	var groups := LawDelivery.beneficiary_groups(law.id)
	for id in groups:
		out.append({"kind": "group", "id": id})
	if groups.is_empty():
		out.append({"kind": "nation", "id": "nation"})
	var deltas: Dictionary = law.effects.get("faction_loyalty_deltas", {})
	var keys: Array = deltas.keys()
	keys.sort()
	for key in keys:
		var f := EffectBundle.resolve_faction(state, String(key))
		if f != null and not is_zero_approx(float(deltas[key])):
			out.append({"kind": "party", "id": f.id, "side": "gains" if float(deltas[key]) > 0.0 else "loses"})
	return out


static func _covers(state: GameState, law_id: String) -> String:
	var rows := LawDelivery.readout(state, law_id, false)
	return "" if rows.is_empty() else String(rows[0]["text"])


## Bring the law's open commitment up to date with the vote and the statute
## book. Idempotent; safe to call from actions and from the monthly pass.
static func refresh(state: GameState, law_id: String) -> void:
	var row := Trail.find_open(state, "law", law_id)
	if not row.is_empty():
		sync(state, row)


static func sync(state: GameState, row: Dictionary) -> void:
	var id := String(row.source_id)
	var claim: Dictionary = row.claim
	var enacted: Law = null
	for law in state.enacted_laws:
		if law.id == id:
			enacted = law
	if int(claim.start_turn) < 0:
		if enacted != null:
			claim["start_turn"] = enacted.enacted_turn
			claim["review_turn"] = enacted.enacted_turn + int(claim.horizon_months)
			row["status"] = "delivering"
		elif state.pending_law == null or state.pending_law.id != id:
			Trail.settle(state, row, "abandoned", "The bill was defeated or withdrawn.")
		return
	if enacted == null:
		Trail.settle(state, row, "broken", "The law was repealed.")
		return
	row["reading"] = read(state, id)


static func read(state: GameState, law_id: String) -> Dictionary:
	return {"turn": state.turn, "share": LawDelivery.share(state, law_id), "ceiling": LawDelivery.ceiling(state, law_id),
		"by_region": LawDelivery.by_region(state, law_id), "by_group": {}}
