extends SceneTree

## Lesson L3: favours owed. A kept promise (and the other making events) makes
## "they owe you", called in once on a vote or an appointment; lobbying and
## asking make "you owe them", which costs the bloc's loyalty each month until
## repaid by a real act, and breaks at twelve months. Government only. Both
## branches in every test; every figure is read from the constant that sets it.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const SLOT := "l3test-favours"
const EPS := 1e-9


static func _state(role := "government") -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	ForeignSim.ensure(state)
	return state


static func _line(section: String, key: String) -> String:
	return String(ContentRepository.load_all()["catalogs"]["favours"][section][key])


static func _pair(state: GameState, wing_id: String) -> Array:
	for f in state.country.factions:
		for w in f.wings:
			if w.id == wing_id:
				return [f, w]
	return []


static func _wing(state: GameState, wing_id: String) -> Faction.Wing:
	return _pair(state, wing_id)[1]


## Every bloc of a party with two or more blocs and seats: the ones a vote splits.
static func _split_wings(state: GameState) -> Array[String]:
	var out: Array[String] = []
	for f in state.country.factions:
		if f.seats > 0 and f.wings.size() >= 2:
			for w in f.wings:
				out.append(w.id)
	out.sort()
	return out


## Tables the first statutory bill that can be tabled; its id, or "".
static func _propose(state: GameState) -> String:
	state.player.political_capital = 1000.0
	for law in LawActions.catalog_laws():
		if law.tier == "statutory" and LawActions.propose(state, law.id).get("ok", false):
			return law.id
	return ""


## wing_id -> lean on the pending bill, as the vote projection reads it.
static func _leans(state: GameState) -> Dictionary:
	var out := {}
	for party in LawActions.projection(state, state.pending_law)["breakdown"]:
		for w in party["wings"]:
			out[String(w["wing_id"])] = float(w["lean"])
	return out


## A bloc whose lean is inside the clamp with room for a whole favour, so the
## favour shows in full; "" if none.
static func _movable(leans: Dictionary, skip: Array = []) -> String:
	var ids: Array = leans.keys()
	ids.sort()
	for id in ids:
		if not id in skip and float(leans[id]) > -1.0 and float(leans[id]) <= 1.0 - Favours.FAVOUR_LEAN:
			return String(id)
	return ""


## A promise to the bloc that falls due now, kept or broken, judged by the month's pass.
static func _promise(state: GameState, wing_id: String, keep: bool) -> void:
	DomesticPolitics.ensure(state)
	var d := state.domestic
	d.promises.append({"id": d.next_promise_id, "counterpart_id": "wing:" + wing_id, "kind": "budget",
		"target": "state_administration", "threshold": 0.0 if keep else 1.0e9,
		"progress": DomesticPolitics.REQUIRED_FUNDING_MONTHS - 1, "made_turn": state.turn, "due_turn": state.turn,
		"evaluated_turn": -1, "resolved_turn": -1, "status": "open", "label": "test promise"})
	d.next_promise_id += 1
	DomesticPolitics.monthly(state)


static func _record(state: GameState, row: Dictionary) -> Dictionary:
	for r in state.trail.records:
		if int(r.id) == int(row.trail_id):
			return r
	return {}


static func _live_count(state: GameState, wing_id: String, direction: String) -> int:
	var n := 0
	for r in state.domestic.favours:
		if int(r.spent_turn) < 0 and String(r.wing_id) == wing_id and String(r.direction) == direction:
			n += 1
	return n


