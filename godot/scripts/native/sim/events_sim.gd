class_name EventsSim
extends RefCounted


const QUIET_OPENING_MONTHS := 2
const MAX_PENDING := 3
const DECISION_WINDOW_MONTHS := 2
const DEFAULT_DEADLINE_DAYS := 30
const FIRST_ARRIVAL_DAY := 4
const ARRIVAL_GAP_DAYS := 4
## Avoids "the same issues for 3 years". An ordinary story waits this long to
## return; arc beats with a shorter authored cooldown keep their own pacing.
const REPEAT_FLOOR_MONTHS := 30
const ARC_COOLDOWN_BELOW := 12


const TARGET_KEYS := ["__coolest__", "__most_hostile__", "__rival__", "__western__",
	"__union_anchor__", "__in_civil_war__", "__fragile__", "__concert_foe__", "__warmest__", "__leader__"]

const KNOWN_CONDITIONS := ["always", "never", "has_serious_grievance", "any_cool_relation",
	"any_bad_relation", "any_disloyal_minister", "has_opposition", "has_active_trade",
	"fiscal_strain", "price_or_debt_alarm", "labour_pressure", "high_unemployment",
	"budget_surplus", "weak_state", "has_active_law", "neighbour_in_civil_war",
	"shaky_government", "out_of_office", "own_party_seated_in_opposition", "restless_own_party", "has_clause_law", "land_claims_waiting"]


static func catalog() -> Array:
	var content: Dictionary = ContentRepository.load_all()
	var events: Variant = content.get("catalogs", {}).get("events", {}).get("events", [])
	return events if events is Array else []


static var _by_id: Dictionary = {}


static func event_by_id(event_id: String) -> Dictionary:
	if _by_id.is_empty():
		for e in catalog():
			_by_id[String(e.get("id", ""))] = e
	return _by_id.get(event_id, {})


static func option_by_id(event: Dictionary, option_id: String) -> Dictionary:
	for o in event.get("options", []):
		if String(o.get("id", "")) == option_id:
			return o
	return {}


## The one gate every arrival passes (draw, released follow-up, landing beat).
## Once the state has retaken Vetrenka, no Vetrenka story can arrive again.
static func arc_closed(state: GameState, event: Dictionary) -> bool:
	return String(event.get("id", "")).begins_with("vetrenka_") \
		and String(state.campaign_meta.get("vetrenka_status", "")) == "retaken"


static func is_playable(event: Dictionary) -> bool:
	var condition := String(event.get("condition", ""))
	if event.is_empty() or not (condition in KNOWN_CONDITIONS or condition in Arcs.CONDITIONS or condition in ForeignArcs.CONDITIONS
			or condition in RegionDecisions.CONDITIONS):
		return false
	for o in event.get("options", []):
		var handler: Variant = o.get("on_apply", null)
		if handler != null and not Arcs.has_handler(String(handler)):
			return false
	return option_by_id(event, String(event.get("default_option_id", ""))).size() > 0


static func unplayable_events() -> Array[String]:
	var out: Array[String] = []
	for e in catalog():
		if not is_playable(e):
			out.append(String(e["id"]))
	return out


