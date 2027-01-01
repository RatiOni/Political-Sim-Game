class_name OppositionActions
extends RefCounted


const RESPONSE_COSTS := {"support": 4.0, "oppose": 4.0, "amend": 8.0}
const RESPONSE_WHIP := {"support": 0.35, "oppose": -0.35, "amend": 0.20}
const AMENDMENT_PULL := 0.30
const AMENDMENT_SOFTENING := 0.80
const SOFTENED_EFFECTS := ["gdp_growth_delta", "unemployment_delta", "inflation_delta",
	"budget_revenue_delta", "budget_expenditure_delta", "one_time_debt_pct_delta"]

const MAX_PLEDGES := 3
const PLEDGE_COST := 5.0
const DROP_COST := 3.0
const CAMPAIGN_COST := 8.0
const CAMPAIGN_COOLDOWN := 6
const SHADOW_COST := 6.0
const PLEDGE_CREDIBILITY := 0.01
const DROP_CREDIBILITY := -0.03
const DROP_PER_CAMPAIGN := -0.02
const DROP_CAMPAIGN_CAP := -0.06
const DEFAULT_PORTFOLIO := "Economy"
const UNSTAFFED_QUALITY := 0.35
## L10 courting a governing party's bloc (all unconfirmed; the S15 probe tunes them).
## A bloc no more loyal than BlocLeaders.LOYAL_ABOVE listens and its loyalty falls
## COURT_STEP; a loyal one refuses and rallies by -COURT_BACKLASH.
const COURT_COST := 6.0
const COURT_COOLDOWN := 4
const COURT_STEP := 0.08
const COURT_BACKLASH := -0.03
const CALL_IN_ON := ["confidence", "bill"]


## [faction, wing] for a bloc of the ruling party or a coalition partner, or [].
static func _governing_wing(state: GameState, wing_id: String) -> Array:
	for f in state.country.factions:
		if f.id == state.player.faction_id or not (f.id == state.ruling_faction_id or f.in_coalition):
			continue
		for w in f.wings:
			if w.id == wing_id:
				return [f, w]
	return []


static func court_reason(state: GameState, wing_id: String) -> String:
	var reason := _opposition_reason(state, COURT_COST)
	if reason == "" and _governing_wing(state, wing_id).is_empty():
		reason = OppositionSim.words("court.reasons.not_governing")
	var last := int(state.opposition.courted.get(wing_id, {}).get("last_turn", -9999))
	if reason == "" and state.turn - last < COURT_COOLDOWN:
		var left := COURT_COOLDOWN - (state.turn - last)
		reason = OppositionSim.words("court.reasons.cooldown_one" if left == 1 else "court.reasons.cooldown_many", {"months": left})
	return reason


## Courts a governing bloc's leader. Listening, the bloc's loyalty to its party
## falls and its leader owes one favour; refusing, the bloc rallies to its party.
static func court_bloc(state: GameState, wing_id: String) -> Dictionary:
	var reason := court_reason(state, wing_id)
	if reason != "":
		return _error(reason)
	var wing: Faction.Wing = _governing_wing(state, wing_id)[1]
	state.player.political_capital -= COURT_COST
	var row: Dictionary = state.opposition.courted.get(wing_id, {"favour": "", "called_on": ""})
	row["last_turn"] = state.turn
	var listens := wing.loyalty <= BlocLeaders.LOYAL_ABOVE
	CauseLedger.shift(state, wing, "loyalty", -COURT_STEP if listens else -COURT_BACKLASH,
		CauseLedger.cause("event", "courted", wing.id, wing.name), 0.0, 1.0)
	if listens:
		row["favour"] = "owed"  # a spent favour is earned again
	state.opposition.courted[wing_id] = row
	var message := OppositionSim.words("court.messages.heard" if listens else "court.messages.refused", {"bloc": wing.name})
	return {"ok": true, "listens": listens, "message": message}


