class_name ConfidenceSim
extends RefCounted
## Confidence votes and the snap elections they cause. The outcome of a vote is
## a deterministic seat tally; only whether a weak government is *forced* into
## one is rolled (state.rng). Port of the Python engine/stability.py vote.

const CALL_COST := 15.0
const COOLDOWN_MONTHS := 12
const GRACE_AFTER_ELECTION := 6
const FORCED_THRESHOLD := 0.30
const FORCED_BASE_CHANCE := 0.05
const SNAP_STABILITY_FLOOR := 0.08
const SURVIVE_STABILITY := 0.08
const LOSS_STABILITY := 0.12
const LOSS_CAPITAL := 20.0
const AFFINITY_SPAN := 2.83
## L10: a bloc of a governing party that the opposition has courted down to this
## loyalty votes against the government (unconfirmed; the S15 probe tunes it).
const DEFECT_THRESHOLD := 0.25


static func tally(state: GameState) -> Dictionary:
	var ruling: Faction = null
	for f in state.country.factions:
		if f.id == state.ruling_faction_id:
			ruling = f
	var yes := 0
	var no := 0
	var total := 0
	for f in state.country.factions:
		if f.seats <= 0:
			continue
		total += f.seats
		var backs: bool
		if f.in_coalition or f.id == state.ruling_faction_id:
			backs = true
		elif state.player.in_government:
			backs = f.loyalty >= 0.0
		elif f.id == state.player.faction_id or ruling == null:
			backs = false
		else:
			backs = 1.0 - f.effective_ideology().distance_to(ruling.effective_ideology()) / AFFINITY_SPAN >= 0.5
		var defecting := _courted_seats(state, f) if backs else 0
		if backs:
			yes += f.seats - defecting
			no += defecting
		else:
			no += f.seats
	return {"for": yes, "against": no, "threshold": total / 2 + 1}


## L10: seats of the party's blocs that the opposition has courted into voting against.
static func _courted_seats(state: GameState, f: Faction) -> int:
	if state.player.in_government or state.opposition.courted.is_empty() or f.wings.is_empty():
		return 0
	var split := ParliamentaryVote._split_seats(f.wings, f.seats)
	var seats := 0
	for w in f.wings:
		if OppositionSim.courted_votes_against(state, w, "confidence"):
			seats += int(split.get(w.id, 0))
	return seats


static func _block_reason(state: GameState) -> String:
	if state.turn - state.last_election_turn < GRACE_AFTER_ELECTION:
		return "Parliament has only just been elected."
	var last := int(state.campaign_meta.get("confidence_vote_turn", -9999))
	if state.turn - last < COOLDOWN_MONTHS:
		return "There was a confidence vote not long ago, so the next is possible in %s." % OptionPreview.months(COOLDOWN_MONTHS - (state.turn - last))
	return ""


static func call_vote(state: GameState) -> Dictionary:
	var reason := _block_reason(state)
	if reason == "" and state.player.political_capital < CALL_COST:
		reason = "Requires %.0f political capital." % CALL_COST
	if reason != "":
		return {"ok": false, "error": reason}
	state.player.political_capital -= CALL_COST
	var opener := "The government has chosen to call a confidence vote." if state.player.in_government \
		else "Your party has tabled a motion of no confidence in the government."
	var notes: Array[String] = [opener]
	var survived := _resolve(state, notes, false)
	state.monthly_digest.append_array(notes)
	return {"ok": true, "survived": survived, "message": notes[1] if notes.size() > 1 else opener, "notes": notes}


## Monthly: a collapsing government may be forced into a vote, or straight to the polls.
static func monthly(state: GameState) -> Array[String]:
	var notes: Array[String] = []
	if _block_reason(state) != "":
		return notes
	if state.stability_value <= SNAP_STABILITY_FLOOR:
		notes.append("The state cannot be governed, and parliament is dissolved.")
		notes.append_array(_snap(state))
		return notes
	if state.stability_value >= FORCED_THRESHOLD:
		return notes
	var chance := minf(0.5, FORCED_BASE_CHANCE + (FORCED_THRESHOLD - state.stability_value) * 1.2)
	if state.rng.next_float() >= chance:
		return notes
	notes.append("Sensing weakness, the opposition forces a confidence vote.")
	_resolve(state, notes, true)
	return notes


static func _resolve(state: GameState, notes: Array[String], forced: bool) -> bool:
	state.campaign_meta["confidence_vote_turn"] = state.turn
	var count := tally(state)
	OppositionSim.spend_courted_favours(state, "confidence")
	var line := "%d–%d (needed %d)" % [count["for"], count["against"], count["threshold"]]
	var survived := int(count["for"]) >= int(count["threshold"])
	state.campaign_meta["confidence_last_vote"] = {"turn": state.turn, "forced": forced, "survived": survived,
		"for": count["for"], "against": count["against"], "threshold": count["threshold"]}
	if survived:
		state.stability_value = minf(0.95, state.stability_value + SURVIVE_STABILITY)
		notes.append("CONFIDENCE VOTE — the government survives %s." % line)
		return true
	notes.append("CONFIDENCE VOTE LOST — %s. The government falls." % line)
	state.stability_value = maxf(0.05, state.stability_value - LOSS_STABILITY)
	if state.player.in_government:
		state.player.political_capital = maxf(0.0, state.player.political_capital - LOSS_CAPITAL)
	notes.append_array(_snap(state))
	return false


static func _snap(state: GameState) -> Array[String]:
	return Elections.report(state, Elections.hold(state, true))


## The lines that decide a confidence vote, as hover rows.
static func rules(state: GameState) -> Array:
	var backing := "A party outside the coalition backs you as long as its loyalty to you is zero or more" if state.player.in_government \
		else "Outside the government, another party backs it when its views are close to the ruling party's"
	var rows: Array = [{"text": "A vote can be forced on the government once stability is below %.0f%%" % (FORCED_THRESHOLD * 100.0), "tone": 0},
		{"text": "At %.0f%% stability or lower parliament is dissolved" % (SNAP_STABILITY_FLOOR * 100.0), "tone": 0},
		{"text": "No confidence vote or dissolution within %d months of an election or %d of a confidence vote" % [GRACE_AFTER_ELECTION, COOLDOWN_MONTHS], "tone": 0},
		{"text": backing, "tone": 0}]
	if not state.player.in_government:
		# L10: courting can turn a governing bloc's seats against the government.
		rows.append({"text": "Court a governing bloc down to %.0f%% loyalty and it votes against the government" % (DEFECT_THRESHOLD * 100.0), "tone": 0})
	return rows


## Snapshot contract: {call_eligible, call_reason, call_cost, tally: {for, against, threshold}, last_vote_turn,
## last_vote: null|{turn, forced, survived, for, against, threshold}, forced_this_month: bool}.
static func read_model(state: GameState) -> Dictionary:
	var reason := _block_reason(state)
	if reason == "" and state.player.political_capital < CALL_COST:
		reason = "Requires %.0f political capital." % CALL_COST
	var last: Variant = state.campaign_meta.get("confidence_last_vote")
	var last_vote: Variant = (last as Dictionary).duplicate() if last is Dictionary else null
	return {"call_eligible": reason == "", "call_reason": reason, "call_cost": CALL_COST, "cost": CALL_COST, "currency": "pc",
		"tally": tally(state), "last_vote_turn": int(state.campaign_meta.get("confidence_vote_turn", -1)),
		"last_vote": last_vote,
		"rules": rules(state),
		"forced_this_month": last_vote != null and bool(last_vote["forced"]) and int(last_vote["turn"]) == state.turn}