static func condition_met(state: GameState, rule_id: String) -> bool:
	var econ := state.country.economy
	match rule_id:
		"always":
			return true
		"never":
			return false
		"has_serious_grievance":
			for f in state.country.factions:
				for g in f.grievances:
					if g.severity >= EventSubject.SERIOUS_GRIEVANCE:
						return true
			return false
		"any_cool_relation":
			return _worst_relation(state, 0.3) != ""
		"any_bad_relation":
			return _worst_relation(state, -0.3) != ""
		"any_disloyal_minister":
			for m in state.ministers:
				if m.loyalty < 0.5:
					return true
			return false
		"has_opposition":
			for f in state.country.factions:
				if not f.in_coalition:
					return true
			return false
		"has_active_trade":
			for rel in state.country.relations.values():
				if (rel as Country.BilateralRelation).trade_volume > 500.0:
					return true
			return false
		"fiscal_strain":
			return econ.public_debt_pct > 0.70 or econ.inflation > 0.08
		"price_or_debt_alarm":
			return econ.inflation > 0.05 or econ.public_debt_pct > 0.60
		"labour_pressure":
			return econ.unemployment > 0.13 or econ.inflation > 0.09
		"high_unemployment":
			return econ.unemployment > 0.09
		"budget_surplus":
			return econ.budget.balance() > 300.0
		"weak_state":
			return state.country.bureaucratic_capacity < 0.6
		"has_active_law":
			return not state.enacted_laws.is_empty()
		"has_clause_law":
			return state.enacted_laws.any(func(l: Law) -> bool: return not l.clause_ids.is_empty())
		"land_claims_waiting":
			return not EventSubject.land_claims(state).is_empty()
		"neighbour_in_civil_war":
			for c in state.world:
				if c.in_civil_war:
					return true
			return false
		"shaky_government":
			return state.stability_value < 0.5
		"out_of_office":
			return not state.player.in_government
		"own_party_seated_in_opposition":
			var party := _own_party(state)
			return not state.player.in_government and party != null and party.seats > 0
		"restless_own_party":
			var party := _own_party(state)
			if party == null:
				return false
			var dom := party.dominant_wing()
			return dom != null and dom.loyalty < 0.35
	return Arcs.condition_met(state, rule_id)


static func _own_party(state: GameState) -> Faction:
	for f in state.country.factions:
		if f.id == state.player.faction_id:
			return f
	return null


static func _worst_relation(state: GameState, below: float) -> String:
	var worst := ""
	var worst_score := below
	var keys := state.country.relations.keys()
	keys.sort()
	for key in keys:
		var rel: Country.BilateralRelation = state.country.relations[key]
		if rel.score < worst_score:
			worst = String(key)
			worst_score = rel.score
	return worst


static func audience_ok(state: GameState, event: Dictionary) -> bool:
	match String(event.get("audience", "government")):
		"government":
			return state.player.in_government
		"opposition":
			return not state.player.in_government
	return true


static func gate_reason(state: GameState, option: Dictionary, target := "") -> String:
	var gate: Variant = option.get("requires", null)
	if not (gate is Dictionary):
		return ""
	if gate.has("background") and String(state.campaign_meta.get("background", "")) != String(gate["background"]):
		return "Only open to a leader with the %s background." % String(gate["background"]).replace("_", " ")
	if gate.has("player_social_at_most") and state.player.ideology_social > float(gate["player_social_at_most"]):
		return "Only a markedly authoritarian leader would order this."
	return ForeignArcs.gate_reason(state, gate, target)


## At the close: this month's arrivals and follow-ups become dated beats.
static func monthly(state: GameState) -> Array[String]:
	var taken: Array = []
	_schedule_follow_ups(state, taken)
	_maybe_schedule_arrival(state, taken)
	ApproachSim.monthly(state, taken)
	return []


static func is_major(event: Dictionary) -> bool:
	return bool(event.get("major", false))


## Daily: anything past its deadline day settles by default.
static func lapse_due(state: GameState) -> Array[String]:
	var notes: Array[String] = []
	for situation in state.pending_situations.duplicate():
		if state.day_index <= situation.deadline_day_index:
			continue
		var event := event_by_id(situation.event_id)
		if not audience_ok(state, event):
			continue
		var option := option_by_id(event, String(event.get("default_option_id", "")))
		state.pending_situations.erase(situation)
		if option.is_empty():
			continue
		charge_answer(state, event, option)
		var line := apply_option(state, event, option, situation, true)
		var title := worded(state, event, "title", situation.target_country_id, situation.subject)
		var lapse_line := "Left undecided, %s was settled by default: %s." % [
			title, String(option.get("label", ""))]
		Voice.record(state, "situation_lapsed", {"title": title,
			"option": String(option.get("label", ""))}, lapse_line)
		notes.append(lapse_line)
		if line != "":
			notes.append(line)
	return notes


