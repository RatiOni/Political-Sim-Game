class_name DiplomacyActions
extends RefCounted


## The effect engines an initiative calls when it finishes; they carry no price.
const VERBS := ["improve_relations", "trade_agreement", "foreign_loan", "condemn", "defense_pact",
	"impose_sanctions", "lift_sanctions", "hold_summit", "break_treaty"]
const LABELS := {
	"improve_relations": "Improve relations", "trade_agreement": "Sign a trade pact",
	"foreign_loan": "Refinance through a loan", "condemn": "Condemn publicly",
	"defense_pact": "Sign a defence pact", "impose_sanctions": "Impose sanctions",
	"lift_sanctions": "Lift sanctions", "hold_summit": "Hold a summit",
	"break_treaty": "Tear up a treaty",
}

const PACT_TRUST := 0.45
const SANCTION_FRIEND_LIMIT := 0.20
const SUMMIT_COOLDOWN := 8
const LOAN_SHARE_OF_GDP := 0.05
const LOAN_TERM_MONTHS := 48
const RIVAL_RESISTANCE := 0.4
## Every number an act changes, read by the act and by its hover preview.
const FX := {
	"trade_volume": 250.0, "trade_relations": 0.05, "trade_growth": 0.0015, "trade_ramp": 24,
	"loan_relations": 0.04, "loan_nationalist_loyalty": -0.05,
	"condemn_relations": -0.15, "condemn_approval": 0.01, "condemn_nationalist_loyalty": 0.04,
	"pact_relations": 0.10, "pact_stability": 0.02, "pact_rival_relations": -0.10,
	"sanction_relations": -0.20, "sanction_growth": -0.002, "sanction_months": 10, "sanction_trade_floor": 200.0,
	"lift_relations": 0.05, "summit_relations": 0.12, "summit_approval": 0.01,
	"break_relations": -0.20, "break_defense_relations": -0.30,
}


static func act(state: GameState, verb: String, country_id: String, treaty_id := "", scale := 1.0, extra := {}) -> Dictionary:
	if not VERBS.has(verb):
		return _error("Unknown diplomatic action.")
	var reason := reason_for(state, verb, country_id, treaty_id)
	if reason != "":
		return _error(reason)
	var other := state.world_country(country_id)
	var message := ""
	match verb:
		"improve_relations": message = improve_relations(state, other, treaty_id, scale)
		"trade_agreement": message = trade_agreement(state, other, treaty_id, scale)
		"foreign_loan": message = foreign_loan(state, other, treaty_id, scale, extra)
		"condemn": message = condemn(state, other, treaty_id, scale)
		"defense_pact": message = defense_pact(state, other, treaty_id, scale)
		"impose_sanctions": message = impose_sanctions(state, other, treaty_id, scale)
		"lift_sanctions": message = lift_sanctions(state, other, treaty_id, scale)
		"hold_summit": message = hold_summit(state, other, treaty_id, scale)
		"break_treaty": message = break_treaty(state, other, treaty_id)
	LeaderSim.on_diplomacy(state, verb, country_id, scale)
	return {"ok": true, "message": message}


static func reason_for(state: GameState, verb: String, country_id: String, treaty_id := "") -> String:
	if state == null or state.player == null:
		return "No campaign is active."
	var other := state.world_country(country_id)
	var p := DiplomacySim.pair(state, country_id)
	if state.player.in_government or verb == "condemn":
		if other == null or p.is_empty():
			return "No such country."
	return _reason(state, verb, other, p[0] if not p.is_empty() else null, treaty_id)


