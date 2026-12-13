extends SceneTree

## L9 / S22: verdicts that bite. The trail's settled verdicts on laws and
## programmes move local support at the election; withdrawing a bill costs the
## blocs that backed it.

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const R := "zavost"
const EPS := 1e-6


func _initialize() -> void:
	var t := T.new()
	_kept_and_broken(t)
	_executive_order_counts_half(t)
	_the_cap(t)
	_only_laws_and_programmes(t)
	_programme_felt_in_its_region(t)
	_older_verdicts_are_spent(t)
	_no_records_leave_the_tally_alone(t)
	_in_opposition(t)
	_preview_and_press(t)
	_withdrawal(t)
	quit(t.finish())


## A hand-made settled record, delivered by `reach`, settled this term.
static func _settled(s: GameState, kind: String, source_id: String, verdict: String, reach: Dictionary) -> Dictionary:
	var claim := {"start_turn": 0, "review_turn": 0, "region_id": R}
	var row := Trail.open_record(s, kind, source_id, source_id.capitalize(), claim, {}, {})
	row["reading"]["by_region"] = reach.duplicate()
	Trail.settle(s, row, verdict, "")
	row["settled_turn"] = s.last_election_turn + 1
	return row


## Each region's normalised share for `party`.
static func _shares(s: GameState, party: String) -> Dictionary:
	var out := {}
	for id in s.regions:
		out[id] = float(RegionsSim._normalise_support((s.regions[id] as RegionState).party_support).get(party, 0.0))
	return out


static func _moved(before: Dictionary, after: Dictionary) -> Array:
	var out: Array = []
	for id in before:
		if absf(float(after[id]) - float(before[id])) > EPS:
			out.append(id)
	return out


static func _react(s: GameState, party: String) -> Array:
	var before := _shares(s, party)
	VerdictReactor.react(s)
	var after := _shares(s, party)
	return [before, after]


func _kept_and_broken(t) -> void:
	var kept: GameState = Fixtures._state()
	var p := kept.player.faction_id
	_settled(kept, "law", "minimum_wage_act", "kept", {R: 1.0})
	var k := _react(kept, p)
	t.near(float(k[1][R]) - float(k[0][R]), VerdictReactor.VERDICT_WEIGHT * float(VerdictReactor.SIGNS["kept"]), EPS,
		"a kept law delivered wholly to Zavost raises Zavost by VERDICT_WEIGHT")
	t.equal(_moved(k[0], k[1]), [R], "and no other region moves")
	var total := 0.0
	for id in kept.regions[R].party_support:
		total += float(kept.regions[R].party_support[id])
	t.near(total, 1.0, EPS, "the other parties are rescaled so the shares still sum to one")

	var broken: GameState = Fixtures._state()
	_settled(broken, "law", "minimum_wage_act", "broken", {R: 1.0})
	var b := _react(broken, p)
	t.near(float(b[1][R]) - float(b[0][R]), VerdictReactor.VERDICT_WEIGHT * float(VerdictReactor.SIGNS["broken"]), EPS,
		"the same law broken lowers Zavost by VERDICT_WEIGHT")
	t.truth(float(b[1][R]) < float(b[0][R]) and float(k[1][R]) > float(k[0][R]), "kept rises and broken falls")

	var partly: GameState = Fixtures._state()
	_settled(partly, "law", "minimum_wage_act", "partly_kept", {R: 1.0})
	var pk := _react(partly, p)
	t.near(float(pk[1][R]) - float(pk[0][R]), VerdictReactor.VERDICT_WEIGHT * float(VerdictReactor.SIGNS["partly_kept"]), EPS,
		"a partly kept law counts at its partial sign")

	var split: GameState = Fixtures._state()
	var other := ""
	for id in split.regions:
		if String(id) != R:
			other = String(id)
			break
	_settled(split, "law", "minimum_wage_act", "kept", {R: 3.0, other: 1.0})
	var sp := _react(split, p)
	t.near(float(sp[1][R]) - float(sp[0][R]), VerdictReactor.VERDICT_WEIGHT * 0.75, EPS, "reach is normalised: three quarters in Zavost")
	t.near(float(sp[1][other]) - float(sp[0][other]), VerdictReactor.VERDICT_WEIGHT * 0.25, EPS, "and a quarter where the rest went")


