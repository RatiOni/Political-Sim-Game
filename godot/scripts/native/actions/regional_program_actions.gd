class_name RegionalProgramActions
extends RefCounted


static func options_for(state: GameState, region_id: String, content: Dictionary) -> Array:
	var definitions := _definitions(content)
	var ids: Array = definitions.keys()
	ids.sort()
	var rows: Array = []
	for raw_id in ids:
		var program_id := String(raw_id)
		var definition: Dictionary = definitions[program_id]
		var reason := _disabled_reason(state, region_id, program_id, definition)
		rows.append({
			"id": program_id,
			"name": String(definition.get("name", program_id.capitalize())),
			"short_name": String(definition.get("short_name", definition.get("name", program_id.capitalize()))),
			"body": String(definition.get("body", "")),
			"portfolio": String(definition.get("portfolio", "")),
			"currency": "ministry",
			"added_load": MinistryGate.PROGRAMME_LOAD,
			"duration": int(definition.get("duration", 0)),
			"monthly_cost": float(definition.get("monthly_cost", 0.0)),
			"eligible": reason.is_empty(),
			"disabled_reason": reason,
			"effects_preview": preview(state, region_id, definition),
			"record_rule": Trail.record_rule(),
		})
	return rows


## Hover rows [{text, tone}]: the whole programme in this region, with today's
## delivery quality, from the numbers RegionsSim applies month by month.
static func preview(state: GameState, region_id: String, definition: Dictionary) -> Array:
	var months := int(definition.get("duration", 0))
	var fit := float((definition.get("region_multipliers", {}) as Dictionary).get(region_id, 1.0))
	var scale := RegionsSim._delivery_quality(state, String(definition.get("portfolio", ""))) * fit
	var fx: Dictionary = definition.get("effects", {})
	var out: Array = []
	for row in [["unemployment", "Unemployment %+.1f pts", -1], ["state_reach", "State reach %+.1f", 1], ["pressure", "Unrest %+.0f", -1], ["development", "Development %+.1f", 1]]:
		var v := float(fx.get(row[0], 0.0)) * scale
		if v != 0.0:
			out.append({"text": (String(row[1]) + " over %s") % [v * 100.0, OptionPreview.months(months)], "tone": int(signf(v)) * int(row[2])})
	out.append({"text": "Costs %.0f M in total (%.0f M a month for %s)" % [float(definition.get("monthly_cost", 0.0)) * months, float(definition.get("monthly_cost", 0.0)), OptionPreview.months(months)], "tone": -1})
	var launch := float(definition.get("launch_pressure", 0.0))
	if launch != 0.0:
		out.append({"text": "Unrest %+.0f at launch" % (launch * 100.0), "tone": -int(signf(launch))})
	for f in state.country.factions:
		var loyalty := float((definition.get("faction_loyalty_deltas", {}) as Dictionary).get(f.id, 0.0))
		if loyalty != 0.0:
			out.append({"text": "%s loyalty %+.0f" % [f.name, loyalty * 100.0], "tone": int(signf(loyalty))})
	for f in state.country.factions:
		var support := float((definition.get("regional_support_deltas", {}) as Dictionary).get(f.id, 0.0)) * scale
		if support != 0.0:
			out.append({"text": "%s support here %+.1f pts" % [f.name, support * 100.0], "tone": 0})
	return out


static func start(state: GameState, region_id: String, program_id: String,
		content: Dictionary) -> Dictionary:
	var definitions := _definitions(content)
	if not definitions.has(program_id):
		return _fail("Unknown regional programme.")
	var definition: Dictionary = definitions[program_id]
	var reason := _disabled_reason(state, region_id, program_id, definition)
	if not reason.is_empty():
		return _fail(reason)

	var region: RegionState = state.regions[region_id]
	var programme := RegionState.RegionalProgram.new()
	programme.id = "%s:%s:%d" % [program_id, region_id, state.turn]
	programme.program_id = program_id
	programme.region_id = region_id
	programme.started_turn = state.turn
	programme.duration = int(definition.get("duration", 0))
	programme.monthly_cost = float(definition.get("monthly_cost", 0.0))

	region.pressure = clampf(region.pressure + float(definition.get("launch_pressure", 0.0)), 0.0, 1.0)
	var loyalty_raw: Variant = definition.get("faction_loyalty_deltas", {})
	if loyalty_raw is Dictionary:
		for faction in state.country.factions:
			if (loyalty_raw as Dictionary).has(faction.id):
				var granted := float((loyalty_raw as Dictionary)[faction.id])
				# Remembered as something given only by a party it pleased.
				CauseLedger.shift(state, faction, "loyalty", granted, CauseLedger.cause("gave" if granted > 0.0 else "event",
					"programme_started", programme.id, String(definition.get("name", program_id))))
	state.regional_programs.append(programme)
	TrailProgrammes.open(state, programme, definition, _region_name(content, region_id))

	var modifier := Modifier.new()
	modifier.id = "regional_program_%s" % programme.id
	modifier.source = "%s (%s)" % [String(definition.get("name", program_id)), _region_name(content, region_id)]
	modifier.target = "budget_expenditure"
	modifier.magnitude = programme.monthly_cost * 12.0
	modifier.onset_delay = 0
	modifier.ramp_duration = 1
	modifier.hold_duration = programme.duration
	modifier.decay_duration = 0
	modifier.source_id = programme.id
	modifier.institutional = false
	state.modifiers.append(modifier)
	return {"ok": true, "program_id": program_id, "region_id": region_id}


static func _disabled_reason(state: GameState, region_id: String, _program_id: String,
		definition: Dictionary) -> String:
	if state == null or state.player == null or state.country == null:
		return "No campaign is active."
	if not state.player.in_government:
		return "Only a government can launch regional programmes."
	if not state.regions.has(region_id) or not (state.regions[region_id] is RegionState):
		return "Unknown region."
	for active in state.regional_programs:
		if active is RegionState.RegionalProgram and active.region_id == region_id:
			return "This region already has an active programme."
	var allowed_raw: Variant = definition.get("allowed_regions", [])
	if allowed_raw is Array and not (allowed_raw as Array).is_empty() and not region_id in (allowed_raw as Array):
		var fit_note := String(definition.get("fit_note", ""))
		return "This programme is not available in the selected region." + ("" if fit_note.is_empty() else " " + fit_note)
	var region: RegionState = state.regions[region_id]
	var blocked_raw: Variant = definition.get("blocked_controls", [])
	if blocked_raw is Array and region.control in (blocked_raw as Array):
		return "The government cannot operate this programme under the region's current control."
	return MinistryGate.reason(state, String(definition.get("portfolio", "")), MinistryGate.PROGRAMME_LOAD)


static func _definitions(content: Dictionary) -> Dictionary:
	var catalogs_raw: Variant = content.get("catalogs", {})
	if not (catalogs_raw is Dictionary):
		return {}
	var regional_raw: Variant = (catalogs_raw as Dictionary).get("regions_and_programs", {})
	if not (regional_raw is Dictionary):
		return {}
	var definitions_raw: Variant = (regional_raw as Dictionary).get("regional_programs", {})
	return definitions_raw as Dictionary if definitions_raw is Dictionary else {}


static func _region_name(content: Dictionary, region_id: String) -> String:
	var catalogs: Dictionary = content.get("catalogs", {})
	var regional: Dictionary = catalogs.get("regions_and_programs", {})
	var profiles: Dictionary = regional.get("region_profiles", {})
	var profile: Dictionary = profiles.get(region_id, {})
	return String(profile.get("name", region_id.capitalize()))


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "error": message}