## reason_for with the country and its relation already looked up.
static func _reason(state: GameState, verb: String, other: Country, rel: Country.BilateralRelation, treaty_id := "") -> String:
	if not state.player.in_government and verb != "condemn":
		return "Foreign policy belongs to the government."
	var country_id := other.id
	var consent := OrientationActions.consent_reason(state, verb, country_id)
	if consent != "":
		return consent
	match verb:
		"trade_agreement":
			if _has_treaty(rel, "trade"):
				return "You already have a trade agreement with %s." % other.name
			if rel.sanctioned:
				return "No trade deal can be agreed while sanctions are in place."
		"defense_pact":
			if DiplomacySim.is_rival_of_player(state, other):
				return "%s is your rival and will not commit to defending you." % other.name
			if _has_treaty(rel, "defense"):
				return "You already have a defence pact with %s." % other.name
			if rel.score < PACT_TRUST:
				return "%s does not trust you enough for a mutual defence pact (needs %.2f)." % [other.name, PACT_TRUST]
		"impose_sanctions":
			if rel.sanctioned:
				return "%s is already under your sanctions." % other.name
			if rel.score >= SANCTION_FRIEND_LIMIT:
				return "You cannot sanction a friendly power."
		"lift_sanctions":
			if not rel.sanctioned:
				return "You have no sanctions there to lift."
		"hold_summit":
			var last := int(state.campaign_meta.get("last_summit_turn", -999))
			var left := last + SUMMIT_COOLDOWN - state.turn
			if left > 0:
				return "The diplomatic calendar is full — next summit in %d month%s." % [left, "" if left == 1 else "s"]
		"break_treaty":
			if not rel.treaties.any(func(tr): return String(tr.get("id", "")) == treaty_id):
				return "There is no such treaty with %s." % other.name
	return ""


static func improve_relations(state: GameState, other: Country, _t: String, scale := 1.0) -> String:
	var boost := outreach_boost(state, other) * scale
	DiplomacySim.shift(state, other.id, boost, "Improved relations.")
	return "You improve relations with %s (+%.2f)." % [other.name, boost]


static func trade_agreement(state: GameState, other: Country, _t: String, scale := 1.0) -> String:
	var treaty := _treaty(state, other, "trade", "Trade Agreement with %s" % other.name)
	var p := DiplomacySim.pair(state, other.id)
	DiplomacySim.set_trade(state, other.id, (p[0] as Country.BilateralRelation).trade_volume + FX["trade_volume"])
	DiplomacySim.shift(state, other.id, FX["trade_relations"] * scale, "Trade agreement signed.")
	var growth := Modifier.new()
	growth.id = "%s_growth" % treaty["id"]
	growth.source = treaty["name"]
	growth.target = "gdp_growth"
	growth.magnitude = FX["trade_growth"]
	growth.onset_delay = 3
	growth.ramp_duration = FX["trade_ramp"]
	growth.hold_duration = Modifier.HOLDS_FOREVER
	growth.source_id = treaty["id"]
	growth.portfolio = "Foreign Affairs"
	state.modifiers.append(growth)
	return "You have signed a trade agreement with %s. Trade will build up while relations hold, and the boost to growth comes in over two years." % other.name


static func foreign_loan(state: GameState, other: Country, _t: String, scale := 1.0, extra := {}) -> String:
	var econ := state.country.economy
	var terms := _loan_terms(state, other, extra)
	var rate := float(terms["rate"])
	var amount := float(terms["amount"])
	var saving := float(terms["saving"])
	var loan_id := "loan_%s_%d" % [other.id, state.turn]
	econ.loans.append({"id": loan_id, "lender_id": other.id, "principal": amount,
		"rate": rate, "months_left": LOAN_TERM_MONTHS})
	var interest := Modifier.new()
	interest.id = loan_id
	interest.source = "Loan from %s" % other.name
	interest.target = "budget_expenditure"
	interest.magnitude = -saving
	interest.onset_delay = 0
	interest.ramp_duration = 1
	interest.hold_duration = LOAN_TERM_MONTHS - 1
	interest.decay_duration = 0
	interest.source_id = loan_id
	interest.institutional = false
	state.modifiers.append(interest)
	DiplomacySim.shift(state, other.id, FX["loan_relations"] * scale, "Loan accepted.")
	for f in state.country.factions:
		if f.ideology != null and f.ideology.social < -0.3:
			CauseLedger.set_value(state, f, "loyalty", maxf(-1.0, f.loyalty + FX["loan_nationalist_loyalty"]),
				CauseLedger.cause("event", "loan_taken", other.id, other.name))
	return "%s is refinancing %.0f M of the debt at %.1f%% for %d months — %s %.0f M a year. Nationalists say it makes the country dependent." % [
		other.name, amount, rate * 100.0, LOAN_TERM_MONTHS, "saving" if saving >= 0.0 else "costing", absf(saving)]


