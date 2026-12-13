extends SceneTree

## A region's dossier lists what the player did there, dated and only from
## what the game recorded; a region nobody acted on lists nothing.

const T = preload("res://scripts/native/testing/test_support.gd")
const P = preload("res://tests/native/test_regional_program_actions.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")

const REGION := "anera"
const ELSEWHERE := "darev"
const PROGRAMME := "public_works"


func _initialize() -> void:
	var t := T.new()
	var content := ContentRepository.load_all()
	var state := P._state(content)
	var snap := func() -> Dictionary: return {"trail": TrailModel.build(state), "date": NativeGameScript._date_section(state)}
	var row := func(id: String) -> Dictionary:
		var r: RegionState = state.regions[id]
		return {"id": id, "programmes_done": r.programmes_done.duplicate(true)}
	t.equal(RegionHistory.lines(snap.call(), row.call(REGION)), [] as Array[String], "before anything is done, Anera lists nothing")
	t.truth(bool(RegionalProgramActions.start(state, REGION, PROGRAMME, content).get("ok", false)), "the programme starts")
	var started := TrailText.month_year(state, state.turn)
	var name := String(RegionsSim._program_definitions()[PROGRAMME]["name"])
	var lines := RegionHistory.lines(snap.call(), row.call(REGION))
	t.equal(lines.size(), 1, "a running programme is one line (%s)" % [lines])
	if lines.size() == 1:
		t.truth(lines[0].begins_with(name) or lines[0].contains(name), "naming it (%s)" % lines[0])
		t.truth(lines[0].contains("started %s" % started), "with the month it started")
		t.truth(lines[0].contains(" here.") and lines[0].contains("You promised: "), "and how much reached this region")
		t.truth(not lines[0].contains("_") and not lines[0].contains("{"), "in plain words")
	t.equal(RegionHistory.lines(snap.call(), row.call(ELSEWHERE)), [] as Array[String], "a region it never touched lists nothing")
	var duration: int = state.regional_programs[-1].duration
	for i in duration:
		state.turn += 1
		RegionsSim.simulate(state)
	var done := RegionHistory.lines(snap.call(), row.call(REGION))
	var finished := "%s finished in %s." % [name, TrailText.month_year(state, int((state.regions[REGION] as RegionState).programmes_done[0]["month"]))]
	t.truth(done.has(finished), "once finished it says so, dated (%s)" % [done])
	t.equal(RegionHistory.month_year({"year": 1994, "month": 3, "turn": 12}, 10), "January 1994", "months count back from today")
	t.equal(RegionHistory.month_year({"year": 1994, "month": 1, "turn": 12}, 11), "December 1993", "across the new year")
	var waiting := {"trail": {"open": [{"title": "Minimum Wage Increase Act", "opened_text": "January 1994", "status_label": "Waiting for the vote", "review_text": "After the vote",
		"where": [{"id": REGION, "name": "Anera", "share": -1.0}], "hover": {"claim": []}}]}, "date": {}}
	t.equal(RegionHistory.lines(waiting, {"id": REGION}), ["Minimum Wage Increase Act, started January 1994. Waiting for the vote."] as Array[String], "a law with no share yet says only that it waits")
	quit(t.finish())