## Office changed hands: the old side's open situations go with it, unpaid,
## and its unlanded arrivals are cancelled. Follow-up chains wait as before.
static func retire_off_side(state: GameState) -> void:
	state.pending_situations.assign(state.pending_situations.filter(
		func(s): return audience_ok(state, event_by_id(s.event_id))))
	var beats := Agenda._beats(state).filter(func(b):
		if String(b["kind"]) != "situation_arrives":
			return true
		var id := String((b["data"] as Dictionary).get("event_id", ""))
		if audience_ok(state, event_by_id(id)):
			return true
		state.event_fire_history.erase(id)
		return false)
	state.campaign_meta[Agenda.KEY] = beats


## Every trigger routes here: its beat is dated at once, never at the next close.
## Due now: 1-3 days on, offset hashed (no RNG). Due later: the same day of the
## month that many calendar months on, clamped to that month's length.
static func queue(state: GameState, event_id: String, due_turn: int, target: String, subject := {}) -> void:
	var day := state.day_index + 1 + absi(hash("%s:%d" % [event_id, state.day_index])) % 3
	if due_turn > state.turn:
		day = months_ahead(state, due_turn - state.turn)
	Agenda.schedule(state, day, "follow_up", _with_subject({"event_id": event_id, "target_country_id": target, "follows_on": true}, subject))


## A follow-up row or beat, with its subject only when it has one, so rows
## from stories without a subject keep their old shape.
static func _with_subject(row: Dictionary, subject: Variant) -> Dictionary:
	if subject is Dictionary and not (subject as Dictionary).is_empty():
		row["subject"] = (subject as Dictionary).duplicate(true)
	return row


static func months_ahead(state: GameState, months: int) -> int:
	var day_index := state.day_index - state.day
	var y := state.year
	var m := state.month
	for _i in range(months):
		day_index += Calendar.days_in_month(y, m)
		m += 1
		if m > 12:
			m = 1
			y += 1
	return day_index + mini(state.day, Calendar.days_in_month(y, m))



static func _schedule_follow_ups(state: GameState, taken: Array) -> void:
	for row in state.scheduled_events.duplicate():
		if int(row.get("due_turn", 0)) > state.turn:
			continue
		var event := event_by_id(String(row.get("event_id", "")))
		if not is_playable(event) or arc_closed(state, event):
			state.scheduled_events.erase(row)
			continue
		if event.has("stale_after") and state.turn > int(row.get("due_turn", 0)) + int(event["stale_after"]):
			state.scheduled_events.erase(row)
			continue
		if not audience_ok(state, event) or _is_pending(state, event["id"]):
			continue
		state.scheduled_events.erase(row)
		Agenda.schedule(state, _draw_day(state, taken), "follow_up", _with_subject({"event_id": String(event["id"]),
			"target_country_id": String(row.get("target_country_id", "")), "follows_on": true}, row.get("subject", {})))


static func _maybe_schedule_arrival(state: GameState, taken: Array) -> void:
	if state.turn <= QUIET_OPENING_MONTHS or state.pending_situations.size() >= MAX_PENDING:
		return
	var candidates := draw_pool(state)
	var none_chance := 1.0
	for c in candidates:
		none_chance *= (1.0 - float(c[1]))
	if candidates.is_empty():
		return
	if state.rng.next_float() >= 1.0 - none_chance:
		return
	var total := 0.0
	for c in candidates:
		total += float(c[1])
	var pick := state.rng.next_float() * total
	var picked: Dictionary = candidates[-1][0]
	for c in candidates:
		pick -= float(c[1])
		if pick <= 0.0:
			picked = c[0]
			break
	if picked.has("approach"):
		return
	# Recorded now so the same event is not drawn again before it lands.
	state.event_fire_history[String(picked["id"])] = state.turn
	Agenda.schedule(state, _draw_day(state, taken), "situation_arrives",
		{"event_id": String(picked["id"]), "target_country_id": "", "follows_on": false})


