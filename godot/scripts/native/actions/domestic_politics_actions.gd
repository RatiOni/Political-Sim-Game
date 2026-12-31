class_name DomesticPoliticsActions
extends RefCounted

static func act(state: GameState, kind: String, args: Dictionary = {}) -> Dictionary:
	# Refusal checks deliberately precede ensure(): a failed action never seeds state.
	if state.domestic != null and not state.domestic.pending_formation.is_empty() and kind not in ["coalition", "decline"]:
		return _error("Choose a coalition or stay in opposition before you carry on.")
	match kind:
		"coalition", "decline":
			var ids: Variant = args.get("faction_ids", [])
			if not ids is Array:
				return _error("Choose a valid coalition.")
			return Elections.settle(state, ids, kind == "decline")
		"priority":
			var bill_id := String(args.get("bill_id", ""))
			var law: Law = null
			for candidate in LawActions.catalog_laws():
				if candidate.id == bill_id and candidate.tier != "executive_order":
					law = candidate
			if law == null:
				return _error("Choose a legislative campaign priority.")
			DomesticPolitics.ensure(state)
			state.domestic.priority_bill_id = bill_id
			return {"ok": true, "message": "Campaign priority: %s." % law.name}
		"campaign":
			var id := String(args.get("region_id", ""))
			var reason := DomesticPolitics.campaign_reason(state, id)
			if reason != "":
				return _error(reason)
			DomesticPolitics.ensure(state)
			var region: RegionState = state.regions[id]
			var support := Elections.base_support(state, region)  # not the campaign bus's passing lift
			# Preserve the base/anchor relation; this changes only the regional electorate.
			var own := state.player.faction_id
			var old := float(support.get(own, 0.0))
			var shown := float(Elections.local_support(state, region).get(own, 0.0))  # the report reads as the bus strip does
			var gain := DomesticPolitics.campaign_gain(state, region)
			for key in support:
				support[key] = old + gain if String(key) == own else float(support[key]) * (1.0 - old - gain) / maxf(0.000001, 1.0 - old)
			# Store against current national support so Elections.local_support applies it once.
			var total := 0.0
			for f in state.country.factions:
				var anchor := float(region.support_anchor.get(f.id, f.support))
				var swing := f.support / anchor if anchor > 0.0 else 1.0
				region.party_support[f.id] = float(support.get(f.id, 0.0)) / maxf(0.000001, swing)
				total += float(region.party_support[f.id])
			for key in region.party_support:
				region.party_support[key] = float(region.party_support[key]) / maxf(total, 0.000001)
			state.player.political_capital -= DomesticPolitics.CAMPAIGN_COST
			state.domestic.campaign_turn = state.turn
			# Regional work moves only the local electorate. Credibility and pledge
			# progress belong to OppositionActions.campaign, so the two never stack.
			var note := "%d/%02d/%02d — %s: campaign for %s; local support %.1f%% → %.1f%% (%.0f PC)." % [state.year, state.month, state.day, id.capitalize(), state.domestic.priority_bill_id.replace("_", " "), shown * 100.0, (shown + gain) * 100.0, DomesticPolitics.CAMPAIGN_COST]
			state.domestic.campaigns.append({"turn": state.turn, "region_id": id, "bill_id": state.domestic.priority_bill_id, "gain": gain, "report": note})
			if state.domestic.campaigns.size() > DomesticPolitics.LEDGER_LIMIT:
				state.domestic.campaigns.pop_front()
			return {"ok": true, "message": note}
		"promise":
			return _promise(state, args)
		# Favours (L3) on the pending government bill: {wing_id}.
		"favour_call_in":
			return Favours.call_in_vote(state, String(args.get("wing_id", "")))
		"favour_ask":
			return Favours.ask(state, String(args.get("wing_id", "")))
	return _error("Unknown domestic politics action.")

static func promise_reason(state: GameState, cp: Dictionary, offer: Dictionary) -> String:
	if cp.is_empty() or offer.is_empty():
		return "Choose a named counterpart and a specific offer."
	if state.domestic != null:
		if state.domestic.meeting_turn == state.turn:
			return "You can hold one bargaining meeting a month."
		var open := 0
		for p in state.domestic.promises:
			if String(p.status) == "open":
				open += 1
				if String(p.counterpart_id) == String(cp.id) and String(p.kind) == String(offer.kind) and String(p.target) == String(offer.target):
					return "You have already made that commitment and not delivered it yet."
		if open >= DomesticPolitics.MAX_OPEN_PROMISES:
			return "Deliver an outstanding promise before offering another."
	if state.player.political_capital < DomesticPolitics.MEETING_COST:
		return "Requires %.0f political capital." % DomesticPolitics.MEETING_COST
	if not state.player.in_government and String(offer.kind) == "campaign" and state.opposition.pledge_for(String(offer.target)).is_empty() and state.opposition.pledges.size() >= OppositionActions.MAX_PLEDGES:
		return "Your manifesto is already full."
	return ""

static func _promise(state: GameState, args: Dictionary) -> Dictionary:
	var cp := DomesticPolitics.counterpart(state, String(args.get("counterpart_id", "")))
	var offer := {}
	for option in DomesticPolitics.offers(state, cp):
		if String(option.id) == String(args.get("offer_id", "")):
			offer = option
	var reason := promise_reason(state, cp, offer)
	if reason != "":
		return _error(reason)
	DomesticPolitics.ensure(state)
	var domestic: DomesticPoliticsState = state.domestic
	state.player.political_capital -= DomesticPolitics.MEETING_COST
	domestic.meeting_turn = state.turn
	var p := {"id": domestic.next_promise_id, "counterpart_id": cp.id, "kind": offer.kind, "target": offer.target,
		"threshold": offer.threshold, "label": offer.label, "made_turn": state.turn, "due_turn": state.turn + DomesticPolitics.PROMISE_MONTHS,
		"status": "open", "progress": 0, "evaluated_turn": state.turn, "resolved_turn": -1, "report": ""}
	domestic.next_promise_id += 1
	if domestic.promises.size() >= DomesticPolitics.LEDGER_LIMIT:
		for i in range(domestic.promises.size()):
			if String(domestic.promises[i].status) != "open":
				domestic.promises.remove_at(i)
				break
	domestic.promises.append(p)
	var promised_to := DomesticPolitics.counterpart_target(state, cp)
	if promised_to != null:
		CauseLedger.note(state, promised_to, "loyalty", CauseLedger.cause("promised", "promise_made", String(offer.target)))
	if not state.player.in_government and String(offer.kind) == "campaign" and state.opposition.pledge_for(String(offer.target)).is_empty():
		state.opposition.pledges.append({"bill_id": String(offer.target), "status": "pledged", "campaigns": 0})
	return {"ok": true, "message": "%s records your commitment: %s. Loyalty changes when delivery is judged." % [cp.name, offer.label]}

static func _error(message: String) -> Dictionary:
	return {"ok": false, "message": message}
