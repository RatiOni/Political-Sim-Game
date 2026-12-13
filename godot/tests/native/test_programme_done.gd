extends SceneTree
## A programme that runs to completion is news, a line in the Record, and a
## lasting mark on its region (programmes_done, read by the living map).

const T = preload("res://scripts/native/testing/test_support.gd")
const P = preload("res://tests/native/test_regional_program_actions.gd")

const REGION := "anera"
const PROGRAMME := "public_works"


func _initialize() -> void:
	var t := T.new()
	var content := ContentRepository.load_all()
	var state := P._state(content)
	t.truth(bool(RegionalProgramActions.start(state, REGION, PROGRAMME, content).get("ok", false)), "the programme starts")
	var duration: int = state.regional_programs[-1].duration
	var region: RegionState = state.regions[REGION]
	var name := String(RegionsSim._program_definitions()[PROGRAMME]["name"])
	var region_name := String(RegionsSim._region_profiles()[REGION]["name"])
	for i in duration - 1:
		state.turn += 1
		RegionsSim.simulate(state)
	t.equal(region.programmes_done, [], "a programme still running has left nothing behind")
	t.truth(not state.monthly_news.any(func(n: Dictionary) -> bool: return String(n["key"]) == "programme_done"), "and is not news yet")
	t.equal(DomesticPoliticsModel.programme_lines(state, RegionsSim._region_profiles()), [] as Array[String], "nor in the Record")
	state.turn += 1
	RegionsSim.simulate(state)
	t.equal(region.programmes_done, [{"program_id": PROGRAMME, "month": state.turn}], "on its last month the region keeps the completed programme")
	var news: Array = state.monthly_news.filter(func(n: Dictionary) -> bool: return String(n["key"]) == "programme_done")
	t.equal(news.size(), 1, "its completion is the month's news")
	t.truth(String(news[0]["text"]).contains(name) and String(news[0]["text"]).contains(region_name), "naming the programme and the region (%s)" % news[0]["text"])
	var lines := DomesticPoliticsModel.programme_lines(state, RegionsSim._region_profiles())
	t.equal(lines.size(), 1, "the Record lists it")
	t.truth(lines[0].contains(name) and lines[0].contains(region_name) and lines[0].contains(TrailText.month_year(state, state.turn)), "with its month (%s)" % lines[0])
	t.truth(DomesticPoliticsModel.build(state)["record"].has(lines[0]), "on the domestic politics desk")
	var copy := GameState.from_dict(state.to_dict())
	t.equal((copy.regions[REGION] as RegionState).programmes_done, region.programmes_done, "a reload keeps it")
	var old := RegionState.from_dict({"id": REGION})
	t.equal(old.programmes_done, [], "a region saved before this reads as having none")
	quit(t.finish())
