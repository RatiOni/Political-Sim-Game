class_name DomesticPoliticsModel
extends RefCounted

static func build(state: GameState) -> Dictionary:
	var d: DomesticPoliticsState = state.domestic
	var priorities: Array[Dictionary] = []
	for law in LawActions.catalog_laws():
		if law.tier != "executive_order":
			priorities.append({"id": law.id, "name": law.name})
	var counterparts: Array[Dictionary] = []
	for cp in DomesticPolitics.counterpart_rows(state):
		var row: Dictionary = cp.duplicate(true)
		var f := state.country.faction(String(cp.faction_id))
		row.loyalty = f.loyalty if f != null else 0.0
		if f != null:
			for w in f.wings:
				if w.id == String(cp.wing_id):
					row.loyalty = w.loyalty
		# The list under the mood line (L1): the party's figures on a party row, the bloc's on a bloc row.
		var target := DomesticPolitics.counterpart_target(state, cp)
		if target is Faction:
			row.why = {"loyalty": CauseLedger.explain(state, target, "loyalty"), "support": CauseLedger.explain(state, target, "support")}
		elif target != null:
			row.why = {"loyalty": CauseLedger.explain(state, target, "loyalty")}
			var leader := BlocLeaders.leader_block(state, f, target)
			if not leader.is_empty():
				row.leader = leader
			row.favours = Favours.desk(state, (target as Faction.Wing).id)
		row.offers = []
		for offer in DomesticPolitics.offers(state, cp):
			var option: Dictionary = offer.duplicate(true)
			option.reason = DomesticPoliticsActions.promise_reason(state, cp, offer)
			option.cost = DomesticPolitics.MEETING_COST
			option.enabled = String(option.reason) == "" and (d == null or d.pending_formation.is_empty())
			option.effects_preview = _promise_preview(state, cp, offer)
			row.offers.append(option)
		counterparts.append(row)
	var regions: Array[Dictionary] = []
	var profiles: Dictionary = ContentRepository.load_all().get("catalogs", {}).get("regions_and_programs", {}).get("region_profiles", {})
	var ids: Array = state.regions.keys()
	ids.sort()
	for id in ids:
		var reason := DomesticPolitics.campaign_reason(state, String(id))
		var local := float(Elections.local_support(state, state.regions[id]).get(state.player.faction_id, 0.0))
		regions.append({"id": id, "name": String(profiles.get(id, {}).get("name", String(id).capitalize())),
			"cost": DomesticPolitics.CAMPAIGN_COST, "reason": reason, "enabled": reason == "",
			"access": Elections.access(state.regions[id]), "local_support": local,
			"effects_preview": _campaign_preview(state, state.regions[id], local)})
	var record: Array[String] = []
	for r in state.election_history:
		if d != null and not d.pending_formation.is_empty() and int(d.pending_formation.get("history_index", -1)) == state.election_history.find(r):
			continue
		var partners: Array[String] = []
		for id in r.coalition_faction_ids:
			var f := state.country.faction(id)
			partners.append(id if f == null else f.name)
		var office := "retained government" if r.player_in_government else "remained in opposition"
		if r.player_gained_office:
			office = "entered government"
		elif r.player_lost_office:
			office = "left office for opposition"
		record.append("%d/%02d — %d seats (%+d); %s. Government: %s. Manifesto: %d delivered, %d broken." % [r.year, r.month,
			int(r.final_seats.get(state.player.faction_id, 0)), int(r.seat_changes.get(state.player.faction_id, 0)), office, ", ".join(partners), int(r.mandate.get("delivered", 0)), int(r.mandate.get("broken", 0))])
	for report in state.campaign_meta.get("term_reports", []):
		record.append("Term ending %s: %s — %s" % [report.get("turn", ""), report.get("grade", ""), report.get("headline", "")])
	record.append_array(programme_lines(state, profiles))
	var promises: Array[Dictionary] = []
	if d != null:
		for p in d.promises:
			var row: Dictionary = p.duplicate(true)
			var cp := DomesticPolitics.counterpart(state, String(p.counterpart_id))
			row.counterpart_name = cp.get("name", "Counterpart")
			row.months_left = maxi(0, int(p.due_turn) - state.turn)
			promises.append(row)
			if String(p.status) != "open":
				record.append(String(p.get("report", "%s: %s — %s" % [row.counterpart_name, p.status, p.label])))
	var formation := {}
	if d != null and not d.pending_formation.is_empty():
		var r: ElectionResult = state.election_history[int(d.pending_formation.history_index)]
		var seats: Array[String] = []
		for f in state.country.factions:
			seats.append("%s %d (%+d)" % [f.name, int(r.final_seats.get(f.id, 0)), int(r.seat_changes.get(f.id, 0))])
		var rival_seated := state.country.factions.any(func(f: Faction): return f.id != state.player.faction_id and f.seats > 0)
		formation = {"title": "Election counted — choose your next government", "count": "; ".join(seats),
			"turnout": r.turnout, "options": Elections.coalition_options(state), "can_decline": rival_seated,
			"leaving_office": bool(d.pending_formation.get("was_governing", false)),
			"decline_reason": "No other party won a seat, so there is no alternative government." if not rival_seated else ""}
	return {"priority_bill_id": "" if d == null else d.priority_bill_id, "priorities": priorities, "counterparts": counterparts,
		"regions": regions, "promises": promises, "record": record, "formation": formation,
		"campaigns": [] if d == null else d.campaigns.duplicate(true),
		# L9: the term's verdicts that will move the coming count, largest first, and where.
		"verdicts_felt": VerdictReactor.preview(state),
		"explanation": "Pick a priority, campaign in the regions you can reach and bargain with named people from parties or blocs. A promise moves loyalty only once you keep it or break it."}


