class_name Favours
extends RefCounted
## Favours owed (lesson L3). A favour is a standing item between the player and
## one bloc: "they owe you" (called in once, on one vote or one appointment) or
## "you owe them" (costs the bloc's patience each month until repaid). At most
## one of each direction per bloc; a second event refreshes the date. Favours
## are made only in government. Loyalty moves only through the cause ledger.

const OWED_TO_YOU := "owed_to_you"
const YOU_OWE := "you_owe"
const DIRECTIONS := [OWED_TO_YOU, YOU_OWE]
const REASONS := ["promise_kept", "budget_won", "challenge_accommodated", "lobbied", "asked"]
## A called-in favour moves its bloc's lean on the bill by this much: one full lobbying effort.
const FAVOUR_LEAN := 0.5  # == LawActions.LOBBY_CAP (test_favours checks it)
## While a favour you owe is unpaid, the bloc's loyalty falls this much a month (in government only)...
const UNPAID_COST := 0.004
## ...for at most this many months, when it is broken and the bloc's loyalty drops BROKEN_COST.
const UNPAID_MONTHS := 12
const BROKEN_COST := 0.05
## Closed favours kept in state.domestic.favours (the trail keeps the record).
const CLOSED_KEPT := 32


## A favours.json line; `fallback` while the catalogue does not have it yet.
static func _text(section: String, key: String, fallback := "") -> String:
	var line := String(ContentRepository.load_all().get("catalogs", {}).get("favours", {}).get(section, {}).get(key, ""))
	return fallback if line == "" else line


## Refusal with no government bill pending (the law desk's line until favours.json has its own).
static func no_bill_reason() -> String:
	return _text("refusals", "no_bill", "No government bill is awaiting a vote.")


## The month's digest line for a favour you owe: `kind` "unpaid_month" or "broken".
## Until favours.json has the lines, the cause ledger's label and the bloc.
static func digest_line(kind: String, bloc: String) -> String:
	var label_id := "favour_unpaid" if kind == "unpaid_month" else "favour_broken"
	var fallback := "%s: %s." % [_cause_line("event" if kind == "unpaid_month" else "broke", label_id), bloc]
	return _text("digest", kind, fallback).format({"bloc": bloc})


static func _cause_line(kind: String, label_id: String) -> String:
	return CauseLedger.label({"kind": kind, "label_id": label_id})


## [faction, wing] for a bloc id, or [].
static func _pair(state: GameState, wing_id: String) -> Array:
	for f in state.country.factions:
		for w in f.wings:
			if w.id == wing_id:
				return [f, w]
	return []


static func _rows(state: GameState) -> Array[Dictionary]:
	if state.domestic == null:
		var none: Array[Dictionary] = []
		return none
	return state.domestic.favours


## The bloc's open favour of `direction`, or {}.
static func live(state: GameState, wing_id: String, direction: String) -> Dictionary:
	for row in _rows(state):
		if int(row.get("spent_turn", -1)) < 0 and String(row.wing_id) == wing_id and String(row.direction) == direction:
			return row
	return {}


static func _pending_id(state: GameState) -> String:
	var law := LawActions._pending(state)
	return "" if law == null else law.id


