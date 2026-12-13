extends SceneTree

## The first reading judges a law against its own authored schedule (onset
## delay, then ramp, from the catalogue), not a straight line, and is never a
## verdict: on course (on_track) or behind (lagging). Only the review settles.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const LAW := "minimum_wage_act"


func _test_schedule_reads_the_catalogue(t) -> void:
	var m: Dictionary = LawDelivery._channel(LAW)
	var onset := int(m.onset_delay)
	var ramp := int(m.ramp_duration)
	t.equal(LawDelivery.scheduled(LAW, onset), 0.0, "nothing is due before the onset delay has run")
	t.near(LawDelivery.scheduled(LAW, onset + ramp / 2), float(ramp / 2) / float(ramp), 1e-9, "half the ramp is due half way up it")
	t.equal(LawDelivery.scheduled(LAW, onset + ramp + 3), 1.0, "all of it is due once the ramp is done")
	t.equal(LawDelivery.scheduled("no_such_law", 4), -1.0, "a law with no schedule has none")


func _test_planned_status_both_branches(t) -> void:
	# Same month and share; only the plan differs.
	t.equal(Trail.interim_status(6, 0, 12, 0.3, 0.3), "on_track", "a share keeping to its own schedule is on course")
	t.equal(Trail.interim_status(6, 0, 12, 0.3, 0.9), "lagging", "the same share against a steeper schedule is behind")
	t.equal(Trail.interim_status(6, 0, 12, 0.3), "lagging", "with no schedule the straight line still applies (0.3 < 0.5 x 0.8)")
	t.equal(Trail.interim_status(3, 0, 12, 0.0, 1.0), "delivering", "before the first reading nothing is judged, whatever the plan")


func _first_reading_status(comp: float, inst: float, reach: float) -> Dictionary:
	var s: GameState = Fixtures._state("government", 818181)
	Fixtures._make_landslide(s, s.player.faction_id)
	s.player.political_capital = 120.0
	HouseholdsSim.ensure_households(s)
	for m in s.ministers:
		if m.portfolio == "Economy":
			m.competence = comp
			m.loyalty = comp
	s.country.bureaucratic_capacity = inst
	s.stability_value = inst
	for r in s.regions.values():
		if LawDelivery.controlled(s, String(r.id)):
			r.state_reach = reach
	LawActions.propose(s, LAW)
	LawActions.vote(s)
	for i in 14:
		NativeGameScript.close_month(s)
		var row: Dictionary = s.trail.records[0]
		var start := int(row.claim.start_turn)
		if start < 0:
			continue
		var review := int(row.claim.review_turn)
		if s.turn == start + int(ceil(Trail.FIRST_READING * float(review - start))):
			return {"status": String(row.status), "share": float(row.reading.share), "planned": LawDelivery.scheduled(LAW, s.turn - start)}
	return {}


func _test_first_reading_on_course_and_behind(t) -> void:
	var strong := _first_reading_status(1.0, 1.0, 1.0)
	t.equal(strong.get("status", ""), "on_track", "a fully delivered law on its schedule reads on course (share %.2f, planned %.2f)" % [strong.get("share", -1.0), strong.get("planned", -1.0)])
	var stalled := _first_reading_status(0.2, 0.2, 0.3)
	t.equal(stalled.get("status", ""), "lagging", "a stalled one reads behind (share %.2f, planned %.2f)" % [stalled.get("share", -1.0), stalled.get("planned", -1.0)])
	t.truth(not String(strong.get("status", "")) in ["kept", "partly_kept", "broken"], "the first reading is never a verdict")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_schedule_reads_the_catalogue(t)
	_test_planned_status_both_branches(t)
	_test_first_reading_on_course_and_behind(t)
	quit(t.finish())