static func call_in_reason(state: GameState, wing_id: String, on: String) -> String:
	if state.player.in_government:
		return OppositionSim.words("favour.reasons.not_opposition")
	if not (on in CALL_IN_ON):
		return OppositionSim.words("favour.reasons.unknown_vote")
	var row: Dictionary = state.opposition.courted.get(wing_id, {})
	if String(row.get("favour", "")) != "owed":
		return OppositionSim.words("favour.reasons.owes_nothing")
	if String(row.get("called_on", "")) != "":
		return OppositionSim.words("favour.reasons.already_called")
	var seat := _governing_wing(state, wing_id)
	# Past the defection mark they are voting that way already: the favour would buy nothing.
	if on == "confidence" and not seat.is_empty() and OppositionSim.courted_votes_against(state, seat[1]):
		return OppositionSim.words("favour.reasons.already_against")
	if on == "bill" and state.opposition.government_bill == null:
		return OppositionSim.words("favour.reasons.no_bill")
	return ""


## Calls the courted bloc's favour in on the next confidence vote, or on the
## government bill before parliament. Spent when that vote is held.
static func call_in_courted(state: GameState, wing_id: String, on: String) -> Dictionary:
	var reason := call_in_reason(state, wing_id, on)
	if reason != "":
		return _error(reason)
	state.opposition.courted[wing_id]["called_on"] = "confidence" if on == "confidence" else state.opposition.government_bill.id
	return {"ok": true, "message": OppositionSim.words("favour.messages.called_in")}


static func _court_rows(state: GameState) -> Array:
	var rows: Array = []
	for f in state.country.factions:
		for w in f.wings:
			if _governing_wing(state, w.id).is_empty():
				continue
			var row: Dictionary = state.opposition.courted.get(w.id, {})
			var reason := court_reason(state, w.id)
			rows.append({"wing_id": w.id, "name": w.name, "party_id": f.id, "cost": COURT_COST, "currency": "pc",
				"eligible": reason == "", "disabled_reason": reason,
				# False: courting it would be refused, costing the same and rallying it (court_bloc).
				"listens": w.loyalty <= BlocLeaders.LOYAL_ABOVE,
				"defects": OppositionSim.courted_votes_against(state, w),
				"favour": String(row.get("favour", "")), "called_on": String(row.get("called_on", "")),
				# Why the favour cannot be called in on each vote, or "" (the desk's two buttons).
				"call_in": {"confidence": call_in_reason(state, w.id, "confidence"), "bill": call_in_reason(state, w.id, "bill")}})
	return rows


static func respond(state: GameState, response: String) -> Dictionary:
	var reason := response_reason(state, response)
	if reason != "":
		return _error(reason)
	var opp := state.opposition
	var law := opp.government_bill
	state.player.political_capital -= float(RESPONSE_COSTS[response])
	opp.response = response
	law.lobbying_bonus[state.player.faction_id] = float(RESPONSE_WHIP[response])
	OppositionSim.note_response(state, law, response)
	var verbs := {"support": "will vote for", "oppose": "will vote against", "amend": "offers its votes for an amended"}
	return {"ok": true, "message": "The opposition %s \"%s\"." % [verbs[response], law.name]}


static func response_reason(state: GameState, response: String) -> String:
	if state.player.in_government:
		return "The government does not respond to its own bills."
	if state.opposition.government_bill == null:
		return "No government bill is before parliament."
	if not RESPONSE_COSTS.has(response):
		return "Unknown response."
	if state.opposition.response != "":
		return "The opposition has already said where it stands on this bill."
	if state.player.political_capital < float(RESPONSE_COSTS[response]):
		return "Requires %.0f political capital." % RESPONSE_COSTS[response]
	return ""


static func apply_amendment(state: GameState, law: Law) -> void:
	law.ideology_economic += (state.player.ideology_economic - law.ideology_economic) * AMENDMENT_PULL
	law.ideology_social += (state.player.ideology_social - law.ideology_social) * AMENDMENT_PULL
	for key in SOFTENED_EFFECTS:
		if law.effects.has(key):
			law.effects[key] = float(law.effects[key]) * AMENDMENT_SOFTENING
	for m in law.effects.get("modifiers", []):
		if m is Dictionary:
			m["magnitude"] = float(m.get("magnitude", 0.0)) * AMENDMENT_SOFTENING