func _executive_order_counts_half(t) -> void:
	t.equal(VerdictReactor.size_of("law", "emergency_price_controls"), VerdictReactor.EXECUTIVE_SIZE, "an executive order counts at EXECUTIVE_SIZE")
	t.equal(VerdictReactor.size_of("law", "minimum_wage_act"), VerdictReactor.FULL_SIZE, "a statutory law counts whole")
	var s: GameState = Fixtures._state()
	_settled(s, "law", "emergency_price_controls", "kept", {R: 1.0})
	var m := _react(s, s.player.faction_id)
	t.near(float(m[1][R]) - float(m[0][R]), VerdictReactor.VERDICT_WEIGHT * VerdictReactor.EXECUTIVE_SIZE, EPS,
		"so a kept order moves Zavost by half the weight")


func _the_cap(t) -> void:
	var ten: GameState = Fixtures._state()
	for i in range(10):
		_settled(ten, "law", "law_%d" % i, "broken", {R: 1.0})
	var m := _react(ten, ten.player.faction_id)
	t.near(float(m[1][R]) - float(m[0][R]), -VerdictReactor.REGION_CAP, EPS, "ten broken records in one region fall only by REGION_CAP")
	var two: GameState = Fixtures._state()
	for i in range(2):
		_settled(two, "law", "law_%d" % i, "broken", {R: 1.0})
	var m2 := _react(two, two.player.faction_id)
	t.near(float(m2[1][R]) - float(m2[0][R]), -2.0 * VerdictReactor.VERDICT_WEIGHT, EPS, "while two, under the cap, add up in full")


## Review revision 2: deals, budgets, demands and favours move nothing here.
func _only_laws_and_programmes(t) -> void:
	var s: GameState = Fixtures._state()
	for kind in ["favour", "deal", "budget", "demand"]:
		_settled(s, kind, "other_%s" % kind, "broken", {R: 1.0})
	t.equal(VerdictReactor.records(s), [], "a broken favour, deal, budget or demand is not read")
	var m := _react(s, s.player.faction_id)
	t.equal(_moved(m[0], m[1]), [], "and moves no regional support")
	_settled(s, "law", "minimum_wage_act", "broken", {R: 1.0})
	var m2 := _react(s, s.player.faction_id)
	t.equal(_moved(m2[0], m2[1]), [R], "while a broken law beside them does")


func _programme_felt_in_its_region(t) -> void:
	var s: GameState = Fixtures._state()
	_settled(s, "programme", "jobs:%s" % R, "broken", {R: 0.0})
	var m := _react(s, s.player.faction_id)
	t.near(float(m[1][R]) - float(m[0][R]), -VerdictReactor.VERDICT_WEIGHT, EPS, "a broken programme is felt wholly in its own region")
	t.equal(_moved(m[0], m[1]), [R], "and nowhere else")


func _older_verdicts_are_spent(t) -> void:
	var s: GameState = Fixtures._state()
	var row := _settled(s, "law", "minimum_wage_act", "kept", {R: 1.0})
	row["settled_turn"] = s.last_election_turn
	t.equal(VerdictReactor.records(s), [], "a verdict from before the last election is not read again")
	row["settled_turn"] = s.last_election_turn + 1
	t.equal(VerdictReactor.records(s).size(), 1, "one settled since is")


func _no_records_leave_the_tally_alone(t) -> void:
	var a: GameState = Fixtures._state()
	var b: GameState = Fixtures._state()
	t.equal(VerdictReactor.records(a), [], "a fresh campaign has no settled verdicts")
	VerdictReactor.react(a)
	t.equal(Elections.tally(a), Elections.tally(b), "with no settled records the tally is byte-identical")
	t.equal(a.to_dict(), b.to_dict(), "and the state is untouched")
	_settled(b, "law", "minimum_wage_act", "broken", {R: 1.0})
	var c: GameState = Fixtures._state()
	_settled(c, "law", "minimum_wage_act", "broken", {R: 1.0})
	VerdictReactor.react(b)
	t.truth(Elections.tally(b) != Elections.tally(c), "while one broken record changes the count")


## Review ruling: recorded trail items only. In opposition nothing is recorded
## for the AI government (until L10), so nothing moves; an enacted AI law with
## no trail record is not judged.
func _in_opposition(t) -> void:
	var s: GameState = Fixtures._state("opposition")
	t.truth(not s.player.in_government, "the player is in opposition")
	var law := LawActions.catalog_law("minimum_wage_act")
	law.status = "enacted"
	law.proposed_by = s.ruling_faction_id
	law.enacted_turn = s.turn - TrailLaws.horizon_months(law)
	s.enacted_laws.append(law)
	_settled(s, "law", "minimum_wage_act", "broken", {R: 1.0})
	t.equal(VerdictReactor.records(s), [], "in opposition no recorded item is read")
	var before := s.to_dict()
	VerdictReactor.react(s)
	t.equal(s.to_dict(), before, "and nothing moves, for any party")

	var g: GameState = Fixtures._state()
	_settled(g, "law", "minimum_wage_act", "broken", {R: 1.0})
	t.equal(VerdictReactor.records(g).size(), 1, "while in government the same record is read")
	var m := _react(g, g.player.faction_id)
	t.equal(_moved(m[0], m[1]), [R], "and moves Zavost")