## Makes a favour, or refreshes the bloc's open one of the same direction (never
## stacks). Government only: in opposition nothing is made and {} is returned.
static func make(state: GameState, wing: Faction.Wing, direction: String, reason: String, bill_id := "") -> Dictionary:
	if state == null or state.player == null or not state.player.in_government or wing == null:
		return {}
	DomesticPolitics.ensure(state)
	var row := live(state, wing.id, direction)
	if not row.is_empty():
		row["opened_turn"] = state.turn
		row["reason"] = reason
		row["bill_id"] = bill_id
		return row
	var pair := _pair(state, wing.id)
	if pair.is_empty():
		return {}
	var f: Faction = pair[0]
	var title := _text("trail", direction).format({"bloc": wing.name})
	var claim := {"text": title + ".", "who": [{"kind": "party", "id": f.id, "side": "gains"}],
		"wing_id": wing.id, "direction": direction, "reason": reason, "start_turn": -1, "review_turn": -1}
	var record := Trail.open_record(state, Trail.FAVOUR, "favour:%s:%s" % [direction, wing.id], title, claim,
		{"pc": 0.0, "money_m": 0.0, "workload": 0.0}, {"portfolio": "", "needs": []})
	record["status"] = "delivering"
	row = {"id": int(record.id), "wing_id": wing.id, "direction": direction, "reason": reason,
		"opened_turn": state.turn, "trail_id": int(record.id), "spent_turn": -1,
		"bill_id": bill_id, "called_on": "", "unpaid_months": 0}
	state.domestic.favours.append(row)
	var label_id := "favour_given" if direction == OWED_TO_YOU else "favour_owed"
	CauseLedger.note(state, wing, "loyalty", CauseLedger.cause("gave" if direction == OWED_TO_YOU else "promised",
		label_id, str(int(row.id)), wing.name))
	return row


static func _record(state: GameState, row: Dictionary) -> Dictionary:
	for r in state.trail.records:
		if int(r.id) == int(row.trail_id):
			return r
	return {}


## Closes a favour: spent, repaid, broken or dropped; its trail record settles.
static func _close(state: GameState, row: Dictionary, verdict: String, report := "") -> void:
	row["spent_turn"] = state.turn
	row["called_on"] = ""
	var record := _record(state, row)
	if not record.is_empty() and int(record.settled_turn) < 0:
		Trail.settle(state, record, verdict, report)
	var closed := state.domestic.favours.filter(func(r: Dictionary) -> bool: return int(r.get("spent_turn", -1)) >= 0)
	while closed.size() > CLOSED_KEPT:
		state.domestic.favours.erase(closed.pop_front())


static func _note(state: GameState, row: Dictionary, kind: String, label_id: String) -> void:
	var pair := _pair(state, String(row.wing_id))
	if not pair.is_empty():
		CauseLedger.note(state, pair[1], "loyalty", CauseLedger.cause(kind, label_id, str(int(row.id)), (pair[1] as Faction.Wing).name))


## A favour you owe, repaid (review revision 1): settles kept and stops the cost.
static func repay(state: GameState, row: Dictionary) -> void:
	_close(state, row, "kept", _cause_line("kept", "favour_repaid") + ".")
	_note(state, row, "kept", "favour_repaid")


## Why the bloc's favour cannot be called in now, or "".
static func call_in_reason(state: GameState, wing_id: String) -> String:
	if state == null or state.player == null or not state.player.in_government:
		return _text("refusals", "opposition")
	if not live(state, wing_id, YOU_OWE).is_empty():
		return _text("refusals", "you_owe")
	var owed := live(state, wing_id, OWED_TO_YOU)
	if owed.is_empty() or (String(owed.called_on) != "" and String(owed.called_on) == _pending_id(state)):
		return _text("refusals", "none_owed")
	return ""


## Calls the bloc's favour in on the pending government bill: its lean gains
## FAVOUR_LEAN, shown in the vote preview; spent when the vote is held.
static func call_in_vote(state: GameState, wing_id: String) -> Dictionary:
	var reason := call_in_reason(state, wing_id)
	if reason == "" and _pending_id(state) == "":
		reason = no_bill_reason()
	if reason != "":
		return {"ok": false, "error": reason, "message": reason}
	var owed := live(state, wing_id, OWED_TO_YOU)
	owed["called_on"] = _pending_id(state)
	return {"ok": true, "message": _cause_line("kept", "favour_called_in") + "."}


## Why the player cannot ask the bloc for a favour on the pending bill, or "".
static func ask_reason(state: GameState, wing_id: String) -> String:
	if state == null or state.player == null or not state.player.in_government:
		return _text("refusals", "opposition")
	if _pending_id(state) == "":
		return no_bill_reason()
	var pair := _pair(state, wing_id)
	if pair.is_empty():
		return _text("refusals", "none_owed")
	if not live(state, wing_id, YOU_OWE).is_empty():
		return _text("refusals", "you_owe")
	# They already owe you one: call that in instead.
	if not live(state, wing_id, OWED_TO_YOU).is_empty():
		return _text("refusals", "already_owed", _text("actions", "call_in_vote")).format({"bloc": String(pair[1].name)})
	return ""