## What the monthly draw weighs. A foreign story now told by a leader keeps its
## place, so the desk does not fill with domestic trouble in its stead.
static func draw_pool(state: GameState) -> Array:
	var out: Array = []
	for event in catalog():
		if not event.get("approach", {}).has("want") and _eligible(state, event):
			out.append([event, PolicyConsequences.event_chance(state, event)])
	return out


static func _draw_day(state: GameState, taken: Array) -> int:
	var last := Calendar.days_in_month(state.year, state.month)
	var day := _spaced_day(FIRST_ARRIVAL_DAY + state.rng.choose_index(maxi(1, last - FIRST_ARRIVAL_DAY + 1)), last, taken)
	taken.append(day)
	return Agenda.day_of_month(state, day)


## A drawn day moved forward, then back from the month's end, to keep the gap.
static func _spaced_day(day: int, last: int, taken: Array) -> int:
	var clash := func(d: int) -> bool: return taken.any(func(t): return absi(int(t) - d) < ARRIVAL_GAP_DAYS)
	while clash.call(day) and day <= last:
		day += ARRIVAL_GAP_DAYS
	day = mini(day, last)
	if clash.call(day):
		for d in range(last, FIRST_ARRIVAL_DAY - 1, -1):
			if not clash.call(d):
				return d
	return day


## A situation_arrives or follow_up beat. A follow-up that cannot land yet
## goes back to scheduled_events so the next close tries again.
static func arrive_beat(state: GameState, data: Dictionary) -> Dictionary:
	var event := event_by_id(String(data.get("event_id", "")))
	if not is_playable(event) or arc_closed(state, event):
		return {"line": "", "major": false}
	var subject: Dictionary = data.get("subject", {}) if data.get("subject") is Dictionary else {}
	if subject.is_empty():
		subject = EventSubject.pick(state, event, String(data.get("target_country_id", "")))
	if (subject.is_empty() and EventSubject.needs(event)) or EventSubject.gone(state, subject):
		# Nobody to name (no law carries a clause), or the named minister has left: it does not land.
		if int(state.event_fire_history.get(String(event["id"]), -99)) in [state.turn, state.turn - 1]:
			state.event_fire_history.erase(String(event["id"]))
		return {"line": "", "major": false}
	if not audience_ok(state, event) or state.pending_situations.any(func(s): return s.event_id == String(event["id"])):
		if bool(data.get("follows_on", false)):
			state.scheduled_events.append(_with_subject({"event_id": String(event["id"]), "due_turn": state.turn,
				"target_country_id": String(data.get("target_country_id", ""))}, data.get("subject", {})))
		elif int(state.event_fire_history.get(String(event["id"]), -99)) in [state.turn, state.turn - 1]:
			# The draw stamped it at the close; a dropped arrival must not use up the cooldown.
			state.event_fire_history.erase(String(event["id"]))
		return {"line": "", "major": false}
	if bool(event.get("report", false)):
		return {"line": report(state, event, String(data.get("target_country_id", "")), subject), "major": is_major(event)}
	var notes: Array[String] = []
	_arrive(state, event, String(data.get("target_country_id", "")), notes, bool(data.get("follows_on", false)), subject)
	return {"line": notes[0] if not notes.is_empty() else "", "major": is_major(event)}


static func _eligible(state: GameState, event: Dictionary) -> bool:
	var id := String(event.get("id", ""))
	if float(event.get("chance", 0.0)) <= 0.0 or not is_playable(event) or arc_closed(state, event) \
			or not audience_ok(state, event):
		return false
	if _is_pending(state, id):
		return false
	if state.event_fire_history.has(id):
		if bool(event.get("once", false)):
			return false
		var cooldown := int(event.get("cooldown", 0))
		if cooldown >= ARC_COOLDOWN_BELOW:
			cooldown = maxi(cooldown, REPEAT_FLOOR_MONTHS)
		if state.turn - int(state.event_fire_history[id]) < cooldown:
			return false
	if state.campaign_meta.get("country_id", "ardenia") != "ardenia" \
			and id in ContentRepository.load_all().get("catalogs", {}).get("events", {}).get("ardenia_only_events", []):
		return false
	return condition_met(state, String(event.get("condition", "never")))


