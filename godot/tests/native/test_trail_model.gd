extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Monthly = preload("res://tests/native/test_trail_monthly.gd")


func _initialize() -> void:
	var t := T.new()
	var s: GameState = Monthly._passed(0.6, 1.0)
	Monthly._middling(s)
	var start := s.turn
	for i in 3:
		Monthly._month(s)
	var model := TrailModel.build(s)
	t.equal(model.open_count, 1, "one open commitment")
	t.equal(model.limit, Trail.OPEN_LIMIT, "and the limit is given")
	t.equal(model.settled.size(), 0, "none settled")
	var row: Dictionary = model.open[0]
	for key in ["id", "kind", "title", "status", "status_label", "claim", "share", "share_text", "review_turn", "review_text",
			"opened_text", "who", "where", "groups", "sentences", "obstacles", "reactions", "hover", "settled_turn"]:
		t.truth(row.has(key), "the row carries '%s'" % key)
	t.equal(row.status_label, TrailText.status_label(String(row.status)), "the label comes from the status")
	t.truth(row.status_label != String(row.status), "and is a plain word, not the code's (%s)" % row.status_label)
	t.equal(row.share_text, "%.0f%%" % (float(row.share) * 100.0), "the figure prints as a whole percent")
	t.equal(TrailText.share_text(-1.0), "Not yet", "and no reading prints as not yet")
	t.equal(row.review_text, "Review in %d months" % (int(row.review_turn) - s.turn), "the review date counts down")
	t.equal(row.where.size(), s.regions.size(), "a row for every region")
	t.truth(float(row.where[0].share) <= float(row.where[-1].share), "lowest share first")
	t.truth(row.who.size() > 0 and String(row.who[0].name) != "", "the people it names have names")
	t.truth(row.sentences.size() >= 3, "the trail is told in at least three sentences (%d)" % row.sentences.size())
	var plain := true
	for line in row.sentences:
		for word in TrailText.BANNED:
			if String(line).to_lower().contains(word):
				plain = false
	t.truth(plain, "no sentence uses a word that belongs to the code")
	t.equal(row.groups, [], "groups are empty in slice 1")
	# Slice 2 (S2-5) fills obstacles; the row carries exactly what TrailObstacles finds.
	t.equal(row.obstacles, TrailObstacles.for_row(s, s.trail.records[0]), "obstacles come from TrailObstacles")
	t.equal(row.obstacles.is_empty(), not (String(row.status) in ["lagging", "partly_kept", "broken"]), "and appear only when the commitment is behind or short (%s)" % row.status)
	t.equal(row.reactions, [], "reactions are empty in slice 1")
	t.truth(row.hover.share.size() == 4 + row.where.size() and row.hover.share[0].has("text") and row.hover.share[0].has("tone"), "the share hover has rows in the tooltip shape, one per region, and a line for what is within reach")
	t.equal(row.hover.claim, s.trail.records[0].claim.preview, "the claim hover is the frozen preview")
	t.equal(model.changed, s.campaign_meta.get("trail_changed", []), "the changed ids are the month's")
	# The model reads; it never changes the ledger.
	var before := s.trail.to_dict()
	TrailModel.build(s)
	t.equal(s.trail.to_dict(), before, "building the model changes nothing")
	# Partly kept at the first review: still open, looked at once.
	for i in 9:
		Monthly._month(s)
	var partly := TrailModel.build(s)
	t.equal(partly.open_count, 1, "a partly kept commitment stays open after its first review")
	t.equal(partly.settled.size(), 0, "and is not in the settled list yet")
	t.equal(s.trail.records[0].reviews.size(), 1, "having been reviewed once, 7 months after it passed")
	t.equal(int(s.trail.records[0].reviews[0].turn), start + 7, "on its review date")
	# Kept at the review: settled, in the settled list, judged that month.
	var k: GameState = Monthly._passed(1.0, 1.0)
	var k_start := k.turn
	for i in 7:
		Monthly._month(k)
	var done := TrailModel.build(k)
	t.equal(done.open_count, 0, "a kept commitment leaves the open list")
	t.equal(done.settled.size(), 1, "for the settled list")
	t.equal(int(done.settled[0].settled_turn), k_start + 7, "judged on its review date, 7 months after it passed")
	t.equal(String(done.settled[0].status_label), "Kept", "and reads as kept")
	t.equal(done.changed, [1], "named as changed the month it was judged")
	t.truth(String(done.settled[0].review_text).begins_with("Judged "), "a settled row says when it was judged")
	t.equal(done.in_government, true, "and the desk is told whether the player governs")
	# The law desk can find it; a bill with none gets 0.
	var desk: Dictionary = LawActions.read_model(s)
	var mine: Array = (desk["bills"] + desk["repeal"]).filter(func(b): return b["id"] == Monthly.BILL)
	t.truth(mine.size() >= 1, "the passed bill appears on the law desk")
	t.truth(mine.all(func(b): return b["trail_id"] == 1), "and every row of it links to its commitment")
	var others: Array = (desk["bills"] as Array).filter(func(b): return b["id"] != Monthly.BILL)
	t.truth(others.size() >= 1 and others.all(func(b): return b["trail_id"] == 0), "a bill never tabled links to none")
	quit(t.finish())