static func pledge_reason(state: GameState, bill_id: String) -> String:
	var reason := _opposition_reason(state, PLEDGE_COST)
	if reason == "" and state.opposition.pledges.size() >= MAX_PLEDGES:
		reason = "Your platform already carries %d pledges." % MAX_PLEDGES
	var law := LawActions.catalog_law(bill_id)
	if reason == "" and (law == null or law.tier == "executive_order"):
		reason = "That policy cannot be pledged."
	if reason == "" and not state.opposition.pledge_for(bill_id).is_empty():
		reason = "That policy is already in your platform."
	if reason == "" and state.enacted_laws.any(func(l: Law) -> bool: return l.id == bill_id):
		reason = "That policy is already law."
	return reason


static func add_pledge(state: GameState, bill_id: String) -> Dictionary:
	var reason := pledge_reason(state, bill_id)
	if reason != "":
		return _error(reason)
	var law := LawActions.catalog_law(bill_id)
	state.player.political_capital -= PLEDGE_COST
	state.opposition.pledges.append({"bill_id": bill_id, "status": "pledged", "campaigns": 0})
	OppositionSim.shift_credibility(state, PLEDGE_CREDIBILITY)
	return {"ok": true, "message": "Your party promises to pass \"%s\" if it wins." % law.name}


static func drop_pledge(state: GameState, bill_id: String) -> Dictionary:
	var reason := _opposition_reason(state, DROP_COST)
	var pledge := state.opposition.pledge_for(bill_id)
	if reason == "" and pledge.is_empty():
		reason = "That policy is not in your platform."
	if reason != "":
		return _error(reason)
	state.player.political_capital -= DROP_COST
	state.opposition.pledges.erase(pledge)
	state.opposition.campaign_turns.erase(bill_id)
	OppositionSim.shift_credibility(state, _drop_cost(pledge))
	var own := EffectBundle.resolve_faction(state, state.player.faction_id)
	if own != null:
		var law := LawActions.catalog_law(bill_id)
		CauseLedger.note(state, own, "loyalty", CauseLedger.cause("withdrew", "pledge_dropped", bill_id, "" if law == null else law.name))
	return {"ok": true, "message": "You drop the pledge, and it does not go unnoticed."}


static func campaign(state: GameState, bill_id: String) -> Dictionary:
	var reason := _opposition_reason(state, CAMPAIGN_COST)
	var pledge := state.opposition.pledge_for(bill_id)
	if reason == "" and pledge.is_empty():
		reason = "That policy is not in your platform."
	var left := cooldown_left(state, bill_id)
	if reason == "" and left > 0:
		reason = "You have campaigned on that lately, so wait %d month%s." % [left, "" if left == 1 else "s"]
	if reason != "":
		return _error(reason)
	var fx := _campaign_fx(state, bill_id)
	var speaker: Minister = fx["speaker"]
	var gain := float(fx["gain"])
	state.player.political_capital -= CAMPAIGN_COST
	var law := LawActions.catalog_law(bill_id)
	OppositionSim.shift_support(state, gain, -gain * 0.65, CauseLedger.cause("event", "campaign_stop", bill_id, "" if law == null else law.name))
	OppositionSim.shift_credibility(state, float(fx["credibility"]))
	pledge["campaigns"] = int(pledge["campaigns"]) + 1
	state.opposition.campaign_turns[bill_id] = state.turn
	DomesticPolitics.count_pledge_campaign(state, bill_id)
	var who := "An untested spokesperson" if speaker == null else speaker.name
	return {"ok": true, "message": "%s campaigns on \"%s\", lifting support by %.1f points." % [
		who, LawActions.catalog_law(bill_id).name, gain * 100.0], "gain": gain}


## L7: take up a live movement's cause (MovementsSim owns the rule and its refusal).
static func champion(state: GameState, movement_id: String) -> Dictionary:
	return MovementsSim.champion(state, movement_id)


