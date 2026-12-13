extends SceneTree
## A governor caps the land claims processed in one region this year and
## offers calm in return. Accepting halves the
## pace there for a year; overruling keeps the pace and stirs unrest.

const T = preload("res://scripts/native/testing/test_support.gd")
const Monthly = preload("res://tests/native/test_trail_monthly.gd")
const E = preload("res://tests/native/test_event_truth.gd")


static func _land_state() -> GameState:
	var s: GameState = Monthly.PC._state()
	Monthly.PC._strength(s, 1.0)
	for r: RegionState in s.regions.values():
		r.state_reach = 1.0
		r.control = "state"
	Monthly.PC._enact(s, "land_reform_act")
	s.player.political_capital = 100.0
	return s


static func _share(s: GameState, region_id: String) -> float:
	for h: HouseholdGroupState in s.households.values():
		if h.region_id == region_id and h.group_id == "rural_households":
			return h.land_transfer_share
	return -1.0


func _initialize() -> void:
	var t := T.new()
	var none: GameState = Monthly.PC._state()
	t.truth(not EventsSim.condition_met(none, "land_claims_waiting"), "without the land reform no governor caps anything")
	t.equal(E._land(none, "governor_caps_land"), null, "and the event does not land")
	var paces := {}
	for option in ["accept_cap", "overrule"]:
		var s := _land_state()
		t.truth(EventsSim.condition_met(s, "land_claims_waiting"), "with the reform in force, claims are waiting")
		var sit := E._land(s, "governor_caps_land")
		var rid := String(sit.subject.region_id)
		t.truth(E._description(s, sit).contains(String(sit.subject.region)), "the story names the region (%s)" % sit.subject.region)
		var pressure := (s.regions[rid] as RegionState).pressure
		var before := _share(s, rid)
		EventActions.resolve(s, "governor_caps_land", option)
		for i in 3:
			Monthly.PC._pulse(s)
		paces[option] = _share(s, rid) - before
		if option == "accept_cap":
			t.near((s.regions[rid] as RegionState).pressure, maxf(0.0, pressure - EventSubject.GOVERNOR_PRESSURE), 1e-6, "accepting calms the district")
			t.equal(PolicyConsequences.cap_pace(s, rid), PolicyConsequences.LAND_CAP_PACE, "and caps its claims")
			s.turn += EventSubject.GOVERNOR_CAP_MONTHS
			t.equal(PolicyConsequences.cap_pace(s, rid), 1.0, "for a year, then the cap ends")
		else:
			t.near((s.regions[rid] as RegionState).pressure, minf(1.0, pressure + EventSubject.GOVERNOR_PRESSURE), 1e-6, "overruling stirs the district")
			t.equal(PolicyConsequences.cap_pace(s, rid), 1.0, "and keeps the full pace")
	t.truth(float(paces.accept_cap) > 0.0 and float(paces.accept_cap) < float(paces.overrule), "claims still move under the cap, but slower (%.4f vs %.4f)" % [float(paces.accept_cap), float(paces.overrule)])
	quit(t.finish())
