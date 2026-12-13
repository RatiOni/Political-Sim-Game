extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")

func _initialize() -> void:
	var t := T.new()
	var clean := GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "seed": 19})
	HouseholdsSim.ensure_households(clean)
	var harmed := GameState.from_dict(clean.to_dict())
	harmed.security.civilian_hardship = 0.8
	harmed.security.displaced = 0.6
	for month in 24:
		HouseholdsSim.simulate(clean)
		HouseholdsSim.simulate(harmed)
	var local: HouseholdGroupState = harmed.households["vetrenka:urban_workers"]
	var control: HouseholdGroupState = clean.households["vetrenka:urban_workers"]
	t.truth(local.hardship > control.hardship + 0.1, "civilian harm raises local household hardship")
	t.truth(local.confidence < control.confidence, "civilian harm weakens local confidence")
	t.near(harmed.households["vashtera:urban_workers"].hardship, clean.households["vashtera:urban_workers"].hardship, 0.000001, "local harm does not directly alter another region")
	var before := local.hardship
	harmed.security.civilian_hardship = 0.0
	harmed.security.displaced = 0.0
	for month in 24:
		HouseholdsSim.simulate(harmed)
	t.truth(local.hardship < before, "hardship eases when civilian conditions recover")
	quit(t.finish())
