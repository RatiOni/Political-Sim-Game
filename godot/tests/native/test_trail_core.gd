extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")


static func claim(start := -1, review := -1) -> Dictionary:
	return {"text": "Covered workers earn 18% more.", "preview": [], "start_turn": start,
		"review_turn": review, "horizon_months": 7, "who": []}


func _initialize() -> void:
	var t := T.new()
	var s: GameState = Fixtures._state()

	# Verdict lines: both sides of each constant.
	t.equal(Trail.verdict_for(Trail.KEPT_AT), "kept", "exactly the kept line is kept")
	t.equal(Trail.verdict_for(Trail.KEPT_AT - 0.001), "partly_kept", "just under the kept line is partly kept")
	t.equal(Trail.verdict_for(Trail.PARTLY_AT), "partly_kept", "exactly the partly line is partly kept")
	t.equal(Trail.verdict_for(Trail.PARTLY_AT - 0.001), "broken", "just under the partly line is broken")
	t.equal(Trail.verdict_for(0.0), "broken", "nothing delivered is broken")

	# Between reviews: the first third is "delivering", then on track or behind.
	t.equal(Trail.interim_status(3, 0, 12, 0.0), "delivering", "before the first reading nothing is judged")
	t.equal(Trail.interim_status(6, 0, 12, 0.5), "on_track", "half way with half delivered is on track")
	t.equal(Trail.interim_status(6, 0, 12, 0.2), "lagging", "half way with a fifth delivered is behind")
	t.equal(Trail.interim_status(6, 0, 12, -1.0), "delivering", "no reading yet is not behind")

	# Opening and folding.
	t.equal(Trail.open_count(s), 0, "no commitments at the start")
	var a := Trail.open_record(s, "law", "minimum_wage_act", "Minimum Wage Increase Act", claim(), {"pc": 10.0}, {})
	t.equal(int(a.id), 1, "the first record has id 1")
	t.equal(String(a.status), "pending", "a new record is pending")
	t.equal(int(a.opened_turn), s.turn, "it records when it opened")
	var again := Trail.open_record(s, "law", "minimum_wage_act", "Minimum Wage Increase Act", claim(), {"pc": 10.0}, {})
	t.equal(int(again.id), 1, "the same action folds into the open record")
	t.equal(int(again.folded), 1, "and counts the fold")
	t.equal(Trail.open_count(s), 1, "still one open record")
	var other := Trail.open_record(s, "law", "land_reform_act", "Land Reform Act", claim(), {}, {})
	t.equal(int(other.id), 2, "a different action opens a new record")
	t.equal(Trail.find_open(s, "law", "land_reform_act").id, other.id, "find_open returns the live row")
	t.equal(Trail.find_open(s, "law", "nope").size(), 0, "find_open on nothing is empty")

	# Settling frees a slot and a settled record is never folded into.
	Trail.settle(s, a, "abandoned", "Defeated in the vote.")
	t.equal(String(a.status), "abandoned", "settling sets the status to the verdict")
	t.equal(int(a.settled_turn), s.turn, "and the date")
	t.equal(Trail.open_count(s), 1, "a settled record is no longer open")
	var reopened := Trail.open_record(s, "law", "minimum_wage_act", "Minimum Wage Increase Act", claim(), {}, {})
	t.truth(int(reopened.id) != int(a.id), "the same action after a settled one opens a fresh record")

	# The limit: the oldest record that has a reading is closed early; the action is never refused.
	var crowded: GameState = Fixtures._state()
	var first := Trail.open_record(crowded, "law", "law_0", "Law 0", claim(0, 12), {}, {})
	first.reading.share = 0.5
	first.status = "on_track"
	for i in range(1, Trail.OPEN_LIMIT + 3):
		Trail.open_record(crowded, "budget", "line_%d" % i, "Line %d" % i, claim(), {}, {})
	t.equal(Trail.open_count(crowded), Trail.OPEN_LIMIT, "never more than the limit are open")
	t.equal(String(first.status), "partly_kept", "the record with a reading was closed early on its current share")
	t.truth(String(first.report).contains("room"), "and says why")
	var settled := crowded.trail.records.filter(func(r): return int(r.settled_turn) >= 0).size()
	t.truth(settled >= 1, "closing early archives rather than deletes")
	t.equal(Array(StateValidator.validate(crowded)).filter(func(e): return String(e).contains("trail")).size(), 0, "a full trail validates")

	# Review S9: a record still on course is never closed early as broken.
	for case in [["delivering", "partly_kept"], ["on_track", "partly_kept"], ["lagging", "broken"]]:
		var full: GameState = Fixtures._state()
		var low := Trail.open_record(full, "law", "law_0", "Law 0", claim(0, 12), {}, {})
		low.reading.share = 0.1
		low.status = case[0]
		for i in range(1, Trail.OPEN_LIMIT + 1):
			Trail.open_record(full, "budget", "line_%d" % i, "Line %d" % i, claim(), {}, {})
		t.equal(String(low.status), case[1], "a %s record at 10%% closed for room reads %s" % case)

	# The archive is bounded too.
	var archive: GameState = Fixtures._state()
	for i in range(Trail.ARCHIVE_LIMIT + 5):
		var r := Trail.open_record(archive, "budget", "line_%d" % i, "Line", claim(), {}, {})
		Trail.settle(archive, r, "kept", "")
	t.truth(archive.trail.records.size() <= Trail.ARCHIVE_LIMIT, "the archive drops its oldest beyond the limit")
	quit(t.finish())
