extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")


## The row shape from S1-1 (test_trail_state.gd), kept here so this test runs on its own.
static func _row(id: int, kind := "law", status := "pending", settled_turn := -1) -> Dictionary:
	return {"id": id, "kind": kind, "source_id": "minimum_wage_act", "title": "Minimum Wage Increase Act",
		"opened_turn": 0, "status": status,
		"claim": {"text": "Covered workers earn 18% more.", "preview": [], "start_turn": -1, "review_turn": -1,
			"horizon_months": 7, "who": []},
		"cost": {}, "condition": {},
		"reading": {"turn": -1, "share": -1.0, "by_region": {}, "by_group": {}},
		"reviews": [], "folded": 0, "settled_turn": settled_turn,
		"verdict": status if settled_turn >= 0 else "", "report": ""}


func _initialize() -> void:
	var t := T.new()
	var s: GameState = Fixtures._state()
	var ids: Array = s.regions.keys()
	ids.sort()
	var row: Dictionary = _row(1)
	row.cost = {"pc": 10.0}
	t.equal(TrailText.status_label("pending"), "Waiting for the vote", "pending reads plainly")
	t.equal(TrailText.status_label("abandoned"), "Dropped", "abandoned reads as dropped")
	t.equal(TrailText.share_text(-1.0), "Not yet", "no reading yet")
	t.equal(TrailText.share_text(0.624), "62%", "a share is a whole percent")
	t.equal(TrailText.review_text(s, row), "After the vote", "a bill awaiting its vote has no date yet")
	row.claim.start_turn = s.turn
	row.claim.review_turn = s.turn + 9
	row.status = "delivering"
	t.equal(TrailText.review_text(s, row), "Review in 9 months", "months to the review")
	row.claim.review_turn = s.turn + 1
	t.equal(TrailText.review_text(s, row), "Review in 1 month", "one month is singular")
	row.claim.review_turn = s.turn
	t.equal(TrailText.review_text(s, row), "Review due now", "due now")
	t.equal(TrailText.the_law(row), "the Minimum Wage Increase Act", "a law name takes the article")
	t.equal(TrailText.the_law(row, true), "The Minimum Wage Increase Act", "capital at the start of a sentence")
	var named := row.duplicate(true)
	named.title = "The Press Freedom Act"
	t.equal(TrailText.the_law(named), "the Press Freedom Act", "a name with its own The is not doubled")
	t.equal(TrailText.the_law(named, true), "The Press Freedom Act", "nor at the start")
	var promise := _row(2, "promise")
	promise.title = "lower unemployment"
	t.equal(TrailText.the_law(promise), "lower unemployment", "a promise reads as written")
	t.truth(TrailText.sentences(s, row)[0].begins_with("You tabled the Minimum Wage Increase Act in "), "the opening sentence has the article")
	t.truth(not TrailText.sentences(s, named)[0].contains("the The"), "no doubled article")
	var prog := _row(3, "programme")
	prog.title = "Industrial Recovery in Zavost"
	prog.claim.start_turn = s.turn
	prog.reading.share = 0.4
	var said := TrailText.sentences(s, prog)
	t.truth(said[0].begins_with("You started Industrial Recovery in Zavost in "), "a programme is started, not tabled: %s" % said[0])
	t.truth(said.any(func(l: String) -> bool: return l.contains("40% of the way there")), "a programme gets part of the way: %s" % [said])
	t.truth(not said.any(func(l: String) -> bool: return l.contains("people it was meant for") or l.contains("Parliament")), "and has no law words")
	prog.claim.up_to = 0.7
	t.truth(TrailText.claim_line(prog).ends_with(" At best it gets 70% of the way."), "a programme's ceiling reads as distance: %s" % TrailText.claim_line(prog))
	var deal := _row(4, "deal")
	deal.title = "The coalition deal"
	t.truth(TrailText.sentences(s, deal)[0].begins_with("You agreed the coalition deal in "), "a deal is agreed")
	t.equal(TrailText.sentences(s, deal)[-1], "It has not started yet.", "a deal not yet in force says so, not that parliament must vote")
	t.equal(TrailText.lever_text({"desk": "budget", "target": "Economy"}), "Fund it in the budget", "the budget lever")
	t.equal(TrailText.lever_text({"desk": "cabinet", "target": "Economy"}), "Look at the Economy minister", "the cabinet lever names the portfolio")
	t.equal(TrailText.lever_text({}), "", "no lever, no button")
	t.equal(TrailText.claim_line(row), "Covered workers earn 18% more.", "the claim line is the first sentence")

	# Where it lands: lowest first, and the numbers are the row's.
	row.reading = {"turn": s.turn, "share": 0.5, "by_region": {ids[0]: 0.9, ids[1]: 0.1}, "by_group": {}}
	var where := TrailText.where_rows(s, row)
	t.equal(where.size(), 2, "one row per region read")
	t.equal(String(where[0].id), String(ids[1]), "lowest share first")
	t.truth(String(where[0].text).ends_with("10%"), "the text carries the row's number")

	# The trail in sentences, open and settled; both ways of every verdict.
	var open_sentences := TrailText.sentences(s, row)
	t.truth(open_sentences.size() >= 3, "an open trail says what was committed, what has happened, and when it is judged")
	t.truth(open_sentences.any(func(x): return String(x).contains("50%")), "and gives the share from the row")
	t.truth(open_sentences.any(func(x): return String(x).contains("10 political capital")), "and what it cost")
	for verdict in ["kept", "partly_kept", "broken", "abandoned"]:
		var settled: Dictionary = row.duplicate(true)
		settled.status = verdict
		settled.verdict = verdict
		settled.settled_turn = s.turn
		settled.report = "The law was repealed." if verdict == "broken" else ""
		var lines := TrailText.sentences(s, settled)
		t.truth(lines.size() >= 2, "%s has a trail" % verdict)
		t.truth(not lines.any(func(x): return String(x).is_empty()), "%s has no empty sentence" % verdict)
		var again := TrailText.sentences(s, settled)
		t.equal(again, lines, "%s reads the same twice (no randomness)" % verdict)
		for line in lines + [TrailText.note(s, settled, "delivering")]:
			var words := String(line).split(" ", false).size()
			t.truth(words <= 20, "%s: a short sentence (%d words)" % [verdict, words])
			for banned in TrailText.BANNED:
				t.truth(not String(line).to_lower().contains(banned), "%s: no developer word '%s'" % [verdict, banned])
	var partly: Dictionary = row.duplicate(true)
	partly.status = "partly_kept"
	partly.settled_turn = s.turn
	t.truth(TrailText.sentences(s, partly).any(func(x): return String(x).contains(TrailText.region_name(String(ids[1])))),
		"a partly kept commitment names the region that got least")

	# Notes: only the changes the player should hear about.
	t.equal(TrailText.note(s, row, "delivering"), "", "a quiet month says nothing")
	var lagging: Dictionary = row.duplicate(true)
	lagging.status = "lagging"
	t.truth(TrailText.note(s, lagging, "on_track") != "", "falling behind is reported")
	t.equal(TrailText.note(s, lagging, "lagging"), "", "but only once")
	var kept: Dictionary = row.duplicate(true)
	kept.status = "kept"
	kept.settled_turn = s.turn
	t.truth(TrailText.note(s, kept, "on_track").contains("kept"), "a verdict is reported")
	# The verdict says what it was measured on.
	var basis: Dictionary = _row(9, "law", "kept", 10)
	t.equal(TrailText.verdict_basis(basis), "", "no promise or reading: the verdict stands alone")
	basis.claim["up_to"] = 0.6
	basis.reading = {"share": 0.5, "ceiling": 0.55, "by_region": {}}
	t.equal(TrailText.verdict_basis(basis), " Promised up to 60%; 50% reached people, against 55% that could be reached.", "before any review: the claim and the reading")
	basis.reviews = [{"share": 0.48, "ceiling_at_opening": 0.6, "ceiling_at_review": 0.52, "benchmark_moved": true}]
	t.truth(TrailText.verdict_basis(basis).contains("48% reached people, against 52%") and TrailText.verdict_basis(basis).contains("moved from 60%"), "a review: its figures, and the benchmark moving is said")
	basis.reviews[0]["benchmark_moved"] = false
	t.truth(not TrailText.verdict_basis(basis).contains("moved"), "a benchmark that held is not mentioned")
	t.truth(TrailText.sentences(s, basis)[-1].begins_with("Kept. Promised up to 60%"), "the Record's verdict line carries it")
	quit(t.finish())
