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
		var f := Elections._faction(state, String(cp.faction_id))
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
			row.offers.append(option)
		counterparts.append(row)
	var regions: Array[Dictionary] = []
	var profiles: Dictionary = ContentRepository.load_all().get("catalogs", {}).get("regions_and_programs", {}).get("region_profiles", {})
	var ids: Array = state.regions.keys()
	ids.sort()
	for id in ids:
		var reason := DomesticPolitics.campaign_reason(state, String(id))
		regions.append({"id": id, "name": String(profiles.get(id, {}).get("name", String(id).capitalize())),
			"cost": DomesticPolitics.CAMPAIGN_COST, "reason": reason, "enabled": reason == "",
			"access": Elections.access(state.regions[id]), "local_support": float(Elections.local_support(state, state.regions[id]).get(state.player.faction_id, 0.0))})
	var record: Array[String] = []
	for r in state.election_history:
		if d != null and not d.pending_formation.is_empty() and int(d.pending_formation.get("history_index", -1)) == state.election_history.find(r):
			continue
		var partners: Array[String] = []
		for id in r.coalition_faction_ids:
			var f := Elections._faction(state, id)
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
			"decline_reason": "No other party won a seat, so there is no alternative government." if not rival_seated else ""}
	return {"priority_bill_id": "" if d == null else d.priority_bill_id, "priorities": priorities, "counterparts": counterparts,
		"regions": regions, "promises": promises, "record": record, "formation": formation,
		"campaigns": [] if d == null else d.campaigns.duplicate(true),
		# L9: the term's verdicts that will move the coming count, largest first, and where.
		"verdicts_felt": VerdictReactor.preview(state),
		"explanation": "Choose a priority, campaign in accessible regions, and bargain with named party or bloc representatives. Promises change loyalty only when delivered or broken."}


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