static func champion_reason(state: GameState, movement_id: String) -> String:
	return MovementsSim.champion_reason(state, movement_id)


static func appoint_shadow(state: GameState, portfolio: String) -> Dictionary:
	var reason := _opposition_reason(state, SHADOW_COST)
	if reason == "" and not CabinetActions.CORE_PORTFOLIOS.has(portfolio):
		reason = "Unknown portfolio."
	var own := OppositionSim.own_party(state)
	if reason == "" and own == null:
		reason = "Your party is missing."
	if reason != "":
		return _error(reason)
	state.player.political_capital -= SHADOW_COST
	var minister: Minister = CabinetActions.generate_candidate(state, portfolio, own, false)
	minister.id = "shadow_%s" % minister.id
	state.opposition.shadow_cabinet = state.opposition.shadow_cabinet.filter(
		func(m: Minister) -> bool: return m.portfolio != portfolio)
	state.opposition.shadow_cabinet.append(minister)
	OppositionSim.shift_credibility(state, 0.01 * minister.effective_competence())
	return {"ok": true, "message": "%s becomes Shadow %s Minister." % [minister.name, portfolio],
		"appointed_id": minister.id}


static func cooldown_left(state: GameState, bill_id: String) -> int:
	if not state.opposition.campaign_turns.has(bill_id):
		return 0
	return maxi(0, int(state.opposition.campaign_turns[bill_id]) + CAMPAIGN_COOLDOWN - state.turn)


static func pledge_portfolio(bill_id: String) -> String:
	var law := LawActions.catalog_law(bill_id)
	return law.portfolio if law != null and CabinetActions.CORE_PORTFOLIOS.has(law.portfolio) else DEFAULT_PORTFOLIO


static func read_model(state: GameState) -> Dictionary:
	var opp := state.opposition
	var bill: Variant = null
	if opp.government_bill != null:
		var responses: Array = []
		for r in RESPONSE_COSTS:
			var reason := response_reason(state, r)
			responses.append({"response": r, "cost": RESPONSE_COSTS[r], "currency": "pc", "eligible": reason == "", "disabled_reason": reason,
				"effects_preview": response_preview(r)})
		bill = {"id": opp.government_bill.id, "name": opp.government_bill.name,
			"response": opp.response, "responses": responses}
	var pledges: Array = []
	for p in opp.pledges:
		var law := LawActions.catalog_law(String(p["bill_id"]))
		pledges.append({"bill_id": p["bill_id"], "name": "" if law == null else law.name,
			"status": p["status"], "campaigns": p["campaigns"], "cooldown": cooldown_left(state, String(p["bill_id"])),
			"campaign_preview": campaign_preview(state, String(p["bill_id"])), "drop_preview": drop_preview(p)})
	var shadows: Array = []
	for m in opp.shadow_cabinet:
		shadows.append({"id": m.id, "name": m.name, "gender": m.gender, "portfolio": m.portfolio, "competence": m.competence, "trait": m.trait_label()})
	var options: Array = []
	for law in LawActions.catalog_laws():
		if law.tier == "executive_order":
			continue
		var reason := pledge_reason(state, law.id)
		options.append({"id": law.id, "name": law.name, "cost": PLEDGE_COST, "currency": "pc", "eligible": reason == "", "disabled_reason": reason,
			"effects_preview": pledge_preview() + [_undelivered_row()]})
	var portfolios: Array = []
	var shadow_reason := _opposition_reason(state, SHADOW_COST)
	for portfolio in CabinetActions.CORE_PORTFOLIOS:
		var holder := opp.shadow_for(portfolio)
		portfolios.append({"portfolio": portfolio, "holder": "" if holder == null else holder.name, "cost": SHADOW_COST, "currency": "pc",
			"eligible": shadow_reason == "", "disabled_reason": shadow_reason, "effects_preview": shadow_preview()})
	return {"active": not state.player.in_government, "credibility": opp.credibility,
		"government_bill": bill, "pledges": pledges, "shadow_cabinet": shadows,
		"electoral_edge": OppositionSim.electoral_edge(state),
		"pledge_options": options, "portfolios": portfolios,
		"claims": OppositionSim.claim_rows(state) if not state.player.in_government else [],
		"court": _court_rows(state) if not state.player.in_government else [],
		"shadow_programme": OppositionSim.shadow_programme(state) if not state.player.in_government else {}}