## "Ask for a favour": the bloc leans FAVOUR_LEAN toward the pending bill, and
## you owe them for it.
static func ask(state: GameState, wing_id: String) -> Dictionary:
	var reason := ask_reason(state, wing_id)
	if reason != "":
		return {"ok": false, "error": reason, "message": reason}
	var bill_id := _pending_id(state)
	var row := make(state, _pair(state, wing_id)[1], YOU_OWE, "asked", bill_id)
	row["called_on"] = bill_id
	return {"ok": true, "message": _cause_line("promised", "favour_owed") + "."}


## The motion field `favour_wings`: {wing_id: FAVOUR_LEAN} for each favour called in on the bill.
static func wings_on(state: GameState, bill_id: String) -> Dictionary:
	var out := {}
	for row in _rows(state):
		if int(row.get("spent_turn", -1)) < 0 and bill_id != "" and String(row.get("called_on", "")) == bill_id:
			out[String(row.wing_id)] = FAVOUR_LEAN
	# L10: in opposition, blocs courted away from the government lean against its bills.
	out.merge(OppositionSim.courted_leans(state, bill_id), true)
	return out


## After a government bill's vote. Repays what you owe the blocs that leaned
## for a bill that passed (never the bill the favour was owed for), spends the
## favours called in on it, and makes "you owe them" for each lobbied party
## whose dominant bloc voted for it.
static func after_vote(state: GameState, law: Law, projection: Dictionary, passed: bool) -> void:
	if state.domestic == null:
		return
	var leaned := {}
	for party in projection.get("breakdown", []):
		for w in party.get("wings", []):
			if float(w["lean"]) >= 0.0:
				leaned[String(w["wing_id"])] = true
	for row in state.domestic.favours.duplicate():
		if int(row.get("spent_turn", -1)) >= 0:
			continue
		var called := String(row.get("called_on", "")) == law.id
		if String(row.direction) == YOU_OWE:
			if passed and leaned.has(String(row.wing_id)) and String(row.get("bill_id", "")) != law.id:
				repay(state, row)
			elif called:
				row["called_on"] = ""
		elif called:
			_close(state, row, "kept", _cause_line("kept", "favour_called_in") + ".")
			_note(state, row, "kept", "favour_called_in")
	for faction_id in law.lobbying_bonus:
		if float(law.lobbying_bonus[faction_id]) <= 0.0:
			continue
		var f := EffectBundle.resolve_faction(state, String(faction_id))
		var wing: Faction.Wing = null if f == null else f.dominant_wing()
		if wing != null and leaned.has(wing.id):
			make(state, wing, YOU_OWE, "lobbied", law.id)


## A withdrawn bill: favours called in on it return unspent; a favour asked
## for it is dropped, owed to no one.
static func withdrawn(state: GameState, bill_id: String) -> void:
	for row in _rows(state).duplicate():
		if int(row.get("spent_turn", -1)) >= 0 or String(row.get("called_on", "")) != bill_id:
			continue
		if String(row.direction) == YOU_OWE and String(row.reason) == "asked" and String(row.get("bill_id", "")) == bill_id:
			_close(state, row, "abandoned")
		else:
			row["called_on"] = ""


## An appointment that replaces a minister of `old_faction_id`'s party: with a
## favour called in from one of that party's blocs, the party takes it without
## the loyalty cost. True when a favour was spent so.
static func waive_dismissal(state: GameState, wing_id: String, old_faction_id: String) -> bool:
	if wing_id == "" or call_in_reason(state, wing_id) != "":
		return false
	var pair := _pair(state, wing_id)
	if pair.is_empty() or (pair[0] as Faction).id != old_faction_id:
		return false
	var row := live(state, wing_id, OWED_TO_YOU)
	_close(state, row, "kept", _cause_line("kept", "favour_called_in") + ".")
	_note(state, row, "kept", "favour_called_in")
	return true


