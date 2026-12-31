class_name MonthlyMoves
extends RefCounted
## Something to do every month: the live diagnosis offers a
## concrete move against each of the worst problems. Each move is paid in one
## currency, has a cooldown, and changes something visible on its own problem.
## In opposition the same problems offer campaigning moves instead.

const OFFERED := 3
const SHOWN_KEY := "moves_shown"
## A move on the desk loses this much rank, fading over FRESH_MONTHS.
const FRESHNESS := 0.5
const FRESH_MONTHS := 4.0
const EVENT_MEMORY := 2
const FLASHPOINT := 0.6
const DOMAINS := {"regional_tour": "regions", "prefects_conference": "regions", "ministry_review": "institutions",
	"market_statement": "economy", "spending_review": "economy", "employers_round_table": "economy",
	"farm_unions": "people", "hardship_visit": "people"}
const MIN_SIGNAL := 0.1
const COOLDOWN_KEY := "moves_cooldowns"
const OPPOSITION_COST := 4.0
const OPPOSITION_CREDIBILITY := 0.01
## The moves card's result column holds this many characters.
const MAX_RESULT := 28
## Lasting regional focus: a tour lowers the region's
## unemployment target, the prefects raise its reach target, for a year;
## repeated attention deepens it up to a cap.
const FOCUS_MONTHS := 12
const FOCUS_JOBS := 0.01
const FOCUS_JOBS_CAP := 0.03
const FOCUS_REACH := 0.05
const FOCUS_REACH_CAP := 0.12

## Ministry-paid moves come round sooner (prefects 3, spending
## review 4 months) so a month whose capital went on bills is rarely blank.
## Every number a move changes, read by _apply() and the hover preview.
const FX := {
	"tour_pressure": -0.06, "tour_jobs": -0.006, "tour_development": 0.03,
	"prefects_reach": 0.05, "review_backlog": -0.5, "review_delivery": 0.01,
	"market_inflation": -0.002, "market_hold": 3, "farm_loyalty": 0.03,
	"hardship_approval": 0.01, "hardship_hold": 3, "spending_cut": -80.0, "spending_hold": 9,
	"employers_loyalty": 0.03, "employers_growth": 0.001, "employers_hold": 3,
}