static func _is_pending(state: GameState, event_id: String) -> bool:
	for s in state.pending_situations:
		if s.event_id == event_id:
			return true
	return Agenda.has_kind(state, "situation_arrives", "event_id", event_id) \
		or Agenda.has_kind(state, "follow_up", "event_id", event_id)


static func worded(state: GameState, event: Dictionary, field: String, target: String, subject := {}) -> String:
	return filled(state, event, String(event.get(field, "")), target, subject)


## A text of `event` (its own or an option's) with its subject and, for an
## approach, its speaker filled in. Anything the player reads comes through here.
static func filled(state: GameState, event: Dictionary, raw: String, target: String, subject := {}) -> String:
	var text := raw.format(EventSubject.fields(subject))
	if not event.has("approach"):
		return text
	var leader := LeaderSim.leader_for(state, event, target)
	var c := state.world_country(String(leader.get("country_id", target)))
	return text.format({"leader": leader.get("name", ""), "country": "" if c == null else c.name})


static func _arrive(state: GameState, event: Dictionary, target: String, notes: Array[String],
		follows_on := false, subject: Variant = {}) -> void:
	var situation := Situation.new()
	situation.event_id = String(event["id"])
	situation.arrived_turn = state.turn
	situation.deadline_day_index = state.day_index + int(event.get("deadline_days", DEFAULT_DEADLINE_DAYS))
	situation.target_country_id = target if target != "" else _diplomatic_target(state, event)
	var carried: Dictionary = subject if subject is Dictionary else {}
	situation.subject = carried.duplicate(true) if not carried.is_empty() else EventSubject.pick(state, event, situation.target_country_id)
	state.pending_situations.append(situation)
	state.event_fire_history[situation.event_id] = state.turn
	var title := worded(state, event, "title", situation.target_country_id, situation.subject)
	var line := ("Following on from an earlier decision: %s needs a decision." if follows_on
		else "A new situation needs a decision: %s.") % title
	Voice.record(state, "situation", {"title": title, "category": String(event.get("category", ""))}, line)
	notes.append(line)


## An outcome with nothing left to decide (event audit: no one-button
## situations). It takes effect as it lands and is told as news.
static func report(state: GameState, event: Dictionary, target: String, subject: Dictionary) -> String:
	var situation := Situation.new()
	situation.event_id = String(event["id"])
	situation.arrived_turn = state.turn
	situation.target_country_id = target
	situation.subject = subject
	state.event_fire_history[situation.event_id] = state.turn
	var title := worded(state, event, "title", target, subject)
	Voice.record(state, "report", {"title": title, "category": String(event.get("category", ""))},
		"%s: %s" % [title, worded(state, event, "description", target, subject)])
	var note := apply_option(state, event, option_by_id(event, String(event.get("default_option_id", ""))), situation, false)
	return title if note == "" else "%s: %s" % [title, note]


static func _diplomatic_target(state: GameState, event: Dictionary) -> String:
	if event.has("target"):
		return ForeignArcs.resolve_target(state, String(event["target"]))
	for o in event.get("options", []):
		for key in o.get("relation_deltas", {}):
			if String(key) in ["__coolest__", "__most_hostile__"]:
				return _worst_relation(state, INF)
	return ""


