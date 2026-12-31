class_name OppositionSim
extends RefCounted


const RESPONSE_MONTHS := 1
## The government's bill is voted later in the month it arrives, on a day from
## VOTE_DAY spread by the bill over VOTE_DAY_SPAN days, before the books close.
const VOTE_DAY := 20
const VOTE_DAY_SPAN := 8
## campaign_meta: the report of a vote held on its day, for the month's report.
const VOTE_REPORT_KEY := "government_vote_report"
const OPPOSITION_TITLE := "Opposition Leader"
const FINISHED_PLEDGES := ["adopted", "undercut", "delivered"]
const BILL_CADENCE_MONTHS := 4
const RETRY_MONTHS := 24
const RULING_WHIP := 0.28
const COALITION_WHIP := 0.16

const IDEOLOGY_WEIGHT := 3.0
const LOYALTY_WEIGHT := 5.0
const RELIEF_WEIGHT := 2.0
const INFLATION_ALARM := 0.05
const UNEMPLOYMENT_ALARM := 0.10
const SECURITY_ALARM := 0.45

const SHADOW_EXPERIENCE := 0.001
const SHADOW_CEILING := 0.90
const SUPPORT_FLOOR := 0.01
const SUPPORT_CEILING := 0.85

const DELIVERED_CREDIT := 0.09
const ATTEMPTED_CREDIT := 0.015
const ADOPTION_CREDIT := {"support": 0.035, "amend": 0.035, "oppose": -0.06, "": 0.0}
const BROKEN_COST := -0.10
const BROKEN_SUPPORT_COST := 0.008
## Campaigns on one pledge that still sharpen the platform.
const PLEDGE_CAMPAIGNS_COUNTED := 3.0
const CONSISTENT_SUPPORT := 0.04
const CONSISTENT_AMEND := 0.055
const INCONSISTENT_OPPOSE := -0.07
const RELATED_PLEDGE_DISTANCE := 0.9
const RELATED_PLEDGE_WEIGHT := 0.65

const EDGE_FLOOR := -0.06
const EDGE_CEILING := 0.08
const EMPTY_PLATFORM_EDGE := -0.015

const RETREAT_WINDOW_MONTHS := 3
const BY_ELECTION_EARLIEST_TURN := 6
const NATIONAL_BAR := 0.0
const LOCAL_BAR := -0.08
## The two ways to fight a by-election: the bar your standing must clear, and what a
## win and a loss move, as [your support, the government's support, your credibility].
const BY_ELECTION := {
	"by_election_national_push": {"bar": NATIONAL_BAR, "win": [0.015, -0.010, 0.04], "lose": [-0.006, 0.004, -0.05]},
	"by_election_local_push": {"bar": LOCAL_BAR, "win": [0.006, -0.004, 0.02], "lose": [0.0, 0.0, -0.01]},
}
const STAND_DOWN_CREDIBILITY := -0.01
## Election edge lost for each pledge left undone in office.
const BROKEN_EDGE := 0.02

const EVENT_HANDLERS := ["opposition_claims_retreat", "opposition_offers_alternative",
	"opposition_misses_retreat", "by_election_national_push", "by_election_local_push",
	"by_election_stand_down", "opposition_alternative_holds", "opposition_alternative_revised"]
const EVENT_CONDITIONS := ["government_in_retreat", "by_election_opening"]
## The published alternative survives scrutiny at this credibility (L10 follow-up).
const ALTERNATIVE_BAR := 0.55

## L10 claims: a campaign move out of office stakes a claim on its problem; the
## claim builds with repetition, decays without it, and is worth the problem's
## current strength at the election. All unconfirmed; the S15 probe tunes them.
const CLAIM_STEP := 0.25
const CLAIM_CAP := 1.0
const CLAIM_DECAY := 0.08
const CLAIM_EDGE_SCALE := 0.03
const CLAIMS_SHOWN := 3
## L10 counter: every COUNTER_CADENCE months the government moves on the
## strongest claim and cuts it by COUNTER_CUT.
const COUNTER_CADENCE := 6
const COUNTER_CUT := 0.4
## L10: a courted bloc past ConfidenceSim.DEFECT_THRESHOLD leans this much against government bills.
const COURTED_WHIP := 0.10