func _test_a_kept_promise_called_in_on_a_vote(t) -> void:
	t.equal(Favours.FAVOUR_LEAN, LawActions.LOBBY_CAP, "a favour is worth one full lobbying effort")
	var state := _state()
	var bill := _propose(state)
	t.truth(bill != "", "sanity: a bill is before parliament")
	var before := _leans(state)
	var wing_id := _movable(before)
	var other := _movable(before, [wing_id])
	t.truth(wing_id != "" and other != "", "sanity: two blocs with room to move (%s, %s)" % [wing_id, other])
	_promise(state, other, false)
	t.truth(Favours.live(state, other, Favours.OWED_TO_YOU).is_empty(), "a broken promise makes no favour")
	_promise(state, wing_id, true)
	var owed := Favours.live(state, wing_id, Favours.OWED_TO_YOU)
	t.truth(not owed.is_empty() and String(owed.reason) == "promise_kept", "a kept promise makes \"they owe you\"")
	# The promises themselves moved loyalty, and so the leans: measure from here.
	before = _leans(state)
	t.truth(float(before[wing_id]) > -1.0 and float(before[wing_id]) <= 1.0 - Favours.FAVOUR_LEAN, "sanity: the bloc still has room to move")
	t.equal(_leans(state), before, "uncalled, the favour leaves the projection as it was")
	t.equal(LawActions.read_model(state)["pending_preview"]["favour_wings"], {}, "and the preview shows no favour")
	t.truth(Favours.call_in_vote(state, wing_id).get("ok", false), "the favour is called in on the bill")
	var after := _leans(state)
	t.near(float(after[wing_id]) - float(before[wing_id]), Favours.FAVOUR_LEAN, EPS, "that bloc's lean moves by exactly FAVOUR_LEAN")
	t.truth(before.keys().all(func(id: String) -> bool: return id == wing_id or float(after[id]) == float(before[id])), "and no other bloc moves")
	t.truth(LawActions.read_model(state)["pending_preview"]["favour_wings"].has(wing_id), "the vote preview shows it before the vote")
	t.equal(Favours.call_in_reason(state, wing_id), _line("refusals", "none_owed"), "it cannot be called in twice on one bill")
	LawActions.withdraw(state)
	owed = Favours.live(state, wing_id, Favours.OWED_TO_YOU)
	t.truth(not owed.is_empty() and String(owed.called_on) == "", "withdrawing the bill returns the favour unspent")
	t.equal(Favours.call_in_reason(state, wing_id), "", "and it can be called in again")
	t.equal(_propose(state), bill, "sanity: the same bill is tabled again")
	t.truth(Favours.call_in_vote(state, wing_id).get("ok", false), "called in on the new tabling")
	LawActions.vote(state)
	t.truth(Favours.live(state, wing_id, Favours.OWED_TO_YOU).is_empty(), "the vote spends it, pass or fail")
	t.equal(String(_record(state, owed).get("verdict", "")), "kept", "its trail record settles kept")
	var next := _propose(state)
	t.truth(next != "", "sanity: a second bill is before parliament")
	t.equal(Favours.wings_on(state, next), {}, "a second vote shows the favour spent")
	t.equal(Favours.call_in_reason(state, wing_id), _line("refusals", "none_owed"), "and there is nothing left to call in")
	t.equal(CauseLedger.gaps(state), [], "every loyalty move went through the ledger")


func _test_asking_for_a_favour(t) -> void:
	var state := _state()
	_propose(state)
	var before := _leans(state)
	var wing_id := _movable(before)
	t.equal(Favours.call_in_reason(state, wing_id), _line("refusals", "none_owed"), "nothing owed, nothing to call in")
	var other := _movable(before, [wing_id])
	Favours.make(state, _wing(state, other), Favours.OWED_TO_YOU, "promise_kept")
	var catalog: Dictionary = ContentRepository.load_all()["catalogs"]["favours"]["refusals"]
	var refusal := Favours.ask_reason(state, other)
	t.equal(refusal, String(catalog.get("already_owed", _line("actions", "call_in_vote"))).format({"bloc": _wing(state, other).name}),
		"asking a bloc that already owes you is refused")
	t.truth(not refusal.contains("{"), "and the refusal names the bloc, not a placeholder (%s)" % refusal)
	t.equal(Favours.ask_reason(state, wing_id), "", "asking one that owes you nothing is not")
	var asked := DomesticPoliticsActions.act(state, "favour_ask", {"wing_id": wing_id})
	t.truth(asked.get("ok", false), "\"Ask for a favour\" is taken")
	t.near(float(_leans(state)[wing_id]) - float(before[wing_id]), Favours.FAVOUR_LEAN, EPS, "the bloc leans FAVOUR_LEAN toward the bill")
	var owe := Favours.live(state, wing_id, Favours.YOU_OWE)
	t.truth(not owe.is_empty() and String(owe.reason) == "asked", "and you owe them for it")
	var again := DomesticPoliticsActions.act(state, "favour_ask", {"wing_id": wing_id})
	t.equal(String(again.get("message", "")), _line("refusals", "you_owe"), "asking again while you owe them is refused")
	t.equal(Favours.call_in_reason(state, wing_id), _line("refusals", "you_owe"), "and so is calling one of theirs in")
	LawActions.withdraw(state)
	t.truth(Favours.live(state, wing_id, Favours.YOU_OWE).is_empty(), "withdrawing the bill drops the favour asked for it")
	t.equal(String(_record(state, owe).get("verdict", "")), "abandoned", "its record reads dropped")
	_propose(state)
	DomesticPoliticsActions.act(state, "favour_ask", {"wing_id": wing_id})
	var result := LawActions.vote(state)
	t.truth(not Favours.live(state, wing_id, Favours.YOU_OWE).is_empty(),
		"a vote never repays the favour asked for that same bill (passed: %s)" % result.get("passed", false))