static func condemn(state: GameState, other: Country, _t: String, scale := 1.0) -> String:
	DiplomacySim.shift(state, other.id, FX["condemn_relations"] * scale, "Publicly condemned.")
	state.player.approval = minf(1.0, state.player.approval + FX["condemn_approval"] * scale)
	for f in state.country.factions:
		if f.ideology != null and f.ideology.social < -0.3:
			CauseLedger.set_value(state, f, "loyalty", minf(1.0, f.loyalty + FX["condemn_nationalist_loyalty"]),
				CauseLedger.cause("event", "power_condemned", other.id, other.name))
	return "You condemn %s, which sours relations and pleases the nationalist right." % other.name


static func defense_pact(state: GameState, other: Country, _t: String, scale := 1.0) -> String:
	_treaty(state, other, "defense", "Defence Pact with %s" % other.name)
	DiplomacySim.shift(state, other.id, FX["pact_relations"] * scale, "Defence pact signed.")
	state.stability_value = minf(0.95, state.stability_value + FX["pact_stability"] * scale)
	var rival := String(other.agenda.get("rival", ""))
	if rival != "" and rival != state.country.id and state.world_country(rival) != null:
		DiplomacySim.shift(state, rival, FX["pact_rival_relations"] * scale, "Alarmed by your pact with %s." % other.name)
	return "You are now bound to %s by a defence pact, and its rivals have their eyes on you too." % other.name


static func impose_sanctions(state: GameState, other: Country, _t: String, scale := 1.0) -> String:
	var p := DiplomacySim.pair(state, other.id)
	var lost := (p[0] as Country.BilateralRelation).trade_volume
	for rel in p:
		(rel as Country.BilateralRelation).sanctioned = true
	DiplomacySim.set_trade(state, other.id, 0.0)
	DiplomacySim.shift(state, other.id, FX["sanction_relations"] * scale, "Sanctions imposed.")
	if lost > FX["sanction_trade_floor"]:
		var cost := Modifier.new()
		cost.id = "sanctions_cost_%s_%d" % [other.id, state.turn]
		cost.source = "Sanctions on %s" % other.name
		cost.target = "gdp_growth"
		cost.magnitude = FX["sanction_growth"]
		cost.ramp_duration = 2
		cost.hold_duration = 6
		cost.decay_duration = 2
		cost.portfolio = "Foreign Affairs"
		state.modifiers.append(cost)
		return "Sanctions on %s are in force, and they will cut your own growth for about ten months." % other.name
	return "Sanctions on %s are in force." % other.name


static func lift_sanctions(state: GameState, other: Country, _t: String, scale := 1.0) -> String:
	for rel in DiplomacySim.pair(state, other.id):
		(rel as Country.BilateralRelation).sanctioned = false
	DiplomacySim.shift(state, other.id, FX["lift_relations"] * scale, "Sanctions lifted.")
	return "You have lifted the sanctions on %s, and trade has to be rebuilt from nothing." % other.name


static func hold_summit(state: GameState, other: Country, _t: String, scale := 1.0) -> String:
	DiplomacySim.shift(state, other.id, FX["summit_relations"] * _resistance(state, other) * scale, "Bilateral summit.")
	state.player.approval = minf(0.95, state.player.approval + FX["summit_approval"] * scale)
	state.campaign_meta["last_summit_turn"] = state.turn
	return "You have held a summit with %s, and it lifts both relations and your approval." % other.name