## opposition.json holds the wording the player reads for claims, courting, favours
## and the alternative's answers. These English lines stand in, key for key, for any it lacks;
## the {fields} are the ones each call supplies. The per-signal rows ("claims.labels.<signal>",
## "claims.issues.<signal>") fall back to the signal's id.
const WORDS := {
	"claims.counter": "The government acts on {issue}, which blunts your claim to it.",
	"court.reasons.not_governing": "Only blocs of the governing parties can be courted.",
	"court.reasons.cooldown_one": "You courted them recently; again next month.",
	"court.reasons.cooldown_many": "You courted them recently; again in {months} months.",
	"court.messages.heard": "{bloc} listens to your approach.",
	"court.messages.refused": "{bloc} turns you down and closes ranks.",
	"favour.reasons.not_opposition": "That belongs to opposition politics.",
	"favour.reasons.unknown_vote": "Unknown vote.",
	"favour.reasons.owes_nothing": "They owe you no favour.",
	"favour.reasons.already_called": "Their favour is already called in.",
	"favour.reasons.already_against": "They already vote against the government.",
	"favour.reasons.no_bill": "No government bill is before parliament.",
	"favour.messages.called_in": "The favour is called in.",
	"results.holds": "Your costings survive the scrutiny, and the plan looks ready.",
	"results.fails": "The costings do not hold, and the government says so.",
	"results.revised": "You revise the plan quietly before anyone checks the sums.",
}


## One line the player reads: opposition.json's wording at `path` if it has one, else the English
## above (or `fallback`, for the per-signal rows), filled from `fields`.
static func words(path: String, fields := {}, fallback := "") -> String:
	var node: Variant = ContentRepository.load_all().get("catalogs", {}).get("opposition", {})
	for key in path.split("."):
		node = node.get(key, null) if node is Dictionary else null
	var written := String(node) if node is String else ""
	return (written if written != "" else String(WORDS.get(path, fallback))).format(fields)


static func monthly(state: GameState) -> Array[String]:
	var notes: Array[String] = []
	notes.assign(state.campaign_meta.get(VOTE_REPORT_KEY, []))
	state.campaign_meta.erase(VOTE_REPORT_KEY)
	if state.player.in_government:
		return notes
	var opp := state.opposition
	for m in opp.shadow_cabinet:
		m.competence = minf(SHADOW_CEILING, m.competence + SHADOW_EXPERIENCE)
	_decay_claims(state)
	_counter(state, notes)
	if opp.government_bill != null:
		# Its booked day decides it (the "government_vote" beat). One with none, from an
		# older save, divides at the next close as it always did.
		if state.turn - opp.bill_introduced_turn >= RESPONSE_MONTHS and not Agenda.has_kind(state, "government_vote"):
			_bring_to_division(state, notes)
		return notes
	if state.turn < opp.next_bill_turn:
		return notes
	var bill := choose_bill(state)
	if bill != null:
		_introduce(state, bill, notes)
	return notes


static func ruling_party(state: GameState) -> Faction:
	return _faction(state, state.ruling_faction_id)


static func own_party(state: GameState) -> Faction:
	return _faction(state, state.player.faction_id)


const PROGRAMME_SHORTLIST := 3


static func ranked_bills(state: GameState) -> Array:
	var scored: Array = []
	for law in LawActions.catalog_laws():
		if _government_may_bring(state, law) and material_relief(state, law) >= 0.0:
			scored.append([pressure_score(state, law), law.id])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and String(a[1]) < String(b[1])))
	return scored.slice(0, PROGRAMME_SHORTLIST).map(func(row: Array) -> String: return String(row[1]))


static func choose_bill(state: GameState) -> Law:
	var shortlist := ranked_bills(state)
	if shortlist.is_empty():
		return null
	var total := 0
	for i in range(shortlist.size()):
		total += shortlist.size() - i
	var pick := state.rng.next_float() * total
	var chosen: String = shortlist[-1]
	for i in range(shortlist.size()):
		pick -= shortlist.size() - i
		if pick < 0.0:
			chosen = shortlist[i]
			break
	return _catalog_law(chosen)