const DEFINITIONS := [
	{"id": "regional_tour", "signal": "regional_jobs_gap", "label": "Tour the hardest-hit region",
		"body": "Go to the region that has lost the most jobs.", "currency": "pc", "cost": 6.0, "cooldown": 3},
	{"id": "prefects_conference", "signal": "regional_reach_gap", "label": "Call the prefects' conference",
		"body": "Push the state further into the region it serves worst.", "currency": "ministry",
		"portfolio": "Interior", "added_load": 0.08, "cooldown": 3},
	{"id": "ministry_review", "signal": "ministry_backlog", "label": "Order a ministry review",
		"body": "Put auditors into the ministry with the biggest backlog.", "currency": "pc", "cost": 5.0, "cooldown": 4},
	{"id": "market_statement", "signal": "inflation_pressure", "label": "Make a market statement",
		"body": "Speak up to calm worries about rising prices.", "currency": "pc", "cost": 6.0, "cooldown": 6},
	{"id": "farm_unions", "signal": "rural_hardship", "label": "Meet the farm unions",
		"body": "Sit down with the farm union leaders yourself.", "currency": "pc", "cost": 4.0, "cooldown": 4},
	{"id": "hardship_visit", "signal": "household_hardship", "label": "Visit struggling households",
		"body": "Call on the households that rising costs have hit hardest.", "currency": "pc", "cost": 5.0, "cooldown": 4},
	{"id": "spending_review", "signal": "deficit_pressure", "label": "Order a spending review",
		"body": "Cut low-priority ministry spending.", "currency": "ministry",
		"portfolio": "Finance", "added_load": 0.10, "cooldown": 4},
	{"id": "employers_round_table", "signal": "unemployment_pressure", "label": "Hold an employers' round table",
		"body": "Find out from employers what would get them hiring.", "currency": "pc", "cost": 4.0, "cooldown": 4},
	{"id": "clinic_opening", "signal": "regional_service_gap", "label": "Open a clinic in {region}", "domain": "regions",
		"body": "Put a clinic where the state hardly reaches.", "currency": "pc", "cost": 4.0, "cooldown": 5,
		"pick": ["state_reach", false], "region": {"pressure": -0.04, "state_reach": 0.02}, "result": "clinic open in {region}"},
	{"id": "plant_reopening", "signal": "regional_jobs_gap", "label": "Reopen a plant in {region}", "domain": "regions",
		"body": "Help a closed works start up again.", "currency": "pc", "cost": 7.0, "cooldown": 6,
		"pick": ["unemployment", true], "region": {"unemployment": -0.004, "development": 0.02}, "result": "plant back in {region}"},
	{"id": "bond_roadshow", "signal": "debt_pressure", "label": "Brief the bond markets", "domain": "economy",
		"body": "Put the Treasury's case to the lenders yourself.", "currency": "pc", "cost": 5.0, "cooldown": 6,
		"modifier": ["budget_expenditure", "Bond roadshow", -40.0, 6], "result": "lenders briefed"},
	{"id": "apprenticeships", "signal": "workforce_gap", "label": "Launch an apprenticeship drive", "domain": "economy",
		"body": "Have employers and colleges run training together.", "currency": "pc", "cost": 5.0, "cooldown": 5,
		"modifier": ["gdp_growth", "Apprenticeship drive", 0.0015, 4], "result": "apprenticeship drive started"},
	{"id": "corruption_audit", "signal": "bureaucratic_gap", "label": "Audit the customs houses", "domain": "institutions",
		"body": "Get inspectors into the worst offices the state has.", "currency": "pc", "cost": 6.0, "cooldown": 6,
		"capacity": 0.01, "result": "customs houses audited"},
	{"id": "coalition_dinner", "signal": "governing_overhead", "label": "Dine with the coalition whips", "domain": "institutions",
		"body": "Sort out grievances before they reach the floor.", "currency": "pc", "cost": 3.0, "cooldown": 4,
		"coalition": 0.02, "result": "whips met"},
	{"id": "price_watch", "signal": "real_income_loss", "label": "Announce a price watch", "domain": "people",
		"body": "Publish the price of staples, shop by shop.", "currency": "pc", "cost": 4.0, "cooldown": 5,
		"modifier": ["approval_bias", "Price watch", 0.008, 3], "result": "prices published"},
	{"id": "answer_affront", "signal": "foreign_affront", "label": "Answer {actor} in public", "domain": "events",
		"body": "Answer the latest pressure from abroad.", "currency": "pc", "cost": 4.0, "cooldown": 3,
		"modifier": ["approval_bias", "Public reply", 0.01, 2], "result": "reply delivered"},
	{"id": "flashpoint_visit", "signal": "regional_flashpoint", "label": "Go to {region} before it spreads", "domain": "events",
		"body": "Go and stand in the square while tempers run high.", "currency": "pc", "cost": 6.0, "cooldown": 4,
		"pick": ["pressure", true], "region": {"pressure": -0.08}, "result": "{region} calmer"},
	{"id": "sell_the_law", "signal": "new_law", "label": "Take {law} on the road", "domain": "events",
		"body": "Explain the new law in the places that will feel it.", "currency": "pc", "cost": 4.0, "cooldown": 3,
		"modifier": ["approval_bias", "Selling the law", 0.012, 2], "result": "law explained"},
]


static func definition(id: String) -> Dictionary:
	for d in DEFINITIONS:
		if d["id"] == id:
			return d
	return {}


