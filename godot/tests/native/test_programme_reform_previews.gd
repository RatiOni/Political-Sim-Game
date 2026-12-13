extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepository.load_all()
	var state := GameFactory.new_campaign(content, {"country_id": "ardenia", "background_id": "none",
		"difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	var def: Dictionary = content["catalogs"]["regions_and_programs"]["regional_programs"]["industrial_recovery"]
	var rows: Array = RegionalProgramActions.options_for(state, "zavost", content)
	t.truth(rows.all(func(r): return not (r["effects_preview"] as Array).is_empty()), "every programme says what it does")
	var quality := RegionsSim._delivery_quality(state, String(def["portfolio"]))
	var want := "Unemployment %+.1f pts" % (float(def["effects"]["unemployment"]) * quality * float(def["region_multipliers"]["zavost"]) * 100.0)
	var row: Array = RegionalProgramActions.preview(state, "zavost", def)
	t.truth(String(row[0]["text"]).begins_with(want), "uses delivery quality and regional fit: %s" % row[0]["text"])
	t.equal(row[0]["tone"], 1, "fewer jobless is good")
	t.truth(row.any(func(r): return String(r["text"]).begins_with("Costs %.0f M in total" % (float(def["monthly_cost"]) * int(def["duration"]))) and r["tone"] == -1), "cost is stated as bad")
	t.truth(RegionalProgramActions.preview(state, "karsen", def)[0]["text"] != row[0]["text"], "another region fits differently")

	var objective: Dictionary = ReformSim.ranked(state)[0]
	t.truth(String(objective["effects_preview"][0]["text"]).begins_with("Finance workload"), "government: workload first")
	state.player.in_government = false
	t.truth(not ReformSim.ranked(state)[0]["effects_preview"].any(func(r): return String(r["text"]).contains("workload")), "opposition: no workload")
	var held: Array = OrientationActions.preview(state, "concert_application")
	t.equal(held[0]["text"], String(ForeignSim.milestone("concert_application")["body"]), "a milestone says what it contains")
	t.truth(not OrientationActions.preview(state, "isf_renegotiate").any(func(r): return r["text"] == ""), "a verb with no milestone adds no empty row")
	quit(t.finish())
