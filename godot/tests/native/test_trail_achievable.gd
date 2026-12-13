extends SceneTree

## "Kept" is measured against what is achievable. The verdict
## reads the share as a fraction of what a perfect minister could reach with
## this state's institutions and its reach in the regions it controls. The
## share itself (what the law desk's "Gets it" line shows) is unchanged.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const LAW := "minimum_wage_act"


func _state(competence: float) -> GameState:
	var s: GameState = Fixtures._state("government", 818181)
	Fixtures._make_landslide(s, s.player.faction_id)
	s.player.political_capital = 120.0
	HouseholdsSim.ensure_households(s)
	if competence >= 0.0:
		for m in s.ministers:
			if m.portfolio == "Economy":
				m.competence = competence
				m.loyalty = competence
	return s


## {verdict, share, ceiling, row} at the law's first review.
func _review(competence: float) -> Dictionary:
	var s := _state(competence)
	LawActions.propose(s, LAW)
	LawActions.vote(s)
	for i in 14:
		NativeGameScript.close_month(s)
		var row: Dictionary = s.trail.records[0]
		if not row.reviews.is_empty():
			return {"verdict": String(row.reviews[0].verdict), "share": float(row.reviews[0].share),
				"ceiling": float(row.reading.ceiling), "state": s}
	return {}


func _test_verdict_by_minister(t) -> void:
	var able := _review(0.9)
	t.equal(able.get("verdict", ""), "kept", "an able minister (0.9/0.9) keeps the wage law at review (%.2f of %.2f)" % [able.get("share", -1.0), able.get("ceiling", -1.0)])
	t.truth(float(able.share) < Trail.KEPT_AT, "though under the old absolute reading it would not have (%.2f < %.2f)" % [able.share, Trail.KEPT_AT])
	var plain := _review(-1.0)
	t.truth(String(plain.get("verdict", "")) in ["partly_kept", "broken"], "the default government reads %s, not kept" % plain.get("verdict", ""))
	var weak := _review(0.25)
	t.equal(weak.get("verdict", ""), "broken", "a weak minister still breaks it (%.2f of %.2f)" % [weak.get("share", -1.0), weak.get("ceiling", -1.0)])


func _test_ceiling(t) -> void:
	var s := _state(-1.0)
	var before := LawDelivery.ceiling(s, LAW)
	t.truth(before > 0.0 and before < 1.0, "a bill has an achievable share before it passes (%.2f)" % before)
	t.equal(LawDelivery.share(s, LAW), -1.0, "though no share until it is in force")
	t.truth(LawDelivery.readout(s, LAW, false)[1].text.contains("Up to %.0f%%" % (100.0 * before)), "the preview says up to that figure: %s" % LawDelivery.readout(s, LAW, false)[1].text)
	var v: RegionState = s.regions["vetrenka"]
	v.control = "state"
	v.state_reach = 0.0
	t.truth(LawDelivery.ceiling(s, LAW) < before, "a retaken but unreached Vetrenka counts and lowers what is achievable")
	var all_reach := _state(-1.0)
	for r in all_reach.regions.values():
		r.state_reach = 1.0 if LawDelivery.controlled(all_reach, String(r.id)) else r.state_reach
	t.truth(LawDelivery.ceiling(all_reach, LAW) > before, "more reach raises it")


func _test_measured_reading(t) -> void:
	t.near(LawDelivery.of_ceiling(0.42, 0.49), 0.42 / 0.49, 1e-9, "the measured share is the share over what is achievable")
	t.equal(LawDelivery.of_ceiling(-1.0, 0.5), -1.0, "no reading stays no reading")
	t.equal(LawDelivery.of_ceiling(0.3, 0.0), 0.0, "nothing achievable reads nothing kept")
	t.equal(Trail.measured({"reading": {"share": 0.4}}), 0.4, "an old record with no ceiling reads as it stands")
	t.near(Trail.measured({"reading": {"share": 0.4, "ceiling": 0.5}}), 0.8, 1e-9, "a record with one is read against it")


func _test_gets_it_matches_the_row(t) -> void:
	var r := _review(0.9)
	var s: GameState = r.state
	var gets := String(LawDelivery.readout(s, LAW, true)[1].text)
	t.truth(gets.begins_with("%.0f%%" % (100.0 * LawDelivery.share(s, LAW))), "the law desk's Gets it line shows the row's share, not the measured one: %s" % gets)
	var claim := TrailText.claim_line(s.trail.records[0])
	t.truth(claim.contains("Up to"), "the frozen claim says up to: %s" % claim)


## Review finding: on a fresh campaign the wage bill claimed "up to 0%". Tabled on
## 1 March with no seeding in the test.
func _test_fresh_campaign_claim(t) -> void:
	var s: GameState = Fixtures._state("government", 818181)
	Fixtures._make_landslide(s, s.player.faction_id)
	t.truth(not s.households.is_empty(), "a new campaign starts with its households")
	t.truth(LawDelivery.ceiling(s, LAW) > 0.0, "the wage ceiling on day one is above zero")
	LawActions.propose(s, LAW)
	var up_to := float(s.trail.records[0].claim.up_to)
	t.truth(up_to > 0.0, "the stored claim on day one is above zero: %s" % up_to)
	t.near(up_to, LawDelivery.ceiling(s, LAW), 1e-9, "the stored claim is the preview's ceiling")
	var empty: GameState = Fixtures._state("government", 818181)
	empty.households.clear()
	t.equal(LawDelivery.ceiling(empty, LAW), 0.0, "with no households the wage ceiling is zero")
	var land: GameState = Fixtures._state("government", 818181)
	t.truth(land.households.values().any(func(h): return h.group_id == "rural_households"),
		"the land law has rural households to read on day one")


func _test_review_benchmarks(t) -> void:
	var r := _review(0.9)
	var row: Dictionary = r.state.trail.records[0]
	var rev: Dictionary = row.reviews[0]
	t.near(float(rev.ceiling_at_opening), float(row.claim.up_to), 1e-9, "the review keeps the ceiling promised at opening")
	t.near(float(rev.ceiling_at_review), float(r.ceiling), 1e-9, "and the ceiling the verdict read")
	t.equal(bool(rev.benchmark_moved), absf(float(rev.ceiling_at_opening) - float(rev.ceiling_at_review)) >= 0.005, "moved says whether they differ")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_fresh_campaign_claim(t)
	_test_review_benchmarks(t)
	_test_verdict_by_minister(t)
	_test_ceiling(t)
	_test_measured_reading(t)
	_test_gets_it_matches_the_row(t)
	quit(t.finish())