static func _cost(state: GameState, d: Dictionary) -> Dictionary:
	if not state.player.in_government:
		return {"currency": "pc", "cost": OPPOSITION_COST}
	if d["currency"] == "ministry":
		return {"currency": "ministry", "portfolio": d["portfolio"], "added_load": d["added_load"]}
	return {"currency": "pc", "cost": d["cost"]}


static func reason(state: GameState, id: String) -> String:
	var d := definition(id)
	if d.is_empty():
		return "Unknown move."
	var last := int(state.campaign_meta.get(COOLDOWN_KEY, {}).get(id, -9999))
	if state.turn - last < int(d["cooldown"]):
		return "Possible again in %d month(s)." % (int(d["cooldown"]) - (state.turn - last))
	var c := _cost(state, d)
	if c["currency"] == "ministry":
		return MinistryGate.reason(state, String(c["portfolio"]), float(c["added_load"]))
	if state.player.political_capital < float(c["cost"]):
		return "Requires %.0f political capital." % float(c["cost"])
	return ""


## The move as the player's side says it: in opposition it is a campaign.
static func label(state: GameState, d: Dictionary) -> String:
	return _named(state, d, String(d["label"]) if state.player.in_government else "Campaign: %s" % String(d["label"]).to_lower())


static func offered(state: GameState) -> Array:
	var signals := all_signals(state)
	var out: Array = []
	for d in _picks(state, signals):
		var row := {"id": d["id"], "problem": d["signal"], "severity": float(signals[d["signal"]]),
			"label": label(state, d),
			"body": d["body"], "cooldown_months": d["cooldown"], "eligible": true, "disabled_reason": "",
			"effects_preview": preview(state, d["id"])}
		row.merge(_cost(state, d))
		out.append(row)
	return out


static func take(state: GameState, id: String, any := false) -> Dictionary:
	var r := reason(state, id)
	if r == "" and not any and not offered(state).any(func(o): return o["id"] == id):
		r = "That move is not on offer this month."
	if r != "":
		return {"ok": false, "error": r}
	var d := definition(id)
	var c := _cost(state, d)
	if c["currency"] == "ministry":
		MinistryGate.commit(state, String(c["portfolio"]), float(c["added_load"]), 2)
	else:
		state.player.political_capital -= float(c["cost"])
	# L10: in opposition the move stakes a claim on its problem.
	OppositionSim.note_claim(state, String(d["signal"]))
	var due := state.day_index + report_delay_days(id, state.turn)
	Agenda.schedule(state, due, "move_reports", {"id": id, "gov": state.player.in_government,
		"label": "%s reports" % label(state, d)})
	var taken: Array = state.campaign_meta.get("moves_taken", [])
	taken.append({"id": id, "label": label(state, d), "report_day_index": due,
		"report_date": Agenda.date_text(state, due), "result": ""})
	state.campaign_meta["moves_taken"] = taken
	var cooldowns: Dictionary = state.campaign_meta.get(COOLDOWN_KEY, {})
	cooldowns[id] = state.turn
	state.campaign_meta[COOLDOWN_KEY] = cooldowns
	return {"ok": true, "message": "%s; reports %s." % [label(state, d), Agenda.date_text(state, due)]}


## Deterministic, so a player's click never draws from the campaign's RNG.
static func report_delay_days(id: String, turn: int) -> int:
	return 3 + absi(hash("%s:%d" % [id, turn])) % 5


## The move_reports beat: the effect lands, and the row records the result.
static func report(state: GameState, data: Dictionary) -> String:
	var id := String(data.get("id", ""))
	var result := "campaign credibility up"
	if state.player.in_government != bool(data.get("gov", true)):
		result = "overtaken by events"
	elif bool(data.get("gov", true)):
		result = _apply(state, id)
	else:
		OppositionSim.shift_credibility(state, OPPOSITION_CREDIBILITY)
	if result.length() > MAX_RESULT:
		result = result.left(MAX_RESULT - 1) + "…"
	for row in state.campaign_meta.get("moves_taken", []):
		if String(row["id"]) == id and String(row["result"]) == "":
			row["result"] = result
			break
	return "%s: %s." % [label(state, definition(id)), result]


