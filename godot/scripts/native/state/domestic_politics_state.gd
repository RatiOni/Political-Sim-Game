class_name DomesticPoliticsState
extends RefCounted

var interactive_elections: bool = false
var pending_formation: Dictionary = {}
var priority_bill_id: String = ""
var counterparts: Array[Dictionary] = []
var promises: Array[Dictionary] = []
## Favours owed (L3): {id, wing_id, direction, reason, opened_turn, trail_id,
## spent_turn, bill_id, called_on, unpaid_months}. A save without it has none.
var favours: Array[Dictionary] = []
var campaigns: Array[Dictionary] = []
var campaign_turn: int = -1
var meeting_turn: int = -1
var next_promise_id: int = 1

func to_dict() -> Dictionary:
	return {"interactive_elections": interactive_elections, "pending_formation": pending_formation.duplicate(true),
		"priority_bill_id": priority_bill_id, "counterparts": counterparts.duplicate(true), "promises": promises.duplicate(true),
		"favours": favours.duplicate(true), "campaigns": campaigns.duplicate(true), "campaign_turn": campaign_turn, "meeting_turn": meeting_turn,
		"next_promise_id": next_promise_id}

static func from_dict(data: Variant) -> DomesticPoliticsState:
	var out := DomesticPoliticsState.new()
	if data == null:
		return out
	if not data is Dictionary:
		return null
	for key in ["counterparts", "promises", "campaigns", "favours"]:
		if not data.get(key, []) is Array:
			return null
		var rows: Array[Dictionary] = []
		for row in data.get(key, []):
			if not row is Dictionary:
				return null
			rows.append(row.duplicate(true))
		out.set(key, rows)
	if not data.get("pending_formation", {}) is Dictionary:
		return null
	out.pending_formation = data.get("pending_formation", {}).duplicate(true)
	out.interactive_elections = GameState._bool_field(data, "interactive_elections", false)
	out.priority_bill_id = String(data.get("priority_bill_id", ""))
	out.campaign_turn = GameState._int_field(data, "campaign_turn", -1)
	out.meeting_turn = GameState._int_field(data, "meeting_turn", -1)
	out.next_promise_id = GameState._int_field(data, "next_promise_id", 1)
	return out

func validation_errors(state: GameState) -> Array[String]:
	var errors: Array[String] = []
	if campaign_turn > state.turn or meeting_turn > state.turn or next_promise_id < 1:
		errors.append("domestic action dates or promise sequence are invalid")
	if counterparts.size() > 100 or promises.size() > 32 or campaigns.size() > 32:
		errors.append("domestic record exceeds its bounds")
	var open_favours := {}
	for fav in favours:
		var key := "%s|%s" % [fav.get("wing_id", ""), fav.get("direction", "")]
		var is_open := int(fav.get("spent_turn", -1)) < 0
		if String(fav.get("direction", "")) not in Favours.DIRECTIONS or String(fav.get("reason", "")) not in Favours.REASONS \
				or int(fav.get("opened_turn", -1)) < 0 or int(fav.get("opened_turn", -1)) > state.turn or (is_open and open_favours.has(key)):
			errors.append("domestic favour is invalid")
		if is_open:
			open_favours[key] = true
	if favours.size() - open_favours.size() > Favours.CLOSED_KEPT:
		errors.append("domestic favours exceed their bounds")
	var cp_ids := {}
	for cp in counterparts:
		var f := Elections._faction(state, String(cp.get("faction_id", "")))
		var id := String(cp.get("id", ""))
		if id == "" or cp_ids.has(id) or f == null or String(cp.get("name", "")) == "":
			errors.append("domestic counterpart is invalid")
		cp_ids[id] = true
		if f != null and String(cp.get("wing_id", "")) != "" and not f.wings.any(func(w: Faction.Wing): return w.id == String(cp.wing_id)):
			errors.append("domestic counterpart names an unknown bloc")
	var promise_ids := {}
	var open := 0
	for p in promises:
		var id := int(p.get("id", 0))
		if id < 1 or id >= next_promise_id or promise_ids.has(id) or not cp_ids.has(String(p.get("counterpart_id", ""))):
			errors.append("domestic promise identity is invalid")
		promise_ids[id] = true
		if String(p.get("kind", "")) not in ["law", "budget", "representation", "campaign"] or String(p.get("status", "")) not in ["open", "kept", "broken", "lapsed"]:
			errors.append("domestic promise has an unknown kind or verdict")
		var threshold := float(p.get("threshold", -1.0))
		if not is_finite(threshold) or threshold < 0.0 or int(p.get("made_turn", -1)) < 0 or int(p.get("made_turn", -1)) > state.turn or int(p.get("due_turn", -1)) < int(p.get("made_turn", -1)) or int(p.get("evaluated_turn", -1)) > state.turn:
			errors.append("domestic promise has invalid delivery dates or threshold")
		var progress := int(p.get("progress", 0))
		if progress < 0 or progress > 3:
			errors.append("domestic promise delivery count is invalid")
		if String(p.get("status", "")) == "open":
			open += 1
		elif int(p.get("resolved_turn", -1)) < int(p.get("made_turn", 0)) or int(p.get("resolved_turn", -1)) > state.turn:
			errors.append("domestic promise resolution date is invalid")
	if open > 6:
		errors.append("too many open domestic promises")
	for campaign in campaigns:
		var gain := float(campaign.get("gain", -1.0))
		if not state.regions.has(String(campaign.get("region_id", ""))) or not is_finite(gain) or gain < 0.0 or gain > 0.018001 or int(campaign.get("turn", -1)) > state.turn:
			errors.append("domestic campaign report is invalid")
	if not pending_formation.is_empty():
		if not pending_formation.has("was_governing") or not pending_formation.was_governing is bool:
			errors.append("pending coalition lacks a valid previous office state")
		var index := int(pending_formation.get("history_index", -1))
		if index != state.election_history.size() - 1 or index < 0:
			errors.append("pending coalition has no matching election")
		else:
			var r: ElectionResult = state.election_history[index]
			if not r.coalition_faction_ids.is_empty() or r.turn != state.last_election_turn:
				errors.append("pending coalition refers to an already settled election")
	return errors