static func _opposition_reason(state: GameState, cost: float) -> String:
	if state.player.in_government:
		return "That belongs to opposition politics."
	if state.player.political_capital < cost:
		return "Requires %.0f political capital." % cost
	return ""


static func _error(message: String) -> Dictionary:
	return {"ok": false, "error": message}


static func _drop_cost(pledge: Dictionary) -> float:
	return DROP_CREDIBILITY + maxf(DROP_CAMPAIGN_CAP, int(pledge.get("campaigns", 0)) * DROP_PER_CAMPAIGN)


## What a campaign on this pledge would earn now: support, and credibility.
static func _campaign_fx(state: GameState, bill_id: String) -> Dictionary:
	var speaker := state.opposition.shadow_for(pledge_portfolio(bill_id))
	var quality := UNSTAFFED_QUALITY if speaker == null else speaker.implementation_quality()
	var gain := minf(0.016, 0.004 + quality * 0.007 + maxf(0.0, 0.55 - state.stability_value) * 0.008)
	return {"speaker": speaker, "gain": gain, "credibility": 0.018 + quality * 0.022}


static func _pts(label: String, v: float) -> Dictionary:
	return {"text": "%s %+.1f pts" % [label, v * 100.0], "tone": int(signf(v))}


## Hover rows [{text, tone}] for each opposition act.
static func response_preview(response: String) -> Array:
	match response:
		"support":
			return [{"text": "Your party's votes go to the bill", "tone": 0}]
		"oppose":
			return [{"text": "Your party's votes go against the bill", "tone": 0}]
		"amend":
			return [{"text": "Its economic effects softened by %.0f%%" % ((1.0 - AMENDMENT_SOFTENING) * 100.0), "tone": 1},
				{"text": "Pulled %.0f%% toward your party's views" % (AMENDMENT_PULL * 100.0), "tone": 1},
				{"text": "Your party's votes go to the amended bill", "tone": 0}]
	return []


static func pledge_preview() -> Array:
	return [_pts("Credibility", PLEDGE_CREDIBILITY)]


static func campaign_preview(state: GameState, bill_id: String) -> Array:
	var fx := _campaign_fx(state, bill_id)
	var rows: Array = [_pts("Your support", float(fx["gain"])), {"text": "Government support %+.1f pts" % (-float(fx["gain"]) * 0.65 * 100.0), "tone": 1},
		_pts("Credibility", float(fx["credibility"]))]
	var made := int(state.opposition.pledge_for(bill_id).get("campaigns", 0))
	var counted := int(OppositionSim.PLEDGE_CAMPAIGNS_COUNTED)
	rows.append({"text": "Campaign %d of the %d that sharpen your platform" % [made + 1, counted] if made < counted
		else "Past %d campaigns your platform gains nothing more" % counted, "tone": 0})
	rows.append_array(DomesticPolitics.campaign_promise_rows(state, bill_id))
	return rows


static func _undelivered_row() -> Dictionary:
	return {"text": "Left undone if you win office: credibility %+.0f pts, your support %+.1f pts, your voters' turnout %+.0f pts" % [
		OppositionSim.BROKEN_COST * 100.0, -OppositionSim.BROKEN_SUPPORT_COST * 100.0,
		-OppositionSim.BROKEN_EDGE * Elections.PLATFORM_WEIGHT * 100.0], "tone": -1}


static func drop_preview(pledge: Dictionary) -> Array:
	return [_pts("Credibility", _drop_cost(pledge))]


static func shadow_preview() -> Array:
	return [{"text": "Credibility up to +1.0 pts, by the appointee's competence", "tone": 1},
		{"text": "Campaigns on this portfolio's pledges hit harder", "tone": 1}]