static func _worst_region(state: GameState, field: String, highest: bool) -> RegionState:
	var pick: RegionState = null
	for id in state.regions:
		var r: RegionState = state.regions[id]
		if r.control == "separatist":
			continue
		if pick == null:
			pick = r
		elif highest and float(r.get(field)) > float(pick.get(field)):
			pick = r
		elif not highest and float(r.get(field)) < float(pick.get(field)):
			pick = r
	return pick


static func _modifier(state: GameState, id: String, source: String, target: String, magnitude: float, hold: int) -> void:
	var m := Modifier.new()
	m.id = "%s_%d" % [id, state.turn]
	m.source = source
	m.target = target
	m.magnitude = magnitude
	m.ramp_duration = 1
	m.hold_duration = hold
	m.decay_duration = 2
	m.source_id = "monthly_move"
	state.modifiers.append(m)


static func _apply(state: GameState, id: String) -> String:
	match id:
		"regional_tour":
			var r := _worst_region(state, "unemployment", true)
			if r != null:
				r.pressure = clampf(r.pressure + FX["tour_pressure"], 0.0, 1.0)
				r.unemployment = clampf(r.unemployment + FX["tour_jobs"], 0.0, 1.0)
				r.development = clampf(r.development + FX["tour_development"], 0.0, 1.0)
				RegionsSim.add_focus(state, r.id, "jobs", FOCUS_JOBS, FOCUS_JOBS_CAP, FOCUS_MONTHS)
				return "pressure eased in %s" % _region_name(r.id)
		"prefects_conference":
			var r := _worst_region(state, "state_reach", false)
			if r != null:
				r.state_reach = clampf(r.state_reach + FX["prefects_reach"], 0.0, 1.0)
				RegionsSim.add_focus(state, r.id, "reach", FOCUS_REACH, FOCUS_REACH_CAP, FOCUS_MONTHS)
				return "reach up in %s" % _region_name(r.id)
		"ministry_review":
			var worst: MinistryState = null
			for m in state.ministries.values():
				if worst == null or (m as MinistryState).backlog > worst.backlog:
					worst = m
			if worst != null:
				worst.backlog = maxf(0.0, worst.backlog + FX["review_backlog"])
				worst.delivery = minf(1.0, worst.delivery + FX["review_delivery"])
				return "backlog cut in %s" % worst.portfolio
		"market_statement":
			_modifier(state, id, "Market statement", "inflation", FX["market_inflation"], FX["market_hold"])
			return "price talk calmed"
		"farm_unions":
			var f := EffectBundle.resolve_faction(state, "@agrarian")
			if f != null:
				CauseLedger.shift(state, f, "loyalty", FX["farm_loyalty"], CauseLedger.cause("gave", "farm_move", id))
				return "farm unions warmer"
			return "no effect"
		"hardship_visit":
			_modifier(state, id, "Hardship visit", "approval_bias", FX["hardship_approval"], FX["hardship_hold"])
			return "households heard"
		"spending_review":
			_modifier(state, id, "Spending review", "budget_expenditure", FX["spending_cut"], FX["spending_hold"])
			return "spending trimmed"
		"employers_round_table":
			var f := EffectBundle.resolve_faction(state, "@business")
			if f != null:
				CauseLedger.shift(state, f, "loyalty", FX["employers_loyalty"], CauseLedger.cause("gave", "employers_move", id))
			_modifier(state, id, "Employers' round table", "gdp_growth", FX["employers_growth"], FX["employers_hold"])
			return "firms more willing"
	if definition(id).has("result"):
		return _apply_data(state, definition(id))
	return "no effect"


static func _region_name(id: String) -> String:
	var profiles: Dictionary = ContentRepository.load_all().get("catalogs", {}).get("regions_and_programs", {}).get("region_profiles", {})
	return String(profiles.get(id, {}).get("name", id.capitalize()))