static func pressure_score(state: GameState, law: Law) -> float:
	var ruling := ruling_party(state)
	if ruling == null or law == null:
		return -INF
	var bill_ideology := Faction.Ideology.new()
	bill_ideology.economic = law.ideology_economic
	bill_ideology.social = law.ideology_social
	var affinity := 1.0 - ruling.effective_ideology().distance_to(bill_ideology) / ParliamentaryVote.MAX_DISTANCE
	var loyalty := float(law.effects.get("faction_loyalty_deltas", {}).get(ruling.id, 0.0))
	return affinity * IDEOLOGY_WEIGHT + loyalty * LOYALTY_WEIGHT + material_relief(state, law) * RELIEF_WEIGHT


static func material_relief(state: GameState, law: Law) -> float:
	var econ := state.country.economy
	var relief := 0.0
	if econ.inflation >= INFLATION_ALARM and _effect(law, "inflation_delta", "inflation") < 0.0:
		relief += 1.0
	if econ.unemployment >= UNEMPLOYMENT_ALARM \
			and (_effect(law, "unemployment_delta", "unemployment") < 0.0 or _effect(law, "gdp_growth_delta", "gdp_growth") > 0.0):
		relief += 0.75
	if econ.budget.is_deficit() \
			and (_effect(law, "budget_revenue_delta", "budget_revenue") > 0.0 or _effect(law, "budget_expenditure_delta", "budget_expenditure") < 0.0):
		relief += 0.75
	if state.civil_war_risk >= SECURITY_ALARM and law.portfolio == "Defense":
		relief += 1.0
	if econ.inflation >= INFLATION_ALARM and _effect(law, "inflation_delta", "inflation") > 0.0:
		relief -= 1.0
	if econ.unemployment >= UNEMPLOYMENT_ALARM and _effect(law, "unemployment_delta", "unemployment") > 0.0:
		relief -= 0.75
	if econ.budget.is_deficit() and (_effect(law, "budget_expenditure_delta", "budget_expenditure") > 0.0 \
			and _effect(law, "budget_revenue_delta", "budget_revenue") <= 0.0):
		relief -= 0.75
	return relief


static func take_office(state: GameState, preserve_coalition: bool = false) -> Array[String]:
	var notes := _lapse_government_bill(state)
	var opp := state.opposition
	if not preserve_coalition:
		GameFactory.configure_government(state, state.player.faction_id, [])
	state.player.in_government = true
	state.ruling_faction_id = state.player.faction_id
	state.player.title = _government_title(state)
	notes.append_array(Elections.staff_cabinet(state, opp.shadow_cabinet))
	opp.shadow_cabinet.clear()
	_carry_unfinished_pledges(state)
	opp.mandate_start_turn = state.turn
	opp.claims.clear()
	opp.courted.clear()
	EventsSim.retire_off_side(state)
	return notes


static func leave_office(state: GameState) -> void:
	var opp := state.opposition
	if state.pending_law != null:
		state.pending_law.status = "lapsed"
		state.law_history.append(Law.from_dict(state.pending_law.to_dict()))
		state.pending_law = null
		LawActions._clear_beats(state)
	state.player.in_government = false
	SecuritySim.end_with_government(state)
	InitiativeSim.lapse_all(state)
	state.player.title = OPPOSITION_TITLE
	Elections.staff_cabinet(state, [] as Array[Minister])
	_carry_unfinished_pledges(state)
	opp.mandate_start_turn = -1
	_clear_government_bill(state)
	opp.next_bill_turn = state.turn + OppositionState.FIRST_GOVERNMENT_BILL_TURN
	EventsSim.retire_off_side(state)


static func renew_mandate(state: GameState) -> void:
	_carry_unfinished_pledges(state)
	state.opposition.mandate_start_turn = state.turn