## A minister from the party is appointed: what you owe its blocs is repaid.
static func repay_party(state: GameState, faction_id: String) -> void:
	if state.player == null or not state.player.in_government:
		return
	for row in _rows(state).duplicate():
		if int(row.get("spent_turn", -1)) < 0 and String(row.direction) == YOU_OWE:
			var pair := _pair(state, String(row.wing_id))
			if not pair.is_empty() and (pair[0] as Faction).id == faction_id:
				repay(state, row)


## A budget line the bloc prioritises is past BudgetPushback's "won" mark:
## what you owe it is repaid, and it owes you.
static func budget_won(state: GameState, wing: Faction.Wing) -> void:
	if state.player == null or not state.player.in_government:
		return
	var owed := live(state, wing.id, YOU_OWE)
	if not owed.is_empty():
		repay(state, owed)
	make(state, wing, OWED_TO_YOU, "budget_won")


## The monthly cost of what you owe, in government only (it pauses in
## opposition). At UNPAID_MONTHS unpaid the favour is broken.
## Returns the digest lines: one a month per favour you owe, unpaid, and one when it breaks.
static func monthly(state: GameState) -> Array[String]:
	var notes: Array[String] = []
	if state.player == null or not state.player.in_government:
		return notes
	for row in _rows(state).duplicate():
		if int(row.get("spent_turn", -1)) >= 0 or String(row.direction) != YOU_OWE:
			continue
		var pair := _pair(state, String(row.wing_id))
		if pair.is_empty():
			continue
		var wing: Faction.Wing = pair[1]
		CauseLedger.shift(state, wing, "loyalty", -UNPAID_COST, CauseLedger.cause("event", "favour_unpaid", str(int(row.id)), wing.name))
		row["unpaid_months"] = int(row.get("unpaid_months", 0)) + 1
		if int(row.unpaid_months) >= UNPAID_MONTHS:
			CauseLedger.shift(state, wing, "loyalty", -BROKEN_COST, CauseLedger.cause("broke", "favour_broken", str(int(row.id)), wing.name))
			_close(state, row, "broken", _cause_line("broke", "favour_broken") + ".")
			notes.append(digest_line("broken", wing.name))
		else:
			notes.append(digest_line("unpaid_month", wing.name))
	return notes


## The end of a term: a favour they owe you, still uncalled, is dropped.
static func on_election(state: GameState) -> void:
	for row in _rows(state).duplicate():
		if int(row.get("spent_turn", -1)) < 0 and String(row.direction) == OWED_TO_YOU:
			_close(state, row, "abandoned")


## The bloc's favours as the Politics desk reads them:
## {owed_to_you, you_owe, ask}; each favour {heading, reason, since, can_call_in,
## reason_if_not, trail_id, months_left} or null when there is none.
static func desk(state: GameState, wing_id: String) -> Dictionary:
	var ask_why := ask_reason(state, wing_id)
	return {"owed_to_you": _desk_item(state, live(state, wing_id, OWED_TO_YOU), call_in_reason(state, wing_id)),
		"you_owe": _desk_item(state, live(state, wing_id, YOU_OWE), _text("refusals", "you_owe")),
		"call_in_label": _text("actions", "call_in_vote"),
		"call_in_appointment_label": _text("actions", "call_in_appointment"),
		"ask": {"label": _text("actions", "ask"), "enabled": ask_why == "", "reason": ask_why}}


static func _desk_item(state: GameState, row: Dictionary, why_not: String) -> Variant:
	if row.is_empty():
		return null
	var owed := String(row.direction) == OWED_TO_YOU
	return {"heading": _text("headings", String(row.direction)), "reason": _text("reasons", String(row.reason)),
		"since": TrailText.month_year(state, int(row.opened_turn)), "trail_id": int(row.trail_id),
		"can_call_in": owed and why_not == "", "reason_if_not": "" if owed and why_not == "" else why_not,
		"called_in": String(row.get("called_on", "")) != "" and String(row.called_on) == _pending_id(state),
		"months_left": -1 if owed else UNPAID_MONTHS - int(row.get("unpaid_months", 0))}