## Things that just happened, as 0..1 signals, so a month's news brings its own move.
static func event_signals(state: GameState) -> Dictionary:
	var r := _worst_region(state, "pressure", true)
	var flashpoint := 0.0 if r == null or r.pressure < FLASHPOINT else 0.6 + r.pressure - FLASHPOINT
	return {"foreign_affront": 0.9 if _recent_actor(state) != "" else 0.0,
		"regional_flashpoint": clampf(flashpoint, 0.0, 1.0),
		"new_law": 0.8 if _recent_law(state) != "" else 0.0}


static func all_signals(state: GameState) -> Dictionary:
	var out := ReformSim.signals(state)
	out.merge(event_signals(state))
	return out


static func _recent_actor(state: GameState) -> String:
	if state.foreign == null or state.foreign.hostile_log.is_empty():
		return ""
	var last: Dictionary = state.foreign.hostile_log.back()
	return String(last["actor"]) if state.turn - int(last["turn"]) <= EVENT_MEMORY else ""


static func _recent_law(state: GameState) -> String:
	if state.enacted_laws.is_empty():
		return ""
	var law: Law = state.enacted_laws.back()
	return law.name if state.turn - law.enacted_turn <= EVENT_MEMORY else ""


static func _freshness(state: GameState, id: String) -> float:
	var shown: Dictionary = state.campaign_meta.get(SHOWN_KEY, {})
	if not shown.has(id):
		return 0.0
	return FRESHNESS * maxf(0.0, 1.0 - float(state.turn - int(shown[id])) / FRESH_MONTHS)


static func _outranks(score: float, id: String, other_score: float, other_id: String) -> bool:
	return score > other_score or (score == other_score and id < other_id)


## The best takeable move of each domain, so one kind of problem cannot fill the row.
static func _picks(state: GameState, signals: Dictionary) -> Array:
	var best := {}
	for d in DEFINITIONS:
		if float(signals.get(d["signal"], 0.0)) < MIN_SIGNAL or reason(state, d["id"]) != "":
			continue
		var score := float(signals[d["signal"]]) - _freshness(state, d["id"])
		var domain := _domain(d)
		if not best.has(domain) or _outranks(score, d["id"], best[domain][0], best[domain][1]["id"]):
			best[domain] = [score, d]
	var rows: Array = best.values()
	rows.sort_custom(func(a, b): return _outranks(a[0], a[1]["id"], b[0], b[1]["id"]))
	return rows.slice(0, OFFERED).map(func(row): return row[1])


static func _domain(d: Dictionary) -> String:
	return String(d["domain"] if d.has("domain") else DOMAINS[d["id"]])


## Monthly, at the close: what was on the desk rests a while.
static func note_shown(state: GameState) -> void:
	var shown: Dictionary = state.campaign_meta.get(SHOWN_KEY, {})
	for o in offered(state):
		shown[String(o["id"])] = state.turn
	state.campaign_meta[SHOWN_KEY] = shown


static func _named(state: GameState, d: Dictionary, text: String) -> String:
	var out := text
	if out.contains("{region}"):
		var pick: Array = d.get("pick", ["unemployment", true])
		var r := _worst_region(state, String(pick[0]), bool(pick[1]))
		out = out.replace("{region}", _region_name(r.id) if r != null else "the regions")
	if out.contains("{actor}"):
		out = out.replace("{actor}", OptionPreview._country_name(state, _recent_actor(state)))
	return out.replace("{law}", _recent_law(state)) if out.contains("{law}") else out


const REGION_FIELDS := {"pressure": ["unrest", -1, "%+.0f"], "state_reach": ["state reach", 1, "%+.0f"],
	"unemployment": ["unemployment", -1, "%+.1f pts"], "development": ["development", 1, "%+.0f"]}
