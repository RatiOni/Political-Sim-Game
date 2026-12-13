extends SceneTree
## The ten programmes added for the "more state projects" request: each loads,
## previews in numbers, fits only where its data says, delivers over its duration
## and survives a save.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NEW_IDS := ["clinic_network", "school_building", "port_modernisation", "border_post", "rail_spur",
	"land_survey", "electrification", "police_academy", "housing_programme", "regional_university"]
const FIELDS := ["unemployment", "state_reach", "pressure", "development"]


static func _state(content: Dictionary) -> GameState:
	var state: GameState = GameFactory.new_campaign(content, {
		"country_id": "ardenia", "background_id": "none",
		"difficulty_id": "normal", "opening_role": "contextual", "seed": 424242,
	})
	BudgetSim.ensure_budget_state(state)
	MinistriesSim.ensure_ministries(state)
	return state


static func _defs(content: Dictionary) -> Dictionary:
	return content["catalogs"]["regions_and_programs"]["regional_programs"]


static func _row(state: GameState, region_id: String, id: String, content: Dictionary) -> Dictionary:
	for row in RegionalProgramActions.options_for(state, region_id, content):
		if row["id"] == id:
			return row
	return {}


static func _misfit(state: GameState, def: Dictionary) -> String:
	var ids: Array = state.regions.keys()
	ids.sort()
	for region_id in ids:
		if not region_id in def["allowed_regions"] and state.regions[region_id].control != "separatist":
			return region_id
	return ""


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepository.load_all()
	var defs := _defs(content)
	for id in NEW_IDS:
		t.truth(defs.has(id), "%s loads from the catalogue" % id)
		if not defs.has(id):
			continue
		var def: Dictionary = defs[id]
		var home := String(def["allowed_regions"][0])
		_test_preview(t, content, id, def, home)
		_test_fit(t, content, id, def, home)
		_test_delivery_and_save(t, content, id, def, home)
	quit(t.finish())


func _test_preview(t, content: Dictionary, id: String, def: Dictionary, home: String) -> void:
	var state := _state(content)
	var rows: Array = _row(state, home, id, content)["effects_preview"]
	var texts := "\n".join(rows.map(func(r): return String(r["text"])))
	var scale := RegionsSim._delivery_quality(state, String(def["portfolio"])) \
		* float((def.get("region_multipliers", {}) as Dictionary).get(home, 1.0))
	for field in FIELDS:
		var v := float(def["effects"].get(field, 0.0)) * scale * 100.0
		if v != 0.0:
			var shown := ("%+.0f" if field == "pressure" else "%+.1f") % v
			t.truth(texts.contains(shown), "%s preview shows %s %s: %s" % [id, field, shown, texts])
	var cost := "Costs %.0f M in total (%.0f M a month for %d months)" % [
		float(def["monthly_cost"]) * int(def["duration"]), float(def["monthly_cost"]), int(def["duration"])]
	t.truth(texts.contains(cost), "%s preview shows the exact cost" % id)


func _test_fit(t, content: Dictionary, id: String, def: Dictionary, home: String) -> void:
	var state := _state(content)
	t.truth(_row(state, home, id, content)["eligible"], "%s is allowed in %s" % [id, home])
	var away := _misfit(state, def)
	var row := _row(state, away, id, content)
	t.truth(not row["eligible"], "%s is refused in %s" % [id, away])
	t.truth(String(row["disabled_reason"]).contains(String(def["fit_note"])), "%s says why: %s" % [id, row["disabled_reason"]])
	var before := state.to_dict()
	t.truth(not RegionalProgramActions.start(state, away, id, content).get("ok", true), "%s start is refused in %s" % [id, away])
	t.equal(state.to_dict(), before, "%s refusal is atomic" % id)


func _test_delivery_and_save(t, content: Dictionary, id: String, def: Dictionary, home: String) -> void:
	var state := _state(content)
	var region: RegionState = state.regions[home]
	var launch := float(def.get("launch_pressure", 0.0))
	var before := {"unemployment": region.unemployment, "state_reach": region.state_reach,
		"pressure": region.pressure + launch, "development": region.development}
	t.truth(RegionalProgramActions.start(state, home, id, content).get("ok", false), "%s starts in %s" % [id, home])
	var scale := RegionsSim._delivery_quality(state, String(def["portfolio"])) \
		* float((def.get("region_multipliers", {}) as Dictionary).get(home, 1.0))
	var profiles := RegionsSim._region_profiles()
	var months := int(def["duration"])
	RegionsSim._advance_programs(state, profiles, _defs(content))
	var saved := state.to_dict()
	var loaded := GameState.from_dict(saved)
	t.equal(loaded.to_dict(), saved, "%s mid-run save round-trips" % id)
	t.equal((loaded.regional_programs[0] as RegionState.RegionalProgram).program_id, id, "%s survives the save" % id)
	for m in range(months - 1):
		t.equal(state.regional_programs.size(), 1, "%s still runs in month %d" % [id, m + 1])
		RegionsSim._advance_programs(state, profiles, _defs(content))
	t.equal(state.regional_programs.size(), 0, "%s ends after %d months" % [id, months])
	for field in FIELDS:
		t.near(float(region.get(field)) - float(before[field]), float(def["effects"].get(field, 0.0)) * scale, 1e-6,
			"%s moves %s by its full effect over the duration" % [id, field])