static func break_treaty(state: GameState, other: Country, treaty_id: String) -> String:
	var p := DiplomacySim.pair(state, other.id)
	var treaty: Dictionary = {}
	for tr in (p[0] as Country.BilateralRelation).treaties:
		if String(tr.get("id", "")) == treaty_id:
			treaty = tr
	for rel in p:
		var r: Country.BilateralRelation = rel
		r.treaties = r.treaties.filter(func(tr): return String(tr.get("id", "")) != treaty_id)
	var kind := String(treaty.get("type", ""))
	DiplomacySim.shift(state, other.id, FX["break_defense_relations"] if kind == "defense" else FX["break_relations"], "Treaty torn up.")
	if kind == "trade":
		DiplomacySim.set_trade(state, other.id, (p[0] as Country.BilateralRelation).trade_volume * 0.5)
		state.modifiers = state.modifiers.filter(func(m): return m.source_id != treaty_id)
	return "You tear up the %s, and %s will not forget that." % [String(treaty.get("name", "treaty")), other.name]


static func read_model(state: GameState) -> Array:
	var rows: Array = []
	if state == null:
		return rows
	for other in state.world:
		var p := DiplomacySim.pair(state, other.id)
		if p.is_empty():
			continue
		var rel: Country.BilateralRelation = p[0]
		var treaties: Array = []
		for tr in rel.treaties:
			treaties.append({"id": String(tr.get("id", "")), "name": String(tr.get("name", "")),
				"type": String(tr.get("type", "")), "months": int(tr.get("turns_active", 0))})
		rows.append({"id": other.id, "name": other.name, "leader": other.leader_name,
			"plan": plan_line(state, other), "regime": other.regime_type,
			"score": rel.score, "status": rel.status_label(), "trade": rel.trade_volume,
			"sanctioned": rel.sanctioned, "in_civil_war": other.in_civil_war,
			"treaties": treaties})
	return rows


const PLAN_PHRASES := {"undermine": "weighing a move against %s", "court": "improving relations with %s", "trade": "seeking trade with %s"}

## A short player-facing line for a country's current plan, or "".
static func plan_line(state: GameState, other: Country) -> String:
	var objective := String(other.plan.get("objective", ""))
	if not PLAN_PHRASES.has(objective):
		return "consolidating at home" if objective == "consolidate" else ""
	var target_id := String(other.plan.get("target", ""))
	var target := "Ardenia" if target_id == state.country.id else target_id
	var c := state.world_country(target_id)
	if c != null:
		target = c.name
	return PLAN_PHRASES[objective] % target


static func _treaty(state: GameState, other: Country, kind: String, name: String) -> Dictionary:
	var treaty := {"id": "%s_%s_%d" % [kind, other.id, state.turn], "name": name, "type": kind,
		"parties": [state.country.id, other.id], "turns_active": 0}
	for rel in DiplomacySim.pair(state, other.id):
		(rel as Country.BilateralRelation).treaties.append(treaty.duplicate(true))
	return treaty


static func _resistance(state: GameState, other: Country) -> float:
	return RIVAL_RESISTANCE if DiplomacySim.is_rival_of_player(state, other) else 1.0


static func _error(message: String) -> Dictionary:
	return {"ok": false, "error": message}


static func outreach_boost(state: GameState, other: Country) -> float:
	var minister: Minister = null
	for m in state.ministers:
		if m.portfolio == "Foreign Affairs":
			minister = m
	var quality := 0.4 if minister == null else minister.implementation_quality()
	return (0.05 + 0.05 * quality) * _resistance(state, other)


static func _loan_terms(state: GameState, other: Country, extra := {}) -> Dictionary:
	var econ := state.country.economy
	var p := DiplomacySim.pair(state, other.id)
	var warmth := (p[0] as Country.BilateralRelation).score if not p.is_empty() else 0.0
	var rate := clampf(0.02 + (0.01 if other.regime_type == "authoritarian" else 0.0) - warmth * 0.02 - float(extra.get("rate_cut", 0.0)), 0.01, 0.08)
	var amount := minf(econ.gdp * LOAN_SHARE_OF_GDP, econ.public_debt_pct * econ.gdp) * float(extra.get("amount_mult", 1.0))
	return {"rate": rate, "amount": amount, "saving": (econ.effective_interest_rate - rate) * amount}


static func _rel(name: String, v: float) -> Dictionary:
	return {"text": "%s relations %+.0f" % [name, v * 100.0], "tone": int(signf(v))}


