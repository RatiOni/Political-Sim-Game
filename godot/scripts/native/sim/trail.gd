class_name Trail
extends RefCounted
## The commitment trail: one record per consequential action, judged against
## the claim it froze when it opened. The trail reads figures the simulation
## already produces; it never changes the economy. Every threshold below is a
## first guess, tuned in trail_probe.gd (spec section 6).

## At most this many records are open at once.
const OPEN_LIMIT := 12
## Settled records kept for the election recap and for memory.
const ARCHIVE_LIMIT := 60
## Share of the claim reaching the people named: at or above this the verdict is kept...
const KEPT_AT := 0.80
## ...from here up to KEPT_AT it is partly kept; below it, broken.
const PARTLY_AT := 0.30


## The verdict rule, stated where a promise is made and not only on Records.
static func record_rule() -> Dictionary:
	return {"text": "Records will call this kept at %.0f%% of what it promises, partly kept at %.0f%%, broken below that" % [KEPT_AT * 100.0, PARTLY_AT * 100.0], "tone": 0}
## The first reading comes this far through the way to the review date.
const FIRST_READING := 1.0 / 3.0
## A partly kept record is reviewed again every this many months, up to REVIEW_LIMIT reviews.
const REVIEW_INTERVAL_MONTHS := 12
const REVIEW_LIMIT := 3
## A bill with no delivery over time is judged this many months after it passes.
const INSTANT_REVIEW_MONTHS := 3
## A budget line moved by at least this share of the budget opens a record.
const BUDGET_OPEN_SHARE := 0.01
## Between reviews, "on track" needs this fraction of the straight-line plan.
const ON_TRACK_AT := 0.80
const NO_READING := -1.0
## Favour records (L3) stand apart: they never take a commitment's room, are
## never closed early for room, and keep an archive of their own.
const FAVOUR := "favour"
const FAVOUR_OPEN_LIMIT := 48
const FAVOUR_ARCHIVE_LIMIT := 32


static func open_count(state: GameState) -> int:
	var n := 0
	for r in state.trail.records:
		if int(r.settled_turn) < 0 and String(r.get("kind", "")) != FAVOUR:
			n += 1
	return n


static func find_open(state: GameState, kind: String, source_id: String) -> Dictionary:
	for r in state.trail.records:
		if int(r.settled_turn) < 0 and String(r.kind) == kind and String(r.source_id) == source_id:
			return r
	return {}


## Open a commitment, or fold into the open one for the same action. Returns
## the live row. Call only after the action has succeeded, so a refused action
## leaves the save untouched.
static func open_record(state: GameState, kind: String, source_id: String, title: String,
		claim: Dictionary, cost: Dictionary, condition: Dictionary) -> Dictionary:
	var existing := find_open(state, kind, source_id)
	if not existing.is_empty():
		existing["folded"] = int(existing.folded) + 1
		return existing
	if kind != FAVOUR:
		make_room(state)
	var row := {"id": state.trail.next_id, "kind": kind, "source_id": source_id, "title": title,
		"opened_turn": state.turn, "status": "pending", "claim": claim.duplicate(true),
		"cost": cost.duplicate(true), "condition": condition.duplicate(true),
		"reading": {"turn": -1, "share": NO_READING, "by_region": {}, "by_group": {}},
		"reviews": [], "folded": 0, "settled_turn": -1, "verdict": "", "report": ""}
	state.trail.next_id += 1
	state.trail.records.append(row)
	return row


static func settle(state: GameState, row: Dictionary, verdict: String, report: String) -> void:
	row["status"] = verdict
	row["verdict"] = verdict
	row["settled_turn"] = state.turn
	row["report"] = report
	var favour := String(row.get("kind", "")) == FAVOUR
	if not favour:
		_keep_for_the_ending(state, row, verdict)
	var settled: Array = state.trail.records.filter(func(r: Dictionary) -> bool:
		return int(r.settled_turn) >= 0 and (String(r.get("kind", "")) == FAVOUR) == favour)
	while settled.size() > (FAVOUR_ARCHIVE_LIMIT if favour else ARCHIVE_LIMIT):
		state.trail.records.erase(settled.pop_front())


## The ending cites the largest promise kept and the largest broken (L11). The
## archive keeps only the last ARCHIVE_LIMIT records, so these two are kept as
## records settle: replaced only by a larger claim, a tie going to the newer.
const ENDING_KEY := "epilogue_record"


static func _keep_for_the_ending(state: GameState, row: Dictionary, verdict: String) -> void:
	if not verdict in ["kept", "broken"]:
		return
	var kept: Dictionary = state.campaign_meta.get(ENDING_KEY, {})
	var held: Variant = kept.get(verdict)
	if not held is Dictionary:
		# Nothing kept yet for this verdict: a save from before L11 may still hold a
		# larger one in the archive, so start from the archive (this row is in it).
		var best := largest_in_archive(state, verdict)
		if not best.is_empty():
			best["verdict"] = verdict
			kept[verdict] = best
			state.campaign_meta[ENDING_KEY] = kept
			return
	var size := claim_size(row)
	if held is Dictionary and float(held.get("size", 0.0)) > size:
		return
	kept[verdict] = {"title": String(row.get("title", "")), "kind": String(row.get("kind", "")), "year": state.year,
		"verdict": verdict, "size": size}
	state.campaign_meta[ENDING_KEY] = kept