## What a promise is worth kept and broken, before it is made.
static func _promise_preview(state: GameState, cp: Dictionary, offer: Dictionary) -> Array:
	var rows: Array = [
		{"text": "If kept: loyalty %+.0f, approval %+.1f pts" % [DomesticPolitics.KEPT_LOYALTY * 100.0, DomesticPolitics.KEPT_APPROVAL * 100.0], "tone": 1},
		{"text": "If broken: loyalty %+.0f, approval %+.1f pts" % [DomesticPolitics.BROKEN_LOYALTY * 100.0, DomesticPolitics.BROKEN_APPROVAL * 100.0], "tone": -1}]
	if String(cp.get("wing_id", "")) != "" and state.player.in_government:
		rows.append({"text": "If kept, the bloc owes you a favour", "tone": 1})
	if String(offer.kind) in DomesticPolitics.GOVERNMENT_ONLY_PROMISES:
		rows.append({"text": "If you leave office it lapses, with no penalty", "tone": 0})
	elif not state.player.in_government and state.opposition.pledge_for(String(offer.target)).is_empty():
		rows.append({"text": "Goes on your manifesto", "tone": 0})
	return rows


## What a regional campaign would do here today.
static func _campaign_preview(state: GameState, region: RegionState, local: float) -> Array:
	if Elections.access(region) <= 0.0:
		return []
	var gain := DomesticPolitics.campaign_gain(state, region)
	var rows: Array = [{"text": "Your support here %+.1f pts (%.1f%% → %.1f%%)" % [gain * 100.0, local * 100.0, (local + gain) * 100.0], "tone": 1}]
	if is_zero_approx(gain):
		rows = [{"text": "Your support here is at its ceiling of %.0f%%" % (DomesticPolitics.LOCAL_CEILING * 100.0), "tone": 0}]
	if state.domestic != null:
		rows.append_array(DomesticPolitics.campaign_promise_rows(state, state.domestic.priority_bill_id))
	return rows


## One Record line per programme that ran to completion, oldest first.
static func programme_lines(state: GameState, profiles: Dictionary) -> Array[String]:
	var definitions := RegionsSim._program_definitions()
	var done: Array = []
	for id in state.regions:
		for row in (state.regions[id] as RegionState).programmes_done:
			done.append([int(row["month"]), String(id), String(row["program_id"])])
	done.sort()
	var out: Array[String] = []
	for d in done:
		var name := String(definitions.get(d[2], {}).get("name", String(d[2]).capitalize()))
		var region := String(profiles.get(d[1], {}).get("name", String(d[1]).capitalize()))
		out.append("%s — %s completed in %s." % [TrailText.month_year(state, int(d[0])), name, region])
	return out