func _test_what_you_owe_costs(t) -> void:
	var state := _state()
	var ids := _split_wings(state)
	var a := _wing(state, ids[0])
	var c := _wing(state, ids[1])
	var party: Faction = _pair(state, a.id)[0]
	Favours.make(state, a, Favours.YOU_OWE, "lobbied")
	var la := a.loyalty
	var lc := c.loyalty
	var lines := Favours.monthly(state)
	t.equal(Array(lines), [Favours.digest_line("unpaid_month", a.name)], "one digest line for the month unpaid")
	t.truth(not lines[0].contains("{"), "naming the bloc: %s" % lines[0])
	t.near(la - a.loyalty, Favours.UNPAID_COST, EPS, "\"you owe them\" lowers the bloc's loyalty UNPAID_COST a month")
	t.equal(c.loyalty, lc, "a bloc you owe nothing does not move")
	var owe := Favours.live(state, a.id, Favours.YOU_OWE)
	Favours.repay_party(state, party.id)
	t.truth(Favours.live(state, a.id, Favours.YOU_OWE).is_empty(), "a minister of the bloc's party repays it")
	t.equal(String(_record(state, owe).get("verdict", "")), "kept", "and the record settles kept")
	t.equal(String(CauseLedger.memory(state, a)[0]["kind"]), "kept", "the bloc remembers it repaid")
	la = a.loyalty
	t.equal(Favours.monthly(state).size(), 0, "repaid, no digest line")
	t.equal(a.loyalty, la, "and the fall stops")
	# A budget line the bloc wants, past the "won" mark, repays too, and makes them owe you.
	Favours.make(state, a, Favours.YOU_OWE, "lobbied")
	Favours.budget_won(state, a)
	t.truth(Favours.live(state, a.id, Favours.YOU_OWE).is_empty() and not Favours.live(state, a.id, Favours.OWED_TO_YOU).is_empty(),
		"a won budget line repays what you owe and makes them owe you")
	# Unpaid for twelve months: broken.
	Favours.make(state, c, Favours.YOU_OWE, "lobbied")
	var broken := Favours.live(state, c.id, Favours.YOU_OWE)
	var start := c.loyalty
	for i in range(Favours.UNPAID_MONTHS - 1):
		Favours.monthly(state)
	t.truth(not Favours.live(state, c.id, Favours.YOU_OWE).is_empty(), "still owed one month short of the limit")
	t.near(start - c.loyalty, (Favours.UNPAID_MONTHS - 1) * Favours.UNPAID_COST, EPS, "costing UNPAID_COST each month")
	t.equal(Array(Favours.monthly(state)), [Favours.digest_line("broken", c.name)], "the month it breaks says so instead")
	t.near(start - c.loyalty, Favours.UNPAID_MONTHS * Favours.UNPAID_COST + Favours.BROKEN_COST, EPS,
		"at UNPAID_MONTHS it breaks and the loyalty falls BROKEN_COST more")
	t.equal(String(_record(state, broken).get("verdict", "")), "broken", "the record reads broken")
	t.truth(Favours.live(state, c.id, Favours.YOU_OWE).is_empty(), "and the debt is cleared")
	var lc2 := c.loyalty
	Favours.monthly(state)
	t.equal(c.loyalty, lc2, "a cleared debt costs nothing more")
	t.equal(CauseLedger.gaps(state), [], "every loyalty move went through the ledger")