func _preview_and_press(t) -> void:
	var s: GameState = Fixtures._state()
	_settled(s, "law", "minimum_wage_act", "kept", {R: 1.0})
	_settled(s, "law", "land_reform_act", "broken", {R: 0.5, "vashtera": 0.5})
	_settled(s, "law", "emergency_price_controls", "kept", {R: 1.0})
	_settled(s, "law", "small_bill", "partly_kept", {R: 1.0})
	var shown := VerdictReactor.preview(s)
	t.equal(shown.size(), VerdictReactor.SHOWN, "the campaign desk lists the three records felt most")
	t.equal(String(shown[0].title), "Minimum Wage Act", "largest first")
	t.equal(String(shown[0].region), "Zavost", "with the region it was felt in")
	t.equal(shown.map(func(r: Dictionary) -> String: return r.title).has("Small Bill"), false, "and the smallest left off")
	t.equal(DomesticPoliticsModel.build(s)["verdicts_felt"], shown, "on the campaign desk's read model")
	t.equal(VerdictReactor.preview(Fixtures._state()), [], "a term with no verdicts lists nothing")

	Elections.hold(s, false)
	var felt := s.monthly_news.filter(func(n: Dictionary) -> bool: return n.key == "verdict_felt")
	t.equal(felt.size(), 1, "after the result one verdict_felt lead is filed")
	t.equal(felt[0].fields if not felt.is_empty() else {}, {"law": "Minimum Wage Act", "region": "Zavost"}, "naming the largest and its region")
	var quiet: GameState = Fixtures._state()
	Elections.hold(quiet, false)
	t.equal(quiet.monthly_news.filter(func(n: Dictionary) -> bool: return n.key == "verdict_felt").size(), 0, "and none when nothing was settled")


## Section 2: a withdrawn bill costs the blocs that leaned for it.
func _withdrawal(t) -> void:
	var s: GameState = Fixtures._state()
	var party: Faction = null
	for f in s.country.factions:
		if f.seats > 0 and f.wings.size() >= 2:
			party = f
			break
	t.truth(party != null, "a seated party has blocs")
	if party == null:
		return
	var shared := party.effective_ideology()
	for w in party.wings:
		w.ideology = shared
	party.wings[0].policy_biases["minimum_wage_act"] = 1.0
	party.wings[1].policy_biases["minimum_wage_act"] = -1.0
	t.truth(LawActions.propose(s, "minimum_wage_act").get("ok", false), "the bill is tabled")
	var leans := {}
	for row in LawActions.projection(s, s.pending_law)["breakdown"]:
		for w in row["wings"]:
			leans[String(w["wing_id"])] = float(w["lean"])
	var before := {}
	var all_wings: Array = []
	for f in s.country.factions:
		for w in f.wings:
			before[w.id] = w.loyalty
			all_wings.append(w)
	t.truth(float(leans[party.wings[0].id]) >= 0.0 and float(leans[party.wings[1].id]) < 0.0, "one bloc leans for the bill and one against")
	t.truth(LawActions.withdraw(s).get("ok", false), "the bill is withdrawn")
	var bad: Array = []
	for w in all_wings:
		if not leans.has(w.id):
			continue
		var withdrew := CauseLedger.memory(s, w).any(func(m: Dictionary) -> bool: return m.kind == "withdrew" and m.ref == "minimum_wage_act")
		var expected := float(before[w.id]) - LawActions.WITHDRAWAL_LOYALTY_COST if float(leans[w.id]) >= 0.0 else float(before[w.id])
		if absf(w.loyalty - expected) > EPS or withdrew != (float(leans[w.id]) >= 0.0):
			bad.append(w.id)
	t.equal(bad, [], "every bloc that leaned for loses the cost and remembers; every bloc against is untouched")
	t.near(party.wings[0].loyalty, float(before[party.wings[0].id]) - LawActions.WITHDRAWAL_LOYALTY_COST, EPS, "the backing bloc loses WITHDRAWAL_LOYALTY_COST")
	t.near(party.wings[1].loyalty, float(before[party.wings[1].id]), EPS, "the opposing bloc loses nothing")
	t.truth(CauseLedger.memory(s, party.wings[1]).all(func(m: Dictionary) -> bool: return m.kind != "withdrew"), "and records nothing")
	t.equal(CauseLedger.gaps(s), [], "the ledger still explains every figure")