## The largest settled record of `verdict` the archive still holds, a tie going
## to the newer; {} if none. Its year is the year it settled.
static func largest_in_archive(state: GameState, verdict: String) -> Dictionary:
	var best: Dictionary = {}
	for r in state.trail.records:
		if String(r.get("verdict", "")) != verdict or String(r.get("kind", "")) == FAVOUR:
			continue
		if best.is_empty() or claim_size(r) >= float(best["size"]):
			var months := state.year * 12 + state.month - 1 - (state.turn - int(r["settled_turn"]))
			@warning_ignore("integer_division")
			best = {"title": String(r["title"]), "kind": String(r["kind"]), "year": months / 12, "size": claim_size(r)}
	return best


## How large a promise was: the money it committed (the claim names groups, not counts).
static func claim_size(row: Dictionary) -> float:
	return absf(float(row.get("cost", {}).get("money_m", 0.0)))


## What the verdict reads: the share as a fraction of what was achievable
## (design rule). A reading with no ceiling (a record from
## before it, or an action with none) is read as it stands.
static func measured(row: Dictionary) -> float:
	var reading: Dictionary = row.get("reading", {})
	var share := float(reading.get("share", NO_READING))
	if not reading.has("ceiling"):
		return share
	return LawDelivery.of_ceiling(share, float(reading.ceiling))


static func verdict_for(share: float) -> String:
	if share >= KEPT_AT:
		return "kept"
	if share >= PARTLY_AT:
		return "partly_kept"
	return "broken"


## What an open record is doing between reviews: nothing is judged until the
## first reading, a third of the way to the review date; after that it is on
## track (on course) if it holds ON_TRACK_AT of the plan, else lagging (behind).
## The plan is the action's own authored schedule when it has one (`planned`,
## 0..1), else the straight line to the review date. Never a verdict: only the
## review date settles kept, partly kept or broken.
static func interim_status(turn: int, start: int, review: int, share: float, planned := -1.0) -> String:
	var span := maxi(1, review - start)
	var elapsed := clampf(float(turn - start) / float(span), 0.0, 1.0)
	if elapsed < FIRST_READING or share < 0.0:
		return "delivering"
	var plan := planned if planned >= 0.0 else elapsed
	return "on_track" if share >= plan * ON_TRACK_AT else "lagging"


## At the limit, the oldest record that already has a reading closes early on
## its current share; failing that, the oldest record. The action that
## needed the room is never refused.
static func make_room(state: GameState) -> void:
	if open_count(state) < OPEN_LIMIT:
		return
	var pick: Dictionary = {}
	for r in state.trail.records:
		if int(r.settled_turn) >= 0 or String(r.get("kind", "")) == FAVOUR:
			continue
		if float(r.reading.share) >= 0.0:
			pick = r
			break
		if pick.is_empty():
			pick = r
	if pick.is_empty():
		return
	var share := measured(pick)
	var verdict := "abandoned" if share < 0.0 else verdict_for(share)
	# Review S9: a record still on course was not failing, so closing it early
	# for room never reads as broken.
	if verdict == "broken" and String(pick.status) in ["delivering", "on_track"]:
		verdict = "partly_kept"
	settle(state, pick, verdict, "Closed early to make room.")


## The newest row for an action, open or settled; 0 when the action has none.
static func id_for(state: GameState, kind: String, source_id: String) -> int:
	for i in range(state.trail.records.size() - 1, -1, -1):
		var r: Dictionary = state.trail.records[i]
		if String(r.kind) == kind and String(r.source_id) == source_id:
			return int(r.id)
	return 0


## The monthly pass. Reads figures the simulation already produced this month,
## sets each open commitment's status, and judges it on its review date.
## Returns the digest lines worth hearing. Changes no game figure.
static func monthly(state: GameState) -> Array[String]:
	var notes: Array[String] = []
	var changed: Array = []
	if state.trail == null:
		return notes
	for row: Dictionary in state.trail.records.duplicate():
		if int(row.settled_turn) >= 0:
			continue
		var before := String(row.status)
		_sync(state, row)
		if int(row.settled_turn) < 0:
			_judge(state, row)
		if String(row.status) != before:
			changed.append(int(row.id))
			var line := TrailText.note(state, row, before)
			if line != "":
				notes.append(line)
	state.campaign_meta["trail_changed"] = changed
	return notes


static func _planned(row: Dictionary, months: int) -> float:
	return LawDelivery.scheduled(String(row.source_id), months) if String(row.kind) == "law" else -1.0


static func _sync(state: GameState, row: Dictionary) -> void:
	match String(row.kind):
		"law":
			TrailLaws.sync(state, row)
		"programme":
			TrailProgrammes.sync(state, row)
		"deal":
			TrailDemands.sync(state, row)
		"promise":
			RegionDecisions.sync(state, row)
		"movement":
			MovementsSim.sync(state, row)


static func _judge(state: GameState, row: Dictionary) -> void:
	var claim: Dictionary = row.claim
	var start := int(claim.start_turn)
	if start < 0:
		return
	var share := measured(row)
	var review := int(claim.review_turn)
	if state.turn < review:
		row["status"] = interim_status(state.turn, start, review, share, _planned(row, state.turn - start))
		return
	var verdict := verdict_for(share)
	# What was promised (ceiling at opening), what reached people, and the benchmark the verdict used.
	var at_opening := float(claim.get("up_to", -1.0))
	var at_review := float(row.reading.get("ceiling", -1.0))
	row.reviews.append({"turn": state.turn, "share": float(row.reading.share), "measured": share, "verdict": verdict,
		"ceiling_at_opening": at_opening, "ceiling_at_review": at_review,
		"benchmark_moved": at_opening >= 0.0 and at_review >= 0.0 and absf(at_opening - at_review) >= 0.005})
	if verdict != "partly_kept" or row.reviews.size() >= REVIEW_LIMIT:
		settle(state, row, verdict, "")
	else:
		claim["review_turn"] = review + REVIEW_INTERVAL_MONTHS
		row["status"] = "lagging"