func _test_the_limit(t) -> void:
	var state := _state()
	var w := _wing(state, _split_wings(state)[0])
	var open_before := Trail.open_count(state)
	var errors_before := Array(StateValidator.validate(state))
	var first := Favours.make(state, w, Favours.OWED_TO_YOU, "promise_kept")
	state.turn += 1
	var second := Favours.make(state, w, Favours.OWED_TO_YOU, "budget_won")
	t.equal(_live_count(state, w.id, Favours.OWED_TO_YOU), 1, "a second favour of the same direction never stacks")
	t.truth(is_same(first, second) and int(second.opened_turn) == state.turn and String(second.reason) == "budget_won",
		"it refreshes the date")
	t.equal(state.trail.records.filter(func(r: Dictionary) -> bool: return String(r.kind) == Trail.FAVOUR).size(), 1, "one trail record")
	Favours.make(state, w, Favours.YOU_OWE, "lobbied")
	t.equal(_live_count(state, w.id, Favours.YOU_OWE), 1, "the other direction stands beside it")
	t.equal(Trail.open_count(state), open_before, "favour records take no commitment's room")
	t.equal(Array(StateValidator.validate(state)), errors_before, "the state is as valid as it was")


func _test_government_only(t) -> void:
	var opp := _state("opposition")
	var w := _wing(opp, _split_wings(opp)[0])
	t.truth(not opp.player.in_government, "sanity: the opposition campaign")
	t.equal(Favours.make(opp, w, Favours.OWED_TO_YOU, "promise_kept"), {}, "in opposition no \"they owe you\" forms")
	t.equal(Favours.make(opp, w, Favours.YOU_OWE, "lobbied"), {}, "nor \"you owe them\"")
	t.equal(opp.domestic.favours.size(), 0, "nothing is stored")
	t.equal(Favours.call_in_reason(opp, w.id), _line("refusals", "opposition"), "calling in is refused, with the reason")
	t.equal(Favours.ask_reason(opp, w.id), _line("refusals", "opposition"), "and so is asking")
	var gov := _state()
	var gw := _wing(gov, w.id)
	t.truth(not Favours.make(gov, gw, Favours.OWED_TO_YOU, "promise_kept").is_empty(), "in government \"they owe you\" forms")
	t.equal(Favours.call_in_reason(gov, gw.id), "", "and can be called in")
	var other := _wing(gov, _split_wings(gov)[1])
	Favours.make(gov, other, Favours.YOU_OWE, "lobbied")
	gov.player.in_government = false
	var held := other.loyalty
	Favours.monthly(gov)
	t.equal(other.loyalty, held, "in opposition what you owe costs nothing: the cost pauses")
	t.equal(int(Favours.live(gov, other.id, Favours.YOU_OWE).unpaid_months), 0, "and its clock stops")
	t.equal(Favours.call_in_reason(gov, gw.id), _line("refusals", "opposition"), "a favour kept through opposition cannot be called in there")
	t.truth(not Favours.live(gov, gw.id, Favours.OWED_TO_YOU).is_empty(), "but it is kept")
	gov.player.in_government = true
	t.equal(Favours.call_in_reason(gov, gw.id), "", "back in office it can be used again")
	Favours.monthly(gov)
	t.near(held - other.loyalty, Favours.UNPAID_COST, EPS, "and the cost resumes")


func _test_lobbying_is_owed_for(t) -> void:
	var plain := _state()
	_propose(plain)
	LawActions.vote(plain)
	t.equal(plain.domestic.favours.filter(func(r: Dictionary) -> bool: return String(r.direction) == Favours.YOU_OWE).size(), 0,
		"a vote with no lobbying leaves you owing no one")
	var state := _state()
	_propose(state)
	var lobbied: Array[Faction] = []
	for f in state.country.factions:
		if f.seats > 0 and f.wings.size() >= 2 and LawActions.lobby(state, f.id).get("ok", false):
			lobbied.append(f)
	var leans := _leans(state)
	var expected: Array = []
	var dominant := {}
	for f in lobbied:
		dominant[f.dominant_wing().id] = true
		if float(leans[f.dominant_wing().id]) >= 0.0:
			expected.append(f.dominant_wing().id)
	expected.sort()
	t.truth(not expected.is_empty(), "sanity: a lobbied party's dominant bloc leans for the bill")
	var older := ""
	for id in _split_wings(state):
		if not dominant.has(id):
			older = id
			break
	Favours.make(state, _wing(state, older), Favours.YOU_OWE, "asked")
	var result := LawActions.vote(state)
	var owed: Array = []
	for r in state.domestic.favours:
		if int(r.spent_turn) < 0 and String(r.direction) == Favours.YOU_OWE and String(r.reason) == "lobbied":
			owed.append(String(r.wing_id))
	owed.sort()
	t.equal(owed, expected, "each lobbied party whose dominant bloc voted for the bill is now owed")
	var repaid := Favours.live(state, older, Favours.YOU_OWE).is_empty()
	t.equal(repaid, bool(result.get("passed", false)) and float(leans[older]) >= 0.0,
		"an older debt is repaid exactly when a bill its bloc leaned for passes (passed %s, lean %.2f)" % [result.get("passed", false), float(leans[older])])


