extends SceneTree

## The opening invitation: the most pressured governed region, its issue and a
## live figure, only when nothing needs the player.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")


func _top_governed(s: GameState) -> RegionState:
	var best: RegionState = null
	for r: RegionState in s.regions.values():
		if r.control != "separatist" and r.issue_id != "" and r.pressure >= Invitation.CALM_PRESSURE \
				and (best == null or r.pressure > best.pressure):
			best = r
	return best


func _initialize() -> void:
	var t = TestSupportScript.new()
	var s: GameState = Fixtures._state("government", 818181)
	var inv := Invitation.build(s, [])
	t.truth(not inv.is_empty(), "the opening campaign has an invitation")
	var top := _top_governed(s)
	t.equal(String(inv.region_id), top.id, "it names the most pressured governed region")
	t.equal(String(inv.issue_id), top.issue_id, "with that region's defining issue")
	t.near(float(inv.figure.value), top.unemployment, 1e-9, "and its live unemployment")
	t.truth(String(inv.text).contains("%d%%" % roundi(top.unemployment * 100.0)) and not String(inv.text).contains("{"),
		"the line carries the live figure: %s" % inv.text)
	for id in ["absent_state", "administrative_overload", "customs_capture", "eastern_frontier", "highland_corridor",
			"industrial_reckoning", "land_settlement", "orchard_credit", "unsettled_ceasefire", "western_lifeline",
			"kesla_floodplain", "last_seams"]:
		t.truth(Invitation.QUESTIONS.has(id) and String(Invitation.QUESTIONS[id]).length() <= 30, "a short question for %s" % id)
	for rid in s.regions:
		var fig := Invitation.FIGURE.format({"pct": "100%", "region": Invitation.region_label(String(rid))})
		t.truth(fig.length() <= 30, "figure fits 30 for %s: %s" % [rid, fig])
	t.equal(Invitation.build(s, [{"title": "a vote"}]), {}, "empty while something needs the player")

	top.control = "separatist"
	top.pressure = 1.0
	var after := Invitation.build(s, [])
	t.truth(after.is_empty() or String(after.region_id) != top.id, "a separatist region is never chosen")

	for r: RegionState in s.regions.values():
		r.pressure = 0.0
	t.equal(Invitation.build(s, []), {}, "every region calm: no invitation")

	quit(t.finish())