const MODIFIER_ROWS := {"budget_expenditure": ["Spending", -1], "gdp_growth": ["Growth", 1], "approval_bias": ["Approval", 1]}


static func _apply_data(state: GameState, d: Dictionary) -> String:
	if d.has("region"):
		var r := _worst_region(state, String(d["pick"][0]), bool(d["pick"][1]))
		if r == null:
			return "no effect"
		var text := _named(state, d, String(d["result"]))
		for field in d["region"]:
			r.set(field, clampf(float(r.get(field)) + float(d["region"][field]), 0.0, 1.0))
		return text
	if d.has("modifier"):
		var m: Array = d["modifier"]
		_modifier(state, String(d["id"]), String(m[1]), String(m[0]), float(m[2]), int(m[3]))
	if d.has("capacity"):
		state.country.bureaucratic_capacity = clampf(state.country.bureaucratic_capacity + float(d["capacity"]), 0.0, 1.0)
		# The month close rebuilds capacity from its base and modifiers, so the
		# move lasts as a modifier over its cooldown (review S4).
		_modifier(state, String(d["id"]), String(d["label"]), "bureaucratic_capacity", float(d["capacity"]), int(d.get("cooldown", 1)))
	if d.has("coalition"):
		for f in state.country.factions:
			if f.in_coalition:
				CauseLedger.shift(state, f, "loyalty", float(d["coalition"]), CauseLedger.cause("gave", "coalition_move", String(d["id"])))
	return String(d["result"])


static func _preview_data(state: GameState, d: Dictionary) -> Array:
	var out: Array = []
	if d.has("region"):
		var r := _worst_region(state, String(d["pick"][0]), bool(d["pick"][1]))
		if r == null:
			return out
		for field in d["region"]:
			var v := float(d["region"][field])
			var spec: Array = REGION_FIELDS[field]
			out.append({"text": ("%s %s " + String(spec[2])) % [_region_name(r.id), spec[0], v * 100.0], "tone": int(signf(v)) * int(spec[1])})
	if d.has("modifier"):
		var m: Array = d["modifier"]
		var size := "%+.0f M" % float(m[2]) if String(m[0]) == "budget_expenditure" else "%+.1f pts" % (float(m[2]) * 100.0)
		out.append({"text": "%s %s for %d months" % [MODIFIER_ROWS[m[0]][0], size, 1 + int(m[3]) + 2], "tone": int(signf(float(m[2]))) * int(MODIFIER_ROWS[m[0]][1])})
	if d.has("capacity"):
		out.append({"text": "State capacity %+.0f" % (float(d["capacity"]) * 100.0), "tone": 1})
	if d.has("coalition"):
		out.append({"text": "Coalition loyalty %+.0f" % (float(d["coalition"]) * 100.0), "tone": 1})
	return out


## A figure each move changes directly, for tests and previews.
static func effect_probe(state: GameState, id: String) -> Variant:
	match id:
		"regional_tour":
			var r := _worst_region(state, "unemployment", true)
			return r.pressure if r != null else 0.0
		"prefects_conference":
			var total := 0.0
			for rid in state.regions:
				total += (state.regions[rid] as RegionState).state_reach
			return total
		"ministry_review":
			var total := 0.0
			for m in state.ministries.values():
				total += (m as MinistryState).delivery - (m as MinistryState).backlog
			return total
		"farm_unions":
			var f := EffectBundle.resolve_faction(state, "@agrarian")
			return f.loyalty if f != null else 0.0
		"employers_round_table":
			var f := EffectBundle.resolve_faction(state, "@business")
			return f.loyalty if f != null else 0.0
	var d := definition(id)
	if d.has("region"):
		var total := 0.0
		for rid in state.regions:
			for field in d["region"]:
				total += float((state.regions[rid] as RegionState).get(field))
		return total
	if d.has("capacity"):
		return state.country.bureaucratic_capacity
	if d.has("coalition"):
		return state.country.factions.reduce(func(a, f): return a + f.loyalty, 0.0)
	return state.modifiers.size()


