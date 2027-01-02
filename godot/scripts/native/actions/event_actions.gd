class_name EventActions
extends RefCounted


static func resolve(state: GameState, event_id: String, option_id: String) -> Dictionary:
	if state == null or state.player == null:
		return _error("No campaign is active.")
	var situation := _pending(state, event_id)
	if situation == null:
		return _error("That situation is not waiting on a decision.")
	var event := EventsSim.event_by_id(event_id)
	if not EventsSim.audience_ok(state, event):
		return _error("This is a matter for the government, not the opposition.")
	var option := EventsSim.option_by_id(event, option_id)
	if option.is_empty():
		return _error("That is not one of the choices.")
	var reason := option_reason(state, option, situation.target_country_id, event, situation.subject)
	if reason != "":
		return _error(reason)
	EventsSim.charge_answer(state, event, option)
	state.pending_situations.erase(situation)
	var line := EventsSim.apply_option(state, event, option, situation, false)
	var message := "%s: %s." % [EventsSim.worded(state, event, "title", situation.target_country_id, situation.subject), String(option.get("label", option_id))]
	if line != "":
		message += " " + line
	return {"ok": true, "message": message}


static func option_reason(state: GameState, option: Dictionary, target := "", event: Dictionary = {}, subject: Dictionary = {}) -> String:
	var gate := EventsSim.gate_reason(state, option, target)
	if gate != "":
		return gate
	# L7: a movement that cannot be championed disables the option, so its cost is never charged.
	if str(option.get("on_apply", "")) == "movement_champion":
		gate = MovementsSim.champion_reason(state, str(subject.get("movement_id", "")))
		if gate != "":
			return gate
	var cost := EventsSim.option_cost(option)
	if EventsSim.answer_currency(event) == "pc" and state.player.political_capital < cost:
		return "Requires %.0f political capital." % cost
	return ""


static func read_model(state: GameState) -> Array:
	var rows: Array = []
	if state == null:
		return rows
	for situation in state.pending_situations:
		var event := EventsSim.event_by_id(situation.event_id)
		if event.is_empty() or not EventsSim.audience_ok(state, event):
			continue
		var options: Array = []
		for option in event.get("options", []):
			var reason := option_reason(state, option, situation.target_country_id, event, situation.subject)
			var currency := EventsSim.answer_currency(event)
			var row := {
				"id": String(option.get("id", "")),
				"label": EventsSim.filled(state, event, String(option.get("label", "")), situation.target_country_id, situation.subject),
				"description": EventsSim.filled(state, event, String(option.get("description", "")), situation.target_country_id, situation.subject),
				"currency": currency,
				"eligible": reason == "",
				"disabled_reason": reason,
				"is_default": String(option.get("id", "")) == String(event.get("default_option_id", "")),
				"preview": OptionPreview.lines(state, option, situation.target_country_id, event, situation.subject),
				"effects_preview": OptionPreview.rows(state, option, situation.target_country_id, event, situation.subject),
			}
			if RegionDecisions.opens_record(str(option.get("on_apply", ""))):
				row["record_rule"] = Trail.record_rule()
			if currency == "ministry":
				row["portfolio"] = EventsSim.FOREIGN_PORTFOLIO
				row["added_load"] = EventsSim.option_load(event, option)
				var gate := MinistryGate.load_of(state, EventsSim.FOREIGN_PORTFOLIO)
				row["load_after"] = (float(gate["workload"]) + float(row["added_load"])) / float(gate["capacity"])
			else:
				row["cost"] = EventsSim.option_cost(option)
				row["pc_cost"] = EventsSim.option_cost(option)
			options.append(row)
		rows.append({
			"event_id": situation.event_id,
			"arrived_turn": situation.arrived_turn,
			"title": EventsSim.worded(state, event, "title", situation.target_country_id, situation.subject),
			"description": EventsSim.worded(state, event, "description", situation.target_country_id, situation.subject),
			"leader_id": ApproachSim.leader_id(state, event, situation.target_country_id),
			"leader_name": ApproachSim.leader_name(state, event, situation.target_country_id),
			"approach_kind": ApproachSim.kind_of(event),
			"portrait": ApproachSim.portrait(state, event, situation.target_country_id),
			"category": String(event.get("category", "")),
			"days_left": maxi(0, situation.deadline_day_index - state.day_index),
			"target_country": _country_name(state, situation.target_country_id),
			"lapse_cost": EventsSim.lapse_cost(state, situation.event_id, situation.target_country_id, situation.subject),
			"options": options,
		})
	return rows


static func _pending(state: GameState, event_id: String) -> Situation:
	for s in state.pending_situations:
		if s.event_id == event_id:
			return s
	return null


static func _country_name(state: GameState, country_id: String) -> String:
	for c in state.world:
		if c.id == country_id:
			return c.name
	return ""


static func _error(message: String) -> Dictionary:
	return {"ok": false, "error": message}