static func hand_over(state: GameState) -> void:
	_lapse_government_bill(state)
	# The blocs you courted were the last government's: courtships and called-in favours end with it.
	state.opposition.courted.clear()
	SecuritySim.end_with_government(state)
	Elections.staff_cabinet(state, [] as Array[Minister])
	state.opposition.next_bill_turn = state.turn + OppositionState.FIRST_GOVERNMENT_BILL_TURN


static func _lapse_government_bill(state: GameState) -> Array[String]:
	var notes: Array[String] = []
	var opp := state.opposition
	if opp.government_bill != null:
		opp.government_bill.status = "lapsed"
		state.law_history.append(Law.from_dict(opp.government_bill.to_dict()))
		notes.append("\"%s\" lapses with the outgoing government." % opp.government_bill.name)
	_clear_government_bill(state)
	return notes


## The government bill leaves parliament, its booked vote day with it.
static func _clear_government_bill(state: GameState) -> void:
	state.opposition.government_bill = null
	state.opposition.response = ""
	Agenda.cancel(state, "government_vote")
	state.campaign_meta.erase(DivisionSim.MOVES_KEY)


static func _carry_unfinished_pledges(state: GameState) -> void:
	var opp := state.opposition
	opp.pledges = opp.pledges.filter(func(p: Dictionary) -> bool: return not (String(p["status"]) in FINISHED_PLEDGES))
	for p in opp.pledges:
		p["status"] = "pledged"


static func judge_mandate(state: GameState) -> Dictionary:
	var opp := state.opposition
	var verdict := {"delivered": 0, "broken": 0}
	if not state.player.in_government or opp.mandate_start_turn < 0:
		return verdict
	for p in opp.pledges:
		if String(p["status"]) in ["delivered", "adopted"]:
			verdict["delivered"] += 1
		else:
			p["status"] = "broken"
			verdict["broken"] += 1
	shift_credibility(state, BROKEN_COST * verdict["broken"])
	var own := own_party(state)
	if own != null:
		CauseLedger.shift(state, own, "support", -BROKEN_SUPPORT_COST * verdict["broken"], CauseLedger.cause("broke", "pledges_broken"),
			SUPPORT_FLOOR, SUPPORT_CEILING)
	return verdict


static func electoral_edge(state: GameState) -> float:
	var opp := state.opposition
	var credibility_edge := (opp.credibility - 0.5) * 0.09
	if state.player.in_government:
		if opp.mandate_start_turn < 0:
			return 0.0
		var kept := 0
		var broken := 0
		for p in opp.pledges:
			if String(p["status"]) in ["delivered", "adopted"]:
				kept += 1
			else:
				broken += 1
		return clampf(credibility_edge + kept * 0.015 - broken * BROKEN_EDGE, EDGE_FLOOR, EDGE_CEILING)
	if opp.pledges.is_empty():
		return clampf(EMPTY_PLATFORM_EDGE + claim_edge(state), EDGE_FLOOR, EDGE_CEILING)
	var coverage := 0.0
	var staffed := 0.0
	for p in opp.pledges:
		coverage += minf(PLEDGE_CAMPAIGNS_COUNTED, float(p["campaigns"])) / PLEDGE_CAMPAIGNS_COUNTED
		if opp.shadow_for(OppositionActions.pledge_portfolio(String(p["bill_id"]))) != null:
			staffed += 1.0
	var n := float(opp.pledges.size())
	return clampf(credibility_edge + coverage / n * 0.035 + staffed / n * 0.015 + claim_edge(state), EDGE_FLOOR, EDGE_CEILING)


## ---- L10: claims, the government's counter, courted blocs ----

## A campaign move out of office: its problem's claim grows by CLAIM_STEP, to CLAIM_CAP.
static func note_claim(state: GameState, signal_id: String) -> void:
	if state.player.in_government or signal_id == "":
		return
	var row: Dictionary = state.opposition.claims.get(signal_id, {"weight": 0.0})
	state.opposition.claims[signal_id] = {"weight": minf(CLAIM_CAP, float(row["weight"]) + CLAIM_STEP), "last_turn": state.turn}


static func _decay_claims(state: GameState) -> void:
	var claims := state.opposition.claims
	for id in claims.keys():
		_cut_claim(state, String(id), CLAIM_DECAY)


