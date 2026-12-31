class_name Alerts
extends RefCounted

## What is on the player's desk: situations awaiting a decision, then
## standing obligations. Regional unrest is not listed: half the country
## opens in it, and the map's UNREST chips already say where. Each row says where
## to go — a situation (`event_id`), a desk (`desk`) or a region
## (`region_id`) — so the rail can route a click. Soonest deadline first.

## An incident lapses to "ignore" after this many months.
const INCIDENT_WINDOW := 2
## The three-currencies gate: past this a ministry is nearly unable to take more.
const MINISTRY_OVERLOAD := 0.9


static func rows(state: GameState) -> Array:
	var out: Array = []
	for situation in state.pending_situations:
		var event := EventsSim.event_by_id(situation.event_id)
		if not EventsSim.audience_ok(state, event):
			continue
		var days := maxi(0, situation.deadline_day_index - state.day_index)
		out.append(_row(String(event.get("category", "Situation")), EventsSim.worded(state, event, "title", situation.target_country_id, situation.subject),
			"%d day%s left" % [days, "" if days == 1 else "s"], days,
			{"event_id": situation.event_id, "portrait": ApproachSim.portrait(state, event, situation.target_country_id),
			# A situation about a region also selects it on the map.
			"region_id": String(situation.subject.get("region_id", ""))}))
	if state.player != null and state.player.in_government:
		for portfolio in state.ministries:
			var ministry: MinistryState = state.ministries[portfolio]
			var load := ministry.workload / maxf(ministry.capacity, 0.001)
			if load > MINISTRY_OVERLOAD:
				out.append(_row("Ministry", "%s workload at %.0f%%" % [PortfolioName.of(portfolio), load * 100.0],
					"fund it, appoint a stronger minister, or wait", 0 if load > 1.0 else Relevance.DAYS_PER_MONTH, {"desk": "cabinet"}))
	var escalation: Dictionary = EscalationSim.read_model(state)
	var incident: Variant = escalation.get("incident")
	if bool(escalation.get("clash", false)):
		out.append(_row("Armed clash", "Fighting on the border", "end it: talks, mediation or ceasefire", 0, {"desk": "diplomacy"}))
	elif incident is Dictionary:
		var months := maxi(0, int(incident.get("turn", state.turn)) + INCIDENT_WINDOW - state.turn)
		var move := String(incident.get("move", ""))
		var actor := String(incident.get("actor_name", ""))
		# The sim's own label ("sabotages supply lines"), not the id (review 18 Nov, U9).
		var title := "%s %s" % [actor, EscalationSim.PROXY_MOVES[move][1]] if EscalationSim.PROXY_MOVES.has(move) else "%s: %s" % [actor, move.replace("_", " ")]
		out.append(_row("Incident", title,
			"respond this month" if months == 0 else "respond within %d month%s" % [months, "" if months == 1 else "s"],
			months * Relevance.DAYS_PER_MONTH, {"desk": "diplomacy"}))
	var confidence: Dictionary = ConfidenceSim.read_model(state)
	var last: Variant = confidence.get("last_vote")
	if bool(confidence.get("forced_this_month", false)) and last is Dictionary:
		out.append(_row("Confidence", "The chamber forced a confidence vote",
			"survived %d–%d" % [int(last["for"]), int(last["against"])] if bool(last["survived"]) else "the government fell",
			0, {"desk": "legislation"}))
	out.sort_custom(func(a, b): return int(a["days_left"]) < int(b["days_left"]))
	return out


static func _row(tag: String, title: String, due: String, days: int, route: Dictionary) -> Dictionary:
	var row := {"tag": tag, "title": title, "due_text": due, "days_left": days,
		"event_id": "", "region_id": "", "desk": ""}
	row.merge(route, true)
	return row