## Snapshot contract: this month's offered moves.
static func read_model(state: GameState) -> Array:
	return offered(state)


## Snapshot contract: why nothing is on offer, in under 40 characters; "" when
## there are moves.
static func empty_reason(state: GameState) -> String:
	if not offered(state).is_empty():
		return ""
	var signals := all_signals(state)
	var short_of_capital := false
	var soonest := 0
	for d in DEFINITIONS:
		if float(signals.get(d["signal"], 0.0)) < MIN_SIGNAL:
			continue
		var r := reason(state, d["id"])
		if r.contains("political capital"):
			short_of_capital = true
		elif r.begins_with("Possible again"):
			var left := int(d["cooldown"]) - (state.turn - int(state.campaign_meta[COOLDOWN_KEY][d["id"]]))
			soonest = left if soonest == 0 else mini(soonest, left)
	if short_of_capital and soonest > 0:
		return "No capital left; next move in %d mo." % soonest
	if short_of_capital:
		return "No capital left for a move."
	if soonest > 0:
		return "Moves resting; next in %d mo." % soonest
	return "Ministries at full stretch." if signals.values().any(func(v): return float(v) >= MIN_SIGNAL) else "No pressing problem this month."


## Hover rows [{text, tone}]: what the move will change when it reports.
static func preview(state: GameState, id: String) -> Array:
	if not state.player.in_government:
		return [{"text": "Campaign credibility %+.0f" % (OPPOSITION_CREDIBILITY * 100.0), "tone": 1}]
	var mod := func(label: String, v: float, hold: int, rise: int) -> Dictionary:
		var size := "%+.0f M" % v if label == "Spending" else "%+.1f pts" % (v * 100.0)
		return {"text": "%s %s for %d months" % [label, size, 1 + hold + 2], "tone": rise * int(signf(v))}
	match id:
		"regional_tour":
			var r := _worst_region(state, "unemployment", true)
			if r == null:
				return []
			var n := _region_name(r.id)
			return [{"text": "%s unemployment %+.1f pts" % [n, FX["tour_jobs"] * 100.0], "tone": 1},
				{"text": "%s unrest %+.0f" % [n, FX["tour_pressure"] * 100.0], "tone": 1},
				{"text": "%s development %+.0f" % [n, FX["tour_development"] * 100.0], "tone": 1}]
		"prefects_conference":
			var r := _worst_region(state, "state_reach", false)
			return [] if r == null else [{"text": "%s state reach %+.0f" % [_region_name(r.id), FX["prefects_reach"] * 100.0], "tone": 1}]
		"ministry_review":
			return [{"text": "Backlog %+.1f in the most backlogged ministry" % FX["review_backlog"], "tone": 1},
				{"text": "Its delivery %+.0f" % (FX["review_delivery"] * 100.0), "tone": 1}]
		"market_statement":
			return [mod.call("Inflation", FX["market_inflation"], FX["market_hold"], -1)]
		"farm_unions":
			var f := EffectBundle.resolve_faction(state, "@agrarian")
			return [] if f == null else [{"text": "%s loyalty %+.0f" % [f.name, FX["farm_loyalty"] * 100.0], "tone": 1}]
		"hardship_visit":
			return [mod.call("Approval", FX["hardship_approval"], FX["hardship_hold"], 1)]
		"spending_review":
			return [mod.call("Spending", FX["spending_cut"], FX["spending_hold"], -1)]
		"employers_round_table":
			var out: Array = [mod.call("Growth", FX["employers_growth"], FX["employers_hold"], 1)]
			var f := EffectBundle.resolve_faction(state, "@business")
			if f != null:
				out.append({"text": "%s loyalty %+.0f" % [f.name, FX["employers_loyalty"] * 100.0], "tone": 1})
			return out
	return _preview_data(state, definition(id))
