extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")


func _initialize() -> void:
	var t := T.new()
	_opening(t)
	_lifecycle(t)
	quit(t.finish())


static func _seen_preview(s: GameState, bill_id: String) -> Array:
	for bill in LawActions.read_model(s)["bills"]:
		if bill["id"] == bill_id:
			return bill["effects_preview"]
	return []


func _opening(t) -> void:
	var s: GameState = Fixtures._state()
	var seen := _seen_preview(s, "minimum_wage_act")
	t.truth(not seen.is_empty(), "the law desk shows the player a preview")

	var before := s.to_dict()
	var refused := LawActions.propose(s, "no_such_bill")
	t.equal(s.to_dict(), before, "a refused bill changes nothing, trail included")
	t.truth(not refused.get("ok", true), "an unknown bill is refused")
	t.equal(s.trail.records.size(), 0, "a refused action opens no commitment")

	var result := LawActions.propose(s, "minimum_wage_act")
	t.truth(result.get("ok", false), "the bill is tabled")
	t.equal(s.trail.records.size(), 1, "tabling opens exactly one commitment")
	var row: Dictionary = s.trail.records[0]
	t.equal(String(row.kind), "law", "of kind law")
	t.equal(String(row.source_id), "minimum_wage_act", "naming the bill")
	t.equal(String(row.title), "Minimum Wage Increase Act", "with its name")
	t.equal(String(row.status), "pending", "waiting for the vote")
	t.equal(int(row.claim.start_turn), -1, "the delivery clock has not started")
	t.equal(row.claim.preview, seen, "the frozen claim is the preview the player saw")
	t.equal(float(row.cost.pc), float(result.political_capital_cost), "the cost is what the action charged")
	t.equal(int(row.claim.horizon_months), 7, "the review horizon is the law's own delivery time")
	t.truth(row.claim.who.any(func(w): return w.kind == "group" and w.id == "urban_workers"), "the wage law names the urban wage earners")
	t.truth(row.claim.who.any(func(w): return w.kind == "party" and w.side == "loses"), "and the party that loses by it")
	t.truth(String(row.claim.covers).begins_with("Wage earners"), "and says who it covers")

	var second := LawActions.propose(s, "land_reform_act")
	t.truth(not second.get("ok", true), "a second bill while one is before parliament is refused")
	t.equal(s.trail.records.size(), 1, "and opens nothing")

	# A one-off bill is judged soon after it passes.
	var instants := LawActions.catalog_laws().filter(func(l: Law) -> bool: return LawDelivery.is_one_off(l.id))
	t.truth(not instants.is_empty(), "the catalogue has a one-off bill")
	var o: GameState = Fixtures._state()
	o.player.political_capital = 120.0
	var r := LawActions.propose(o, instants[0].id)
	t.truth(r.get("ok", false), "the one-off bill is tabled (%s)" % r.get("reason", r.get("error", "")))
	t.equal(o.trail.records.size(), 1, "and opens its commitment")
	t.equal(int(o.trail.records[0].claim.horizon_months), Trail.INSTANT_REVIEW_MONTHS, "a one-off bill is reviewed %d months after it passes" % Trail.INSTANT_REVIEW_MONTHS)


func _lifecycle(t) -> void:
	# Defeated or withdrawn: the commitment closes at once as dropped.
	var s: GameState = Fixtures._state()
	LawActions.propose(s, "minimum_wage_act")
	var withdrawn := LawActions.withdraw(s)
	t.truth(withdrawn.get("ok", false), "the bill is withdrawn")
	var row: Dictionary = s.trail.records[0]
	t.equal(String(row.status), "abandoned", "a withdrawn bill's commitment is dropped at once")
	t.equal(Trail.open_count(s), 0, "and frees its place")

	# Passed: the clock starts at enactment; the review date is enactment plus the horizon.
	var p: GameState = Fixtures._state()
	LawActions.propose(p, "minimum_wage_act")
	var law: Law = p.pending_law
	law.status = "enacted"
	law.enacted_turn = p.turn
	p.enacted_laws.append(law)
	p.pending_law = null
	TrailLaws.refresh(p, "minimum_wage_act")
	var passed: Dictionary = p.trail.records[0]
	t.equal(int(passed.claim.start_turn), p.turn, "the clock starts when the law passes")
	t.equal(int(passed.claim.review_turn), p.turn + 7, "the review is one delivery time later")
	t.equal(String(passed.status), "delivering", "and the commitment is under way")

	# Repealed before the review: broken, at once.
	p.player.political_capital = 100.0
	LawActions.repeal(p, "minimum_wage_act")
	t.equal(String(passed.status), "broken", "repealing the law breaks the commitment")
	t.truth(String(passed.report).to_lower().contains("repeal"), "and says why")