static func _appointment(use_favour: bool) -> Dictionary:
	var state := _state()
	for portfolio in CabinetActions.CORE_PORTFOLIOS:
		var old := CabinetActions._minister_for(state, portfolio)
		if old == null:
			continue
		var party: Faction = Elections._faction(state, old.faction_id)
		if party == null or party.wings.is_empty() or not CabinetActions.issue_shortlist(state, portfolio).get("ok", false):
			continue
		for c in state.cabinet_shortlists.get(portfolio, []):
			var incoming: Faction = Elections._faction(state, (c as Minister).faction_id)
			if incoming == null or incoming.id == party.id or incoming.wings.is_empty():
				continue
			var wing: Faction.Wing = party.wings[0]
			var debtor: Faction.Wing = incoming.wings[0]
			if use_favour:
				Favours.make(state, wing, Favours.OWED_TO_YOU, "promise_kept")
			else:
				Favours.make(state, debtor, Favours.YOU_OWE, "lobbied")
			var before := party.loyalty
			var res := CabinetActions.appoint(state, portfolio, (c as Minister).id, wing.id if use_favour else "")
			return {"ok": res.get("ok", false), "fall": before - party.loyalty,
				"spent": Favours.live(state, wing.id, Favours.OWED_TO_YOU).is_empty(),
				"repaid": Favours.live(state, debtor.id, Favours.YOU_OWE).is_empty()}
	return {"ok": false}


func _test_called_in_on_an_appointment(t) -> void:
	var plain := _appointment(false)
	var called := _appointment(true)
	t.truth(plain["ok"] and called["ok"], "sanity: a minister of one party replaced by another, both ways")
	t.truth(float(plain.get("fall", 0.0)) > 0.0, "without a favour the outgoing party resents the change")
	t.near(float(called.get("fall", 1.0)), 0.0, EPS, "with its bloc's favour called in, it takes it without the cost")
	t.truth(bool(called.get("spent", false)), "the favour is spent on appointment")
	t.truth(bool(plain.get("repaid", false)), "and appointing a minister of a bloc's party repays what you owe it")


func _test_the_election(t) -> void:
	var state := _state()
	var ids := _split_wings(state)
	var owed := Favours.make(state, _wing(state, ids[0]), Favours.OWED_TO_YOU, "promise_kept")
	Favours.make(state, _wing(state, ids[1]), Favours.YOU_OWE, "lobbied")
	Elections.hold(state, false)
	t.truth(Favours.live(state, ids[0], Favours.OWED_TO_YOU).is_empty(), "a favour still uncalled at the end of the term is dropped")
	t.equal(String(_record(state, owed).get("verdict", "")), "abandoned", "its record settles abandoned at the election")
	t.truth(not Favours.live(state, ids[1], Favours.YOU_OWE).is_empty(), "what you owe outlives the election")
	# A broken favour record moves no regional support at the election.
	var a := _state()
	var b := _state()
	var row := Favours.make(b, _wing(b, ids[1]), Favours.YOU_OWE, "lobbied")
	Favours._close(b, row, "broken")
	t.equal(String(_record(b, row).get("verdict", "")), "broken", "sanity: a broken favour on the record")
	var ra := Elections.hold(a, false)
	var rb := Elections.hold(b, false)
	t.equal(rb.regional_vote_share, ra.regional_vote_share, "the broken favour moves no regional support")
	var same := true
	for id in a.regions:
		same = same and (a.regions[id] as RegionState).party_support == (b.regions[id] as RegionState).party_support
	t.truth(same, "and no region's party support")