static func apply_option(state: GameState, event: Dictionary, option: Dictionary,
		situation: Situation, lapsed: bool) -> String:
	var event_id := String(event.get("id", ""))
	var title := worded(state, event, "title", situation.target_country_id, situation.subject)
	EffectBundle.apply(state, option.get("effects", {}), title if title != "" else event_id, "event:" + event_id, false)
	var deltas: Dictionary = option.get("relation_deltas", {})
	for key in deltas:
		var country_id := situation.target_country_id if String(key) in TARGET_KEYS else String(key)
		_shift_relation(state, country_id, float(deltas[key]))
	ApproachSim.apply_option(state, event, option, situation.target_country_id)
	var follow: Variant = option.get("follow_up", null)
	if follow is Dictionary and state.rng.next_float() < float(follow.get("chance", 1.0)):
		queue(state, String(follow.get("event_id", "")), state.turn + int(follow.get("delay", 1)), situation.target_country_id, situation.subject)
	var note := ""
	var handler: Variant = option.get("on_apply", null)
	if handler != null:
		var fields := Arcs.press_fields(state, String(handler), situation.subject)
		fields.merge(EventSubject.fields(situation.subject), true)
		note = Arcs.run(state, String(handler), situation.target_country_id, situation.subject)
		if note != "" and Arcs.PRESS_KEYS.has(String(handler)):
			Voice.record(state, String(Arcs.PRESS_KEYS[handler]), fields, note)
	state.event_history.append({"event_id": event_id, "option_id": String(option.get("id", "")),
		"turn": state.turn, "lapsed": lapsed})
	return note


static func _shift_relation(state: GameState, country_id: String, delta: float) -> void:
	DiplomacySim.shift(state, country_id, delta)


## Foreign answers that nobody approaches the player with are paid in Foreign
## Affairs workload (alive world slice 3; DS is gone). One point of the old price
## is 0.01 of load, for ANSWER_MONTHS. An approach has no price: its answer costs
## only trust.
const FOREIGN_PORTFOLIO := "Foreign Affairs"
const FOREIGN_LOAD_EVENTS := ["trade_route_disruption"]
const LOAD_PER_POINT := 0.01
const ANSWER_MONTHS := 6


static func answer_currency(event: Dictionary) -> String:
	if event.has("approach"):
		return "pc"
	var foreign := String(event.get("category", "")) == "Diplomatic" or String(event.get("id", "")) in FOREIGN_LOAD_EVENTS
	return "ministry" if foreign else "pc"


static func option_cost(option: Dictionary) -> float:
	return float(option.get("pc_cost", 0.0))


## Workload an answer adds; 0 for a political-capital answer.
static func option_load(event: Dictionary, option: Dictionary) -> float:
	return option_cost(option) * LOAD_PER_POINT if answer_currency(event) == "ministry" else 0.0


## Charge an answer in the event's currency; never refuses, and capital clamps at zero.
static func charge_answer(state: GameState, event: Dictionary, option: Dictionary) -> void:
	if answer_currency(event) == "ministry":
		var added := option_load(event, option)
		if added > 0.0:
			MinistryGate.commit(state, FOREIGN_PORTFOLIO, added, ANSWER_MONTHS)
	else:
		state.player.political_capital = maxf(0.0, state.player.political_capital - option_cost(option))


## What letting a pending situation lapse does: the default option's preview lines.
## Toned rows for what a lapse costs: the default option's effects, with any
## answer cost first. lapse_cost is the same rows as text.
static func lapse_rows(state: GameState, event_id: String, target_country_id := "", subject := {}) -> Array:
	var event := event_by_id(event_id)
	var option := option_by_id(event, String(event.get("default_option_id", "")))
	if option.is_empty():
		return []
	var rows: Array = OptionPreview.rows(state, option, target_country_id, event, subject)
	if answer_currency(event) == "ministry":
		var added := option_load(event, option)
		if added > 0.0:
			rows.push_front({"text": "%s workload +%d%%" % [FOREIGN_PORTFOLIO, roundi(added * 100.0)], "tone": -1})
	elif option_cost(option) > 0.0:
		rows.push_front({"text": "PC -%.0f" % option_cost(option), "tone": -1})
	return rows


static func lapse_cost(state: GameState, event_id: String, target_country_id := "", subject := {}) -> Array:
	return lapse_rows(state, event_id, target_country_id, subject).map(func(r: Dictionary) -> String: return String(r["text"]))