static func _cut_claim(state: GameState, signal_id: String, amount: float) -> void:
	var claims := state.opposition.claims
	var weight := float(claims[signal_id]["weight"]) - amount
	if weight <= 0.0:
		claims.erase(signal_id)
	else:
		claims[signal_id]["weight"] = weight


## Each claim's weight times its problem's strength now: a claim on a problem that eases is worth less.
static func claim_edge(state: GameState) -> float:
	if state.opposition.claims.is_empty():
		return 0.0
	var signals := MonthlyMoves.all_signals(state)
	var edge := 0.0
	for id in state.opposition.claims:
		edge += float(state.opposition.claims[id]["weight"]) * clampf(float(signals.get(id, 0.0)), 0.0, 1.0) * CLAIM_EDGE_SCALE
	return edge


## The heaviest claim, ties to the lower signal id; "" with none.
static func strongest_claim(state: GameState) -> String:
	var best := ""
	for id in state.opposition.claims:
		var w := float(state.opposition.claims[id]["weight"])
		if best == "" or w > float(state.opposition.claims[best]["weight"]) \
				or (w == float(state.opposition.claims[best]["weight"]) and String(id) < best):
			best = String(id)
	return best


## Claims as the opposition desk and the shadow programme show them, heaviest first.
static func claim_rows(state: GameState) -> Array:
	var signals := MonthlyMoves.all_signals(state)
	var rows: Array = []
	for id in state.opposition.claims:
		rows.append({"signal": String(id), "label": claim_label(String(id)),
			"weight": float(state.opposition.claims[id]["weight"]), "salience": clampf(float(signals.get(id, 0.0)), 0.0, 1.0)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["weight"] > b["weight"] or (a["weight"] == b["weight"] and String(a["signal"]) < String(b["signal"])))
	return rows.slice(0, CLAIMS_SHOWN)


## The claim's row label on the opposition desk.
static func claim_label(signal_id: String) -> String:
	return words("claims.labels." + signal_id, {}, "Your issue: %s" % claim_issue(signal_id))


## The claim's issue as a short phrase that follows "moves on".
static func claim_issue(signal_id: String) -> String:
	return words("claims.issues." + signal_id, {}, signal_id.replace("_", " "))


## Every COUNTER_CADENCE months the government answers the strongest claim.
static func _counter(state: GameState, notes: Array[String]) -> void:
	if state.turn <= 0 or state.turn % COUNTER_CADENCE != 0:
		return
	var id := strongest_claim(state)
	if id == "":
		return
	_cut_claim(state, id, COUNTER_CUT)
	notes.append(words("claims.counter", {"issue": claim_issue(id)}))


## A bloc counts as courted once it has listened: its row then holds a favour. A
## bloc that turned the player down has a row too, with none.
static func _listened(state: GameState, wing_id: String) -> bool:
	return String(state.opposition.courted.get(wing_id, {}).get("favour", "")) != ""


## A courted bloc of a governing party votes against the government: past the
## defection mark, or on the one vote its favour was called in for.
static func courted_votes_against(state: GameState, wing: Faction.Wing, on := "") -> bool:
	if state.player.in_government or not _listened(state, wing.id):
		return false
	var row: Dictionary = state.opposition.courted[wing.id]
	return wing.loyalty <= ConfidenceSim.DEFECT_THRESHOLD or (on != "" and String(row.get("called_on", "")) == on)


## Motion leans for a government bill: courted blocs past the mark lean
## COURTED_WHIP against, and a favour called in on the bill a full favour's worth.
static func courted_leans(state: GameState, bill_id: String) -> Dictionary:
	var out := {}
	if state.player.in_government or state.opposition.courted.is_empty():
		return out
	for f in state.country.factions:
		for w in f.wings:
			if not _listened(state, w.id):
				continue
			var lean := 0.0
			if w.loyalty <= ConfidenceSim.DEFECT_THRESHOLD:
				lean -= COURTED_WHIP
			if bill_id != "" and String(state.opposition.courted[w.id].get("called_on", "")) == bill_id:
				lean -= Favours.FAVOUR_LEAN
			if lean != 0.0:
				out[w.id] = lean
	return out


## The vote a courted favour was called in for has been held: it is spent.
static func spend_courted_favours(state: GameState, on: String) -> void:
	for id in state.opposition.courted:
		var row: Dictionary = state.opposition.courted[id]
		if on != "" and String(row.get("called_on", "")) == on:
			row["favour"] = "spent"
			row["called_on"] = ""


## The shadow programme (L5) beside the government's: your claims, the bills the government is weighing
## and the laws passed, each {id, name} so a screen can draw them. A law your party proposed is not the
## government's programme, even once they have strengthened it (a step keeps the original proposed_by).
static func shadow_programme(state: GameState) -> Dictionary:
	var weighing := ranked_bills(state).map(func(id: String) -> Dictionary: return {"id": id, "name": LawActions.catalog_law(id).name})
	var theirs := state.enacted_laws.filter(func(law: Law) -> bool: return law.proposed_by != state.player.faction_id)
	var passed := theirs.map(func(law: Law) -> Dictionary: return {"id": law.id, "name": law.name})
	return {"claims": claim_rows(state), "government_shortlist": weighing, "government_laws": passed}


static func shift_credibility(state: GameState, amount: float) -> void:
	state.opposition.credibility = clampf(state.opposition.credibility + amount, 0.0, 1.0)


static func shift_support(state: GameState, own_delta: float, ruling_delta: float,
		why: Dictionary = CauseLedger.cause("event", "situation_choice")) -> void:
	var own := own_party(state)
	var ruling := ruling_party(state)
	if own != null:
		CauseLedger.shift(state, own, "support", own_delta, why, SUPPORT_FLOOR, SUPPORT_CEILING)
	if ruling != null and ruling != own:
		CauseLedger.shift(state, ruling, "support", ruling_delta, why, SUPPORT_FLOOR, SUPPORT_CEILING)


static func note_response(state: GameState, law: Law, response: String) -> void:
	var strength := 0.0
	for p in state.opposition.pledges:
		var promised := _catalog_law(String(p["bill_id"]))
		if promised == null:
			continue
		if promised.id == law.id:
			strength = 1.0
			break
		if OppositionActions.pledge_portfolio(promised.id) == OppositionActions.pledge_portfolio(law.id):
			var distance := Vector2(promised.ideology_economic - law.ideology_economic,
				promised.ideology_social - law.ideology_social).length()
			strength = maxf(strength, maxf(0.0, 1.0 - distance / RELATED_PLEDGE_DISTANCE) * RELATED_PLEDGE_WEIGHT)
	if strength <= 0.0:
		return
	match response:
		"support":
			shift_credibility(state, CONSISTENT_SUPPORT * strength)
		"amend":
			shift_credibility(state, CONSISTENT_AMEND * strength)
		"oppose":
			shift_credibility(state, INCONSISTENT_OPPOSE * strength)


static func note_bill_result(state: GameState, law: Law, passed: bool) -> void:
	var p := state.opposition.pledge_for(law.id)
	if p.is_empty():
		return
	if law.proposed_by == state.player.faction_id:
		p["status"] = "delivered" if passed else "attempted"
		shift_credibility(state, DELIVERED_CREDIT if passed else ATTEMPTED_CREDIT)
	elif passed:
		var response := state.opposition.response
		p["status"] = "undercut" if response == "oppose" else "adopted"
		shift_credibility(state, ADOPTION_CREDIT.get(response, 0.0))


static func condition_met(state: GameState, rule_id: String) -> bool:
	match rule_id:
		"government_in_retreat":
			return not state.player.in_government \
				and state.turn - state.opposition.last_government_defeat_turn <= RETREAT_WINDOW_MONTHS
		"by_election_opening":
			var own := own_party(state)
			return not state.player.in_government and own != null and own.seats > 0 \
				and state.turn >= BY_ELECTION_EARLIEST_TURN
	return false


static func by_election_standing(state: GameState) -> float:
	var own := own_party(state)
	var ruling := ruling_party(state)
	if own == null or ruling == null:
		return -INF
	return own.support - ruling.support + (state.opposition.credibility - 0.5) * 0.3 \
		+ (0.5 - state.stability_value) * 0.3


static func run_event(state: GameState, handler_id: String) -> String:
	match handler_id:
		"opposition_claims_retreat":
			shift_support(state, 0.010, -0.006)
			return "Your party takes credit for the government's retreat and gains a little in the polls."
		"opposition_offers_alternative":
			shift_credibility(state, 0.05)
			shift_support(state, 0.004, -0.002)
			return "Your alternative plan gets noticed, and voters see you as ready to govern."
		"opposition_misses_retreat":
			shift_support(state, 0.0, 0.004)
			return "The government recovers before voters notice its retreat."
		"by_election_national_push":
			if _fight_by_election(state, handler_id):
				return "The by-election becomes a verdict on the government, and you win it."
			return "You made the by-election a referendum and lost it."
		"by_election_local_push":
			if _fight_by_election(state, handler_id):
				return "A disciplined local campaign takes the seat."
			return "The local campaign loses, but the party keeps the organisation it built."
		"by_election_stand_down":
			shift_credibility(state, STAND_DOWN_CREDIBILITY)
			return "The government holds the seat almost unopposed."
		"opposition_alternative_holds":
			if state.opposition.credibility >= ALTERNATIVE_BAR:
				shift_credibility(state, 0.04)
				shift_support(state, 0.006, -0.004)
				return words("results.holds")
			shift_credibility(state, -0.05)
			shift_support(state, -0.004, 0.003)
			return words("results.fails")
		"opposition_alternative_revised":
			shift_credibility(state, -0.01)
			return words("results.revised")
	return ""


static func _fight_by_election(state: GameState, handler_id: String) -> bool:
	var fight: Dictionary = BY_ELECTION[handler_id]
	var won := by_election_standing(state) > float(fight["bar"])
	var moves: Array = fight["win" if won else "lose"]
	if won:
		_take_seat(state)
	if moves[0] != 0.0 or moves[1] != 0.0:
		shift_support(state, moves[0], moves[1])
	shift_credibility(state, moves[2])
	return won


## Hover rows for a by-election answer: whether today's standing wins it, and what a
## win or a loss moves.
static func by_election_preview(state: GameState, handler_id: String) -> Array:
	if handler_id == "by_election_stand_down":
		return [{"text": "Credibility %+.1f pts" % (STAND_DOWN_CREDIBILITY * 100.0), "tone": -1}]
	if not BY_ELECTION.has(handler_id):
		return []
	var fight: Dictionary = BY_ELECTION[handler_id]
	var would := by_election_standing(state) > float(fight["bar"])
	return [{"text": "On today's standing you would %s it" % ("win" if would else "lose"), "tone": 1 if would else -1},
		_by_election_row("Win: a seat", fight["win"], 1), _by_election_row("Lose", fight["lose"], -1)]


static func _by_election_row(head: String, moves: Array, tone: int) -> Dictionary:
	var parts: PackedStringArray = []
	if moves[0] != 0.0:
		parts.append("your support %+.1f pts" % (moves[0] * 100.0))
	if moves[1] != 0.0:
		parts.append("government support %+.1f pts" % (moves[1] * 100.0))
	parts.append("credibility %+.0f pts" % (moves[2] * 100.0))
	return {"text": "%s, %s" % [head, ", ".join(parts)], "tone": tone}


static func _take_seat(state: GameState) -> void:
	var own := own_party(state)
	var ruling := ruling_party(state)
	if own != null and ruling != null and ruling.seats > 0:
		ruling.seats -= 1
		own.seats += 1


static func _introduce(state: GameState, law: Law, notes: Array[String]) -> void:
	var ruling := ruling_party(state)
	if ruling == null:
		return
	law.status = "proposed"
	law.proposed_by = ruling.id
	law.proposed_turn = state.turn
	for f in state.country.factions:
		if f.in_coalition:
			law.lobbying_bonus[f.id] = COALITION_WHIP
	law.lobbying_bonus[ruling.id] = RULING_WHIP
	state.opposition.government_bill = law
	state.opposition.bill_introduced_turn = state.turn
	state.opposition.response = ""
	var day := maxi(state.day_index + 1, Agenda.day_of_month(state, VOTE_DAY + absi(hash(law.id)) % VOTE_DAY_SPAN))
	Agenda.schedule(state, day, "government_vote", {"bill_id": law.id, "label": "Vote on %s" % law.name})
	var line := "Government bill: %s introduces \"%s\". The opposition can support, oppose or amend it before the vote on %s." % [ruling.name, law.name, Agenda.date_text(state, day)]
	Voice.record(state, "government_bill", {"bill": law.name, "party": ruling.name}, line)
	notes.append(line)


## The booked vote day: decided, noted that day and kept for the month's report.
static func divide_today(state: GameState) -> Dictionary:
	var notes: Array[String] = []
	var result := _bring_to_division(state, notes)
	for line in notes:
		Agenda.note(state, line)
	state.campaign_meta[VOTE_REPORT_KEY] = notes
	return result


## The government's bill is voted: its report goes into `notes`, its result comes back.
static func _bring_to_division(state: GameState, notes: Array[String]) -> Dictionary:
	var opp := state.opposition
	var law := LawActions.canonical(opp.government_bill)
	if law == null:
		_clear_government_bill(state)
		return {}
	if opp.response == "amend":
		OppositionActions.apply_amendment(state, law)
	var result := LawActions.resolve(state, law)
	var passed := bool(result["passed"])
	spend_courted_favours(state, law.id)
	note_bill_result(state, law, passed)
	# Both count from the close the bill used to be voted at, so bills come as often
	# and a defeated government stays in retreat as long as before.
	var closed := maxi(state.turn, opp.bill_introduced_turn + RESPONSE_MONTHS)
	if not passed:
		opp.last_government_defeat_turn = closed
	notes.append(Voice.say(state, "vote_passed" if passed else "vote_failed", {"bill": law.name,
		"vfor": law.votes_for, "vagainst": law.votes_against, "threshold": result["threshold"]}))
	var rebels := BlocLeaders.rebellion_line(state, law, result["rebellions"])
	if rebels != "":
		notes.append(rebels)
	_clear_government_bill(state)
	opp.next_bill_turn = closed + BILL_CADENCE_MONTHS
	return {"ok": true, "passed": passed, "votes_for": law.votes_for, "votes_against": law.votes_against}


static func _government_may_bring(state: GameState, law: Law) -> bool:
	if law.tier == "executive_order":
		return false
	for enacted in state.enacted_laws:
		if enacted.id == law.id:
			return false
	for past in state.law_history:
		if past.id == law.id and past.proposed_by != state.player.faction_id \
				and state.turn - past.proposed_turn < RETRY_MONTHS:
			return false
	return true


# Delivery channels that move a headline figure indirectly, signed by direction.
# Central-bank autonomy replaced a flat inflation cut with a delivered channel.
const INDIRECT_EFFECTS := {"central_bank_autonomy": {"inflation": -1.0}}


static func _effect(law: Law, delta_key: String, modifier_target: String) -> float:
	var total := float(law.effects.get(delta_key, 0.0))
	for m in law.effects.get("modifiers", []):
		if not m is Dictionary:
			continue
		var target := String(m.get("target", ""))
		var magnitude := float(m.get("magnitude", 0.0))
		if target == modifier_target:
			total += magnitude
		total += magnitude * float(INDIRECT_EFFECTS.get(target, {}).get(modifier_target, 0.0))
	return total


static func _government_title(state: GameState) -> String:
	var data: Variant = ContentRepository.load_all().get("countries", {}).get(state.country.id, {})
	var title := String(data.get("default_player", {}).get("title", "")) if data is Dictionary else ""
	return title if title != "" else "Head of Government"


static func _catalog_law(bill_id: String) -> Law:
	for law in LawActions.catalog_laws():
		if law.id == bill_id:
			return law
	return null


static func _faction(state: GameState, faction_id: String) -> Faction:
	for f in state.country.factions:
		if f.id == faction_id:
			return f
	return null