func _test_desk_and_memory(t) -> void:
	var state := _state()
	var w := _wing(state, _split_wings(state)[0])
	var none := Favours.desk(state, w.id)
	t.truth(none["owed_to_you"] == null and none["you_owe"] == null, "a bloc with no favours shows none")
	Favours.make(state, w, Favours.OWED_TO_YOU, "promise_kept")
	t.equal(String(CauseLedger.memory(state, w)[0]["kind"]), "gave", "the bloc leader remembers the favour done")
	var desk := Favours.desk(state, w.id)
	var item: Dictionary = desk["owed_to_you"]
	t.equal(item["reason"], _line("reasons", "promise_kept"), "the desk says what it was for")
	t.truth(bool(item["can_call_in"]) and String(item["reason_if_not"]) == "" and String(item["since"]) != "", "and that it can be called in")
	Favours.make(state, w, Favours.YOU_OWE, "lobbied")
	t.equal(String(CauseLedger.memory(state, w)[0]["kind"]), "promised", "and the favour you owe")
	desk = Favours.desk(state, w.id)
	t.truth(desk["you_owe"] != null and int(desk["you_owe"]["months_left"]) == Favours.UNPAID_MONTHS, "the desk shows what you owe")
	t.truth(not bool(desk["owed_to_you"]["can_call_in"]) and String(desk["owed_to_you"]["reason_if_not"]) == _line("refusals", "you_owe"),
		"while you owe them, theirs cannot be called in")
	var rows: Array = DomesticPoliticsModel.build(state)["counterparts"]
	var row: Array = rows.filter(func(r: Dictionary) -> bool: return String(r["wing_id"]) == w.id)
	t.truth(row.size() == 1 and row[0]["favours"] == desk, "the Politics desk's bloc row carries it")
	t.truth(rows.filter(func(r: Dictionary) -> bool: return String(r["wing_id"]) == "").all(func(r: Dictionary) -> bool: return not r.has("favours")),
		"a party row does not")


## Favours as plain lines (a save reads numbers back as floats).
static func _summary(rows: Array) -> Array:
	return rows.map(func(r: Dictionary) -> String: return "%d|%s|%s|%s|%d|%d|%d|%s|%s|%d" % [int(r.id), r.wing_id, r.direction,
		r.reason, int(r.opened_turn), int(r.trail_id), int(r.spent_turn), r.bill_id, r.called_on, int(r.unpaid_months)])


func _test_save_and_load(t) -> void:
	var state := _state()
	var ids := _split_wings(state)
	Favours.make(state, _wing(state, ids[0]), Favours.OWED_TO_YOU, "promise_kept")
	Favours.make(state, _wing(state, ids[1]), Favours.YOU_OWE, "lobbied")
	var saved := SaveStore.save_slot(SLOT, state)
	var loaded := SaveStore.load_slot(SLOT)
	t.truth(saved.get("ok", false) and loaded.get("ok", false), "sanity: save and load")
	if loaded.get("ok", false):
		t.equal(_summary((loaded["state"] as GameState).domestic.favours), _summary(state.domestic.favours), "the favours survive save and load")
		t.equal(_summary(state.domestic.favours).size(), 2, "both of them")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists("user://saves/%s.json%s" % [SLOT, suffix]):
			DirAccess.remove_absolute("user://saves/%s.json%s" % [SLOT, suffix])
	var old := state.domestic.to_dict()
	old.erase("favours")
	t.equal(DomesticPoliticsState.from_dict(old).favours.size(), 0, "an old save loads with no favours")
	t.equal(_summary(DomesticPoliticsState.from_dict(state.domestic.to_dict()).favours), _summary(state.domestic.favours), "a new one with its own")
	old["favours"] = "none"
	t.equal(DomesticPoliticsState.from_dict(old), null, "a malformed list is refused")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_a_kept_promise_called_in_on_a_vote(t)
	_test_asking_for_a_favour(t)
	_test_what_you_owe_costs(t)
	_test_the_limit(t)
	_test_government_only(t)
	_test_lobbying_is_owed_for(t)
	_test_called_in_on_an_appointment(t)
	_test_the_election(t)
	_test_desk_and_memory(t)
	_test_save_and_load(t)
	quit(t.finish())
