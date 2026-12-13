extends SceneTree
## Trail slice 2, S2-5: a commitment behind or judged short names what holds
## it back, each a figure another desk prints, with a lever; never invented.

const T = preload("res://scripts/native/testing/test_support.gd")
const P = preload("res://tests/native/test_regional_program_actions.gd")

const PORTFOLIO := "Interior"


func _initialize() -> void:
	var t := T.new()
	var state := P._state(ContentRepository.load_all())
	var ids: Array = state.regions.keys()
	ids.sort()
	var weak := String(ids[0])
	var strong := String(ids[1])
	for id in ids:
		(state.regions[id] as RegionState).control = "state"
	(state.regions[weak] as RegionState).state_reach = 0.2
	(state.regions[strong] as RegionState).state_reach = 0.9
	var row := {"status": "lagging", "condition": {"portfolio": ""},
		"reading": {"share": 0.1, "by_region": {weak: 0.1, strong: 0.1}}}
	var found := TrailObstacles.for_row(state, row)
	t.truth(found.any(func(o: Dictionary) -> bool: return String(o.id) == "enforcement:%s" % weak), "the low-reach region is named as the obstacle")
	t.truth(not found.any(func(o: Dictionary) -> bool: return String(o.id) == "enforcement:%s" % strong), "the well-reached one is not")
	(state.regions[weak] as RegionState).control = "separatist"
	t.truth(TrailObstacles.for_row(state, row).any(func(o: Dictionary) -> bool: return String(o.id) == "not_governed:%s" % weak), "a region the state does not govern says so")
	(state.regions[weak] as RegionState).control = "state"

	row["status"] = "on_track"
	t.equal(TrailObstacles.for_row(state, row), [], "a commitment on track names no obstacle")
	row["status"] = "broken"
	row["reading"] = {"share": 0.1, "by_region": {strong: 0.9}}
	var nothing := TrailObstacles.for_row(state, row)
	t.equal(nothing.map(func(o: Dictionary) -> String: return String(o.label)), [TrailObstacles.NOTHING], "with nothing measurable to blame it says so instead of inventing a cause")

	row["condition"] = {"portfolio": PORTFOLIO}
	var calm := TrailObstacles.for_row(state, row)
	t.truth(not calm.any(func(o: Dictionary) -> bool: return String(o.id) == "ministry_load"), "a ministry within capacity is not an obstacle")
	MinistryGate.commit(state, PORTFOLIO, 5.0, 12)
	var gate: Dictionary = MinistryGate.read_model(state)[PORTFOLIO]
	var loaded := TrailObstacles.for_row(state, row)
	var load: Array = loaded.filter(func(o: Dictionary) -> bool: return String(o.id) == "ministry_load")
	t.equal(load.size(), 1, "an overloaded ministry is")
	t.near(float(load[0].size), float(gate.workload) - float(gate.capacity), 1e-9, "sized by the same figures the cabinet desk prints")
	t.equal(String(load[0].lever.desk), "cabinet", "with the cabinet as its lever")
	t.truth(float(loaded[0].size) >= float(loaded[-1].size), "largest first")
	(state.ministries[PORTFOLIO] as MinistryState).funding_ratio = 0.6
	t.truth(TrailObstacles.for_row(state, row).any(func(o: Dictionary) -> bool: return String(o.id) == "funding_gap" and is_equal_approx(float(o.size), 0.4)), "an underfunded ministry is sized by its shortfall")
	state.ministers = state.ministers.filter(func(m: Minister) -> bool: return m.portfolio != PORTFOLIO)
	t.truth(TrailObstacles.for_row(state, row).any(func(o: Dictionary) -> bool: return String(o.id) == "minister" and String(o.label).contains("No one holds")), "an empty portfolio is named")
	for o in TrailObstacles.for_row(state, row):
		t.truth((o.lever as Dictionary).is_empty() or String(o.lever.desk) in TrailObstacles.DESKS, "%s opens a real desk" % o.id)
	quit(t.finish())