static func _nationalists(state: GameState, v: float) -> Array:
	var out: Array = []
	for f in state.country.factions:
		if f.ideology != null and f.ideology.social < -0.3:
			out.append({"text": "%s loyalty %+.0f" % [f.name, v * 100.0], "tone": int(signf(v))})
	return out


## Hover rows [{text, tone}] for a diplomacy act on `other`.
static func preview(state: GameState, verb: String, other: Country, treaty: Dictionary = {}, scale := 1.0, extra := {}) -> Array:
	var out: Array = []
	match verb:
		"improve_relations":
			out.append(_rel(other.name, outreach_boost(state, other) * scale))
		"trade_agreement":
			out.append({"text": "Trade with %s %+.0f M" % [other.name, FX["trade_volume"]], "tone": 1})
			out.append({"text": "Growth %+.2f pts, permanently, building over %d months" % [FX["trade_growth"] * 100.0, FX["trade_ramp"]], "tone": 1})
			out.append(_rel(other.name, FX["trade_relations"] * scale))
		"foreign_loan":
			var t := _loan_terms(state, other, extra)
			out.append({"text": "%.0f M of debt refinanced at %.1f%% for %d months" % [t["amount"], float(t["rate"]) * 100.0, LOAN_TERM_MONTHS], "tone": 0})
			out.append({"text": "Spending %+.0f M a year" % -float(t["saving"]), "tone": 1 if float(t["saving"]) >= 0.0 else -1})
			out.append(_rel(other.name, FX["loan_relations"] * scale))
			out.append_array(_nationalists(state, FX["loan_nationalist_loyalty"]))
		"condemn":
			out.append(_rel(other.name, FX["condemn_relations"] * scale))
			out.append({"text": "Approval %+.1f pts" % (FX["condemn_approval"] * scale * 100.0), "tone": 1})
			out.append_array(_nationalists(state, FX["condemn_nationalist_loyalty"]))
		"defense_pact":
			out.append(_rel(other.name, FX["pact_relations"] * scale))
			out.append({"text": "Stability %+.0f" % (FX["pact_stability"] * scale * 100.0), "tone": 1})
			var rival := state.world_country(String(other.agenda.get("rival", "")))
			if rival != null and rival.id != state.country.id:
				out.append(_rel(rival.name, FX["pact_rival_relations"] * scale))
		"impose_sanctions":
			var p := DiplomacySim.pair(state, other.id)
			var lost := (p[0] as Country.BilateralRelation).trade_volume if not p.is_empty() else 0.0
			out.append({"text": "Trade with %s cut to nothing (%.0f M)" % [other.name, -lost], "tone": -1 if lost > 0.0 else 0})
			out.append(_rel(other.name, FX["sanction_relations"] * scale))
			if lost > FX["sanction_trade_floor"]:
				out.append({"text": "Growth %+.1f pts for %d months" % [FX["sanction_growth"] * 100.0, FX["sanction_months"]], "tone": -1})
		"lift_sanctions":
			out.append(_rel(other.name, FX["lift_relations"] * scale))
			out.append({"text": "Trade may rebuild from nothing", "tone": 0})
		"hold_summit":
			out.append(_rel(other.name, FX["summit_relations"] * _resistance(state, other) * scale))
			out.append({"text": "Approval %+.1f pts" % (FX["summit_approval"] * scale * 100.0), "tone": 1})
		"break_treaty":
			var kind := String(treaty.get("type", ""))
			out.append(_rel(other.name, FX["break_defense_relations"] if kind == "defense" else FX["break_relations"]))
			if kind == "trade":
				out.append({"text": "Trade with %s halved, and its growth ends" % other.name, "tone": -1})
	return out


static func _read_reason(state: GameState, verb: String, other: Country, rel: Country.BilateralRelation, treaty_id := "") -> String:
	return "No campaign is active." if state.player == null else _reason(state, verb, other, rel, treaty_id)


static func _has_treaty(rel: Country.BilateralRelation, kind: String) -> bool:
	return rel.treaties.any(func(tr): return tr is Dictionary and String(tr.get("type", "")) == kind)
