extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const PC = preload("res://tests/native/test_policy_consequences.gd")

const BILL := "minimum_wage_act"


## A government that has tabled and passed the wage law, with every region at `reach`.
static func _passed(reach: float, strength: float) -> GameState:
	var s: GameState = PC._state()
	PC._strength(s, strength)
	for r: RegionState in s.regions.values():
		r.state_reach = reach
		r.control = "state"
	s.player.political_capital = 120.0
	LawActions.propose(s, BILL)
	var law: Law = s.pending_law
	EffectBundle.apply(s, law.effects, law.name, law.id)
	law.status = "enacted"
	law.enacted_turn = s.turn
	s.enacted_laws.append(law)
	s.pending_law = null
	TrailLaws.refresh(s, BILL)
	return s


## A middling Economy minister (0.6/0.6): the law delivers about half of what
## this government could (kept is measured against what is
## achievable, so a minister, not the state's reach, decides the verdict).
static func _middling(s: GameState) -> void:
	for m in s.ministers:
		if m.portfolio == "Economy":
			m.competence = 0.6
			m.loyalty = 0.6


## One month the way close_month runs it, for the parts the trail reads.
static func _month(s: GameState) -> Array[String]:
	PC._pulse(s)
	return Trail.monthly(s)


func _initialize() -> void:
	var t := T.new()
	_kept(t)
	_partly(t)
	_broken(t)
	_quiet(t)
	quit(t.finish())


func _row(s: GameState) -> Dictionary:
	return s.trail.records[0]


func _kept(t) -> void:
	var s := _passed(1.0, 1.0)
	var notes: Array[String] = []
	for i in 7:
		notes.append_array(_month(s))
	var row := _row(s)
	t.truth(float(row.reading.share) >= 0.0, "the first months give a reading")
	t.equal(int(row.settled_turn), s.turn, "the commitment is judged on its review date")
	t.equal(String(row.status), Trail.verdict_for(float(row.reviews[0].share)), "the verdict is the one the constants give for its share")
	t.equal(String(row.status), "kept", "with every region fully reached and a strong ministry the law is kept")
	t.truth(notes.any(func(n): return String(n).contains("kept")), "and the monthly report says so")
	t.equal(s.campaign_meta.get("trail_changed", []).size(), 1, "the changed list names the commitment on the month it changed")
	_month(s)
	t.equal(s.campaign_meta.get("trail_changed", []).size(), 0, "and is empty the month after")


func _partly(t) -> void:
	# Half the reach with a strong ministry is all this government can do: kept.
	var wide := _passed(0.5, 1.0)
	for i in 7:
		_month(wide)
	t.equal(String(_row(wide).reviews[0].verdict), "kept", "half the reach, all of it delivered, is kept: reach the state lacks is not held against the law")
	var s := _passed(1.0, 1.0)
	_middling(s)
	for i in 7:
		_month(s)
	var row := _row(s)
	t.equal(int(row.reviews.size()), 1, "the first review has happened")
	t.equal(String(row.reviews[0].verdict), "partly_kept", "a middling minister delivers part of what was achievable: partly kept")
	t.equal(int(row.settled_turn), -1, "a partly kept commitment stays open for another look")
	t.equal(String(row.status), "lagging", "and shows as behind")
	t.equal(int(row.claim.review_turn), int(row.claim.start_turn) + 7 + Trail.REVIEW_INTERVAL_MONTHS, "the next review is a year on")
	for i in Trail.REVIEW_INTERVAL_MONTHS * (Trail.REVIEW_LIMIT - 1):
		_month(s)
	t.equal(String(row.status), "partly_kept", "after the last review it settles as partly kept")
	t.equal(row.reviews.size(), Trail.REVIEW_LIMIT, "having been looked at the limit number of times")


func _broken(t) -> void:
	var s := _passed(0.05, 0.1)
	for i in 7:
		_month(s)
	t.equal(String(_row(s).status), "broken", "almost nothing reaching anyone is broken")
	t.truth(float(_row(s).reading.share) < Trail.PARTLY_AT, "because the share is under the partly line")
	# Reversed before the review: broken at once, whatever the share was.
	var r := _passed(1.0, 1.0)
	_month(r)
	r.player.political_capital = 100.0
	LawActions.repeal(r, BILL)
	t.equal(String(_row(r).status), "broken", "repeal breaks it")
	t.equal(int(_row(r).settled_turn), r.turn, "on the day")


func _quiet(t) -> void:
	# A tabled bill waiting for its vote reads nothing and judges nothing.
	var s: GameState = PC._state()
	s.player.political_capital = 120.0
	LawActions.propose(s, BILL)
	var notes := _month(s)
	t.equal(String(_row(s).status), "pending", "a bill awaiting its vote stays pending")
	t.equal(float(_row(s).reading.share), -1.0, "and has no reading")
	t.equal(notes.size(), 0, "and says nothing")
	var d := s.to_dict()
	var rng_before = d["rng"]
	Trail.monthly(s)
	t.equal(s.to_dict()["rng"], rng_before, "the trail draws no random numbers")
	t.equal(Trail.id_for(s, "law", BILL), 1, "the law desk can find its commitment")
	t.equal(Trail.id_for(s, "law", "nope"), 0, "and gets 0 for a bill with none")
