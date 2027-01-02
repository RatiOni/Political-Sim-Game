class_name InitiativeSim
extends RefCounted

## The player's foreign initiatives (spec section 4). Foreign Affairs capacity is
## the only limit: each running row adds workload to that ministry until it ends,
## and while the ministry is over capacity every row slows and loses effect. The
## player pays in trust, never in points. This file draws no random numbers.

const PORTFOLIO := "Foreign Affairs"
const ISF_ID := "isf"
const MAX_RUNNING := 12
const KINDS: Array[String] = ["improve", "meet", "trade", "aid", "bloc", "guarantee", "sanction", "play_off", "withdraw", "isf"]


static func catalog() -> Dictionary:
	var data: Variant = ContentRepository.load_all().get("catalogs", {}).get("initiatives", {})
	return data if data is Dictionary else {}


## The kind's row with the terms row merged over it; {} for an unknown kind.
static func spec(kind: String, terms := "") -> Dictionary:
	var kinds: Dictionary = catalog().get("kinds", {})
	if not kinds.has(kind):
		return {}
	var out: Dictionary = (kinds[kind] as Dictionary).duplicate(true)
	var by_kind: Variant = catalog().get("terms", {}).get(kind, {})
	if by_kind is Dictionary and (by_kind as Dictionary).get(terms, null) is Dictionary:
		out.merge((by_kind as Dictionary)[terms], true)
	return out


static func line(key: String, fields := {}) -> String:
	var text := String(catalog().get("lines", {}).get(key, key))
	if int(fields.get("months", 0)) == 1:
		text = text.replace("{months} months", "1 month")
	return text.format(fields)


## A fresh row. Out of office only a meeting is possible and it takes no time, so
## its months and load are the opposition's (0 and 0).
static func new_row(state: GameState, kind: String, terms: String, country_id: String) -> Dictionary:
	var s := spec(kind, terms)
	var governing := state.player == null or state.player.in_government
	return {"id": "%s:%s:%s:%d" % [kind, terms, country_id, state.turn], "kind": kind, "terms": terms,
		"country_id": country_id, "started_turn": state.turn,
		"months": int(s.get("months", 1)) if governing else int(s.get("opposition_months", 0)),
		"progress": 0.0, "load": float(s.get("load", 0.0)) if governing else 0.0, "pace_sum": 0.0, "ticks": 0}

const MIN_PACE := 0.25
## Loyalty is silent on the page until it costs this share of capacity.
const LOYALTY_NOTE_FROM := 0.03


static func running_load(state: GameState) -> float:
	var total := 0.0
	if state.foreign == null:
		return total
	for row in state.foreign.initiatives:
		total += float(row["load"])
	return total


## The speed every row runs at this month: the ministry's own delivery, floored.
static func pace(state: GameState) -> float:
	return clampf(float(MinistriesSim.preview(state, PORTFOLIO)["delivery"]), MIN_PACE, 1.0)


## What one more `added` of workload would do to the load and the pace.
static func capacity_after(state: GameState, added: float, gate: Dictionary = {}) -> Dictionary:
	var m := gate if not gate.is_empty() else MinistryGate.load_of(state, PORTFOLIO)
	var workload := float(m["workload"]) + added
	var capacity := float(m["capacity"])
	return {"load": workload / capacity,
		"pace": clampf(capacity / workload, MIN_PACE, 1.0) if workload > capacity else 1.0}


static func minister(state: GameState) -> Minister:
	for m in state.ministers:
		if m.portfolio == PORTFOLIO:
			return m
	return null


## The share of capacity a minister's disloyalty takes: leadership at their
## loyalty against leadership at full loyalty.
static func loyalty_cost(state: GameState) -> float:
	var m := minister(state)
	if m == null:
		return 0.0
	var loyal := MinistriesSim.leadership_factor(m.effective_competence())
	return 1.0 - MinistriesSim.leadership_factor(m.implementation_quality()) / loyal if loyal > 0.0 else 0.0


static func loyalty_note(state: GameState) -> String:
	var m := minister(state)
	if m == null:
		return line("no_minister")
	var lost := loyalty_cost(state)
	if lost < LOYALTY_NOTE_FROM:
		return ""
	return line("loyalty_note", {"minister": m.name, "loyalty": roundi(m.loyalty * 100.0), "lost": roundi(lost * 100.0)})


## The snapshot's `capacity` block (see the plan's contract).
static func capacity_model(state: GameState) -> Dictionary:
	var gate := MinistryGate.load_of(state, PORTFOLIO)
	var preview := MinistriesSim.preview(state, PORTFOLIO)
	var ratio := float(gate["load"])
	var speed := pace(state)
	var boss := minister(state)
	var parts: Dictionary = preview["breakdown"]
	var breakdown: Array = []
	for key in parts:
		breakdown.append({"label": String(key).substr(0, 1).to_upper() + String(key).substr(1), "value": float(parts[key])})
	return {"load": ratio, "workload": float(gate["workload"]), "capacity": float(gate["capacity"]),
		"initiatives_load": running_load(state), "pace": speed, "overloaded": ratio > 1.0,
		"funding_ratio": float(preview["funding_ratio"]),
		"running_count": 0 if state.foreign == null else state.foreign.initiatives.size(),
		"minister": {} if boss == null else {"name": boss.name, "competence": boss.competence, "loyalty": boss.loyalty},
		"loyalty_note": loyalty_note(state),
		"text": line("overload_text" if ratio > 1.0 else "load_text", {"load": roundi(ratio * 100.0), "pace": roundi(speed * 100.0)}),
		"breakdown": breakdown}


const VERB_OF := {"improve": "improve_relations", "meet": "hold_summit", "trade": "trade_agreement",
	"aid": "foreign_loan", "guarantee": "defense_pact", "withdraw": "break_treaty"}
const SANCTION_VERB := {"condemn": "condemn", "sanction": "impose_sanctions", "lift": "lift_sanctions"}
## A whole improvement is the outreach boost times this, spread over its months.
const IMPROVE_BOOST_SCALE := 1.5
const IMPROVE_TRUST_A_MONTH := 0.025
const OPPOSITION_MEET_TRUST := 0.10
const MEET_COOLDOWN := 6
## Ardenia's hold with the partner's power (or half of it, with the power a small
## partner is aligned to). Bloc steps move the bloc's power; see BLOC_SHIFT.
const SHIFT := {"trade": 0.03, "aid": 0.02, "guarantee": 0.05, "sanction": -0.04, "meet": 0.01, "improve": 0.016}
const BLOC_SHIFT := {
	"concert_application": ["concert", 0.03], "concert_agreement": ["concert", 0.08],
	"meridian_partnership": ["columbria", 0.04], "meridian_guarantee": ["columbria", 0.08],
	"union_observer": ["krasova", 0.05], "union_member": ["krasova", 0.10], "union_leave": ["krasova", -0.12],
}


static func verb_of(kind: String, terms: String) -> String:
	if kind == "sanction":
		return String(SANCTION_VERB.get(terms, ""))
	return String(VERB_OF.get(kind, ""))


static func label_for(state: GameState, kind: String, terms: String, country_id: String) -> String:
	if kind == "bloc":
		return OrientationActions.label_for(terms)
	if kind == "withdraw":
		var p := DiplomacySim.pair(state, country_id)
		if not p.is_empty():
			for tr in (p[0] as Country.BilateralRelation).treaties:
				if String(tr.get("id", "")) == terms:
					return "End the %s" % String(tr.get("name", "treaty"))
	return String(spec(kind, terms).get("label", kind))


static func is_running(state: GameState, kind: String, terms: String, country_id: String) -> bool:
	for row in state.foreign.initiatives:
		if String(row["kind"]) == kind and String(row["country_id"]) == country_id \
				and (String(row["terms"]) == terms or kind == "sanction"):
			return true
	return false


## "" when the initiative can start, else the refusal the page shows.
static func reason_for(state: GameState, kind: String, country_id: String, terms := "") -> String:
	country_id = target_country(kind, country_id)
	if state == null or state.player == null or state.foreign == null or not state.foreign.seeded:
		return "No campaign is active."
	if not (kind in KINDS) or spec(kind, terms).is_empty():
		return line("unknown")
	if not state.player.in_government and kind != "meet":
		return line("government_only")
	var other := state.world_country(country_id)
	if kind != "isf" and other == null:
		return line("no_country")
	if is_running(state, kind, terms, country_id):
		return line("running", {"label": label_for(state, kind, terms, country_id), "country": other.name if other != null else "the ISF"})
	# A save refuses more; out of office a meeting is never kept running.
	if state.player.in_government and state.foreign.initiatives.size() >= MAX_RUNNING:
		return line("too_many", {"count": state.foreign.initiatives.size()})
	match kind:
		"meet":
			if not state.player.in_government:
				return _meeting_reason(state, country_id)
			return DiplomacyActions.reason_for(state, "hold_summit", country_id)
		"improve", "trade", "guarantee":
			return DiplomacyActions.reason_for(state, String(VERB_OF[kind]), country_id)
		"sanction":
			return DiplomacyActions.reason_for(state, verb_of(kind, terms), country_id)
		"withdraw":
			return DiplomacyActions.reason_for(state, "break_treaty", country_id, terms)
		"aid":
			return _aid_reason(state, country_id, terms)
		"bloc":
			return _bloc_reason(state, country_id, terms)
		"isf":
			return OrientationActions.reason_for(state, "isf_renegotiate")
		"play_off":
			return _play_off_reason(state, country_id)
	return line("unknown")


## A bloc step may be addressed by the bloc id ("concert"); it runs through the bloc's anchor.
static func target_country(kind: String, target_id: String) -> String:
	if kind == "bloc" and BLOC_STEPS.has(target_id):
		return String(ForeignSim.power(target_id).get("anchor", target_id))
	return target_id


static func resolve_terms(state: GameState, kind: String, country_id: String, terms: String) -> String:
	return aid_terms_for(state, country_id) if kind == "aid" and terms == "" else terms


static func start(state: GameState, kind: String, country_id: String, terms := "") -> Dictionary:
	country_id = target_country(kind, country_id)
	terms = resolve_terms(state, kind, country_id, terms)
	var reason := reason_for(state, kind, country_id, terms)
	if reason != "":
		return {"ok": false, "error": reason}
	var row := new_row(state, kind, terms, country_id)
	var other := state.world_country(country_id)
	if int(row["months"]) <= 0:
		return {"ok": true, "id": row["id"], "message": _finish(state, row)}
	state.foreign.initiatives.append(row)
	return {"ok": true, "id": row["id"], "message": line("started", {"label": label_for(state, kind, terms, country_id),
		"country": other.name if other != null else "the ISF", "months": row["months"]})}


static func cancel(state: GameState, initiative_id: String) -> Dictionary:
	for row in state.foreign.initiatives:
		if String(row["id"]) == initiative_id:
			state.foreign.initiatives.erase(row)
			var other := state.world_country(String(row["country_id"]))
			return {"ok": true, "message": line("cancelled", {"label": label_for(state, String(row["kind"]), String(row["terms"]), String(row["country_id"])),
				"country": other.name if other != null else "the ISF"})}
	return {"ok": false, "error": "That initiative is not running."}


## The close's step: every row advances by the pace, builds what it builds each
## month, and the ones that reach their end finish, in the order they started.
static func monthly(state: GameState) -> Array[String]:
	var notes: Array[String] = []
	if state.foreign == null or state.foreign.initiatives.is_empty():
		return notes
	var speed := pace(state)
	var done: Array = []
	for row in state.foreign.initiatives:
		row["progress"] = float(row["progress"]) + speed
		row["pace_sum"] = float(row["pace_sum"]) + speed
		row["ticks"] = int(row["ticks"]) + 1
		_build(state, row, speed)
		if float(row["progress"]) >= float(row["months"]) - 0.001:
			done.append(row)
	for row in done:
		state.foreign.initiatives.erase(row)
		var message := _finish(state, row)
		if message != "":
			notes.append(message)
	return notes


## Improving relations is the one kind that pays a little each month.
static func _build(state: GameState, row: Dictionary, speed: float) -> void:
	if String(row["kind"]) != "improve":
		return
	var id := String(row["country_id"])
	var other := state.world_country(id)
	if other == null:
		return
	var months := float(row["months"])
	DiplomacySim.shift(state, id, DiplomacyActions.outreach_boost(state, other) * IMPROVE_BOOST_SCALE / months * speed, "Improved relations.")
	LeaderSim.judge(state, id, IMPROVE_TRUST_A_MONTH, "Improve relations", true, speed)
	apply_influence(state, influence_rows(state, "improve", "", id), speed / months)


static func _finish(state: GameState, row: Dictionary) -> String:
	var kind := String(row["kind"])
	var terms := String(row["terms"])
	var id := String(row["country_id"])
	var ticks := int(row["ticks"])
	var scale := clampf(float(row["pace_sum"]) / float(ticks), MIN_PACE, 1.0) if ticks > 0 else 1.0
	var other := state.world_country(id)
	var fields := {"label": label_for(state, kind, terms, id), "country": other.name if other != null else "the ISF"}
	var result: Dictionary
	match kind:
		"improve":
			return line("done_improve", fields)
		"meet":
			result = _meet(state, id, scale)
		"aid":
			result = _aid(state, row, scale)
		"bloc":
			result = OrientationActions.act(state, terms)
		"isf":
			result = OrientationActions.act(state, "isf_renegotiate")
		"play_off":
			return String(_play_off(state, row, scale)["message"])
		_:
			result = DiplomacyActions.act(state, verb_of(kind, terms), id, terms if kind == "withdraw" else "", scale)
	if not bool(result.get("ok", false)):
		fields["reason"] = String(result.get("error", ""))
		return line("fell_through", fields)
	apply_influence(state, influence_rows(state, kind, terms, id), scale)
	return String(result["message"])


## In office a meeting is a summit; out of office it is the opposition's one door.
static func _meet(state: GameState, country_id: String, scale: float) -> Dictionary:
	var leader := LeaderSim.for_country(state, country_id)
	if not leader.is_empty():
		leader["last_met_turn"] = state.turn
	if state.player.in_government:
		return DiplomacyActions.act(state, "hold_summit", country_id, "", scale)
	LeaderSim.judge(state, country_id, OPPOSITION_MEET_TRUST, "Met the opposition leader", true, scale)
	LeaderSim.speak(state, country_id, "summit")
	return {"ok": true, "message": line("done_meet_opposition", {"leader": String(leader.get("name", "")),
		"country": state.world_country(country_id).name})}


## [{power, delta}]: how Ardenia's hold with each power moves when this finishes.
## Out of office nothing moves: the state's orientation is the government's.
static func influence_rows(state: GameState, kind: String, terms: String, country_id: String) -> Array:
	var out: Array = []
	if not state.player.in_government:
		return out
	match kind:
		"bloc":
			var step: Array = BLOC_SHIFT.get(terms, [])
			if not step.is_empty():
				out.append({"power": String(step[0]), "delta": float(step[1])})
		"trade", "aid", "guarantee", "meet", "improve":
			_partner_row(out, state, country_id, float(SHIFT[kind]))
		"sanction":
			if terms == "sanction":
				_partner_row(out, state, country_id, float(SHIFT["sanction"]))
		"play_off":
			if play_off_works(state, country_id):
				for power in play_off_pair(state):
					out.append({"power": String(power), "delta": PLAY_OFF_SHIFT})
	return out


static func _partner_row(out: Array, state: GameState, country_id: String, delta: float) -> void:
	var power := SphereSim.power_of(country_id)
	if power == "":
		var seen := SphereSim.classify(state.foreign.influence.get(country_id, {}))
		if String(seen["status"]) != "aligned":
			return
		power = String(seen["sphere"])
		delta *= SphereSim.SECOND_HAND
	out.append({"power": power, "delta": delta})


static func apply_influence(state: GameState, rows: Array, scale: float) -> void:
	for r in rows:
		SphereSim._shift(state, state.country.id, String(r["power"]), float(r["delta"]) * scale)


## [{leader, delta}]: what finishing does to trust. The act and the hover read this.
static func trust_rows(state: GameState, kind: String, terms: String, country_id: String) -> Array:
	match kind:
		"improve":
			return LeaderSim.judgment(state, country_id, IMPROVE_TRUST_A_MONTH * float(spec(kind, terms)["months"]), true)
		"meet":
			var delta := LeaderSim.VERB_TRUST["hold_summit"] if state.player.in_government else OPPOSITION_MEET_TRUST
			return LeaderSim.judgment(state, country_id, delta, true)
		"bloc":
			var out: Array = []
			var moved: Dictionary = LeaderSim.ORIENTATION_TRUST.get(terms, {})
			for seat in moved:
				out.append({"leader": state.foreign.leaders[seat], "delta": float(moved[seat])})
			return out
		"isf":
			return []
		"play_off":
			if play_off_works(state, country_id):
				return LeaderSim.judgment(state, country_id, PLAY_OFF_WIN_TRUST, false)
			return LeaderSim.judgment(state, country_id, PLAY_OFF_FAIL_TRUST, true)
		"aid":
			return LeaderSim.judgment(state, country_id, float(LeaderSim.VERB_TRUST["foreign_loan"]) + float(spec("aid", terms).get("trust_extra", 0.0)), true)
	return LeaderSim.judgment(state, country_id, float(LeaderSim.VERB_TRUST.get(verb_of(kind, terms), 0.0)), true)


const AID_TRUST_REQUIRED := 0.30
## A lender's trust moves the rate by this much per point away from even.
const LOAN_TRUST_RATE := 0.02
const BLOC_STEPS := {
	"concert": ["concert_application", "concert_agreement"],
	"meridian": ["meridian_partnership", "meridian_guarantee"],
	"union": ["union_observer", "union_member", "union_leave"],
}
const PLAY_OFF_TRUST := 0.5
const PLAY_OFF_COOLDOWN := 12
const PLAY_OFF_SHIFT := 0.03
const PLAY_OFF_REVENUE := 0.003
const PLAY_OFF_MONTHS := 12
const PLAY_OFF_FAIL_TRUST := -0.10
const PLAY_OFF_WIN_TRUST := 0.03


static func aid_terms_for(state: GameState, country_id: String) -> String:
	if country_id in SphereSim.MEMBERS["concert"] or country_id in state.foreign.members.get("concert", []):
		return "reforms"
	if country_id == "krasova" or country_id in state.foreign.members.get("union", []):
		return "political"
	if country_id == "hanlin":
		return "ports"
	return "plain"


## The lender's conditions as DiplomacyActions' `extra`: a rate cut that grows with
## the leader's trust, and how much more or less it lends.
static func loan_extra(state: GameState, country_id: String, terms: String) -> Dictionary:
	var s := spec("aid", terms)
	var cut := float(s.get("rate_cut", 0.0))
	var leader := LeaderSim.for_country(state, country_id)
	if not leader.is_empty():
		cut += (float(leader["trust"]) - 0.5) * LOAN_TRUST_RATE
	return {"rate_cut": cut, "amount_mult": float(s.get("amount_mult", 1.0))}


static func _aid_reason(state: GameState, country_id: String, terms: String) -> String:
	var other := state.world_country(country_id)
	if terms != aid_terms_for(state, country_id):
		return line("unknown")
	for loan in state.country.economy.loans:
		if String(loan.get("lender_id", "")) == country_id:
			return line("lender_busy", {"country": other.name})
	var leader := LeaderSim.for_country(state, country_id)
	if not leader.is_empty() and float(leader["trust"]) < AID_TRUST_REQUIRED:
		return line("no_trust", {"leader": leader["name"], "needed": roundi(AID_TRUST_REQUIRED * 100.0)})
	return DiplomacyActions.reason_for(state, "foreign_loan", country_id)


## The bloc steps `country_id` can speak to: the blocs it anchors or belongs to,
## less what Ardenia already holds, and the exit only for a Union observer.
static func bloc_steps_for(state: GameState, country_id: String) -> Array[String]:
	var out: Array[String] = []
	for bloc in BLOC_STEPS:
		var anchor := String(ForeignSim.power(bloc).get("anchor", ""))
		if country_id != anchor and not (country_id in state.foreign.members.get(bloc, [])):
			continue
		for step in BLOC_STEPS[bloc]:
			if step == "union_leave":
				if state.foreign.reached.has("union_observer"):
					out.append(step)
			elif not state.foreign.reached.has(step):
				out.append(step)
	return out


static func _bloc_reason(state: GameState, country_id: String, terms: String) -> String:
	if not (terms in bloc_steps_for(state, country_id)):
		return line("bloc_not_here", {"country": state.world_country(country_id).name})
	for row in state.foreign.initiatives:
		if String(row["kind"]) == "bloc":
			return line("bloc_busy")
	return OrientationActions.reason_for(state, terms)


## [sphere, rival] while Ardenia is contested, else [].
static func play_off_pair(state: GameState) -> Array:
	var seen := SphereSim.classify(state.foreign.influence.get(state.country.id, {}))
	return [String(seen["sphere"]), String(seen["rival"])] if String(seen["status"]) == "contested" else []


## The power whose interest you use against `country_id`'s: the other of the pair.
static func play_off_lever(state: GameState, country_id: String) -> String:
	var pair := play_off_pair(state)
	var target := SphereSim.power_of(country_id)
	if pair.is_empty() or not (target in pair):
		return ""
	return String(pair[1] if pair[0] == target else pair[0])


## It works when the lever's leader trusts you enough to be believed.
static func play_off_works(state: GameState, country_id: String) -> bool:
	var lever := play_off_lever(state, country_id)
	return lever != "" and state.foreign.leaders.has(lever) and float(state.foreign.leaders[lever]["trust"]) >= PLAY_OFF_TRUST


static func _play_off_reason(state: GameState, country_id: String) -> String:
	if play_off_pair(state).is_empty():
		return line("not_contested")
	if play_off_lever(state, country_id) == "":
		return line("not_this_power")
	var left := PLAY_OFF_COOLDOWN - (state.turn - int(state.campaign_meta.get("play_off_turn", -99)))
	if left > 0:
		return line("play_off_cooldown", {"months": left})
	return ""


static func _aid(state: GameState, row: Dictionary, scale: float) -> Dictionary:
	var id := String(row["country_id"])
	var s := spec("aid", String(row["terms"]))
	var result := DiplomacyActions.act(state, "foreign_loan", id, "", scale, loan_extra(state, id, String(row["terms"])))
	if not bool(result.get("ok", false)):
		return result
	EffectBundle.apply(state, s.get("effects", {}), String(s["label"]), String(row["id"]))
	var opened := float(s.get("trade_volume", 0.0))
	if opened > 0.0:
		var p := DiplomacySim.pair(state, id)
		DiplomacySim.set_trade(state, id, (p[0] as Country.BilateralRelation).trade_volume + opened)
	LeaderSim.judge(state, id, float(s.get("trust_extra", 0.0)), String(s["label"]), true, scale)
	return result


static func _play_off(state: GameState, row: Dictionary, scale: float) -> Dictionary:
	var id := String(row["country_id"])
	var target := state.world_country(id)
	var works := play_off_works(state, id)
	var pair := play_off_pair(state)
	state.campaign_meta["play_off_turn"] = state.turn
	if not works:
		LeaderSim.judge(state, id, PLAY_OFF_FAIL_TRUST, "Played off", true, scale)
		return {"ok": true, "message": line("failed_play_off", {"target": target.name})}
	for power in pair:
		SphereSim._shift(state, state.country.id, String(power), PLAY_OFF_SHIFT * scale)
	var grant := Modifier.new()
	grant.id = "play_off_%d" % state.turn
	grant.source = "Aid from %s" % target.name
	grant.target = "budget_revenue"
	grant.magnitude = state.country.economy.gdp * PLAY_OFF_REVENUE
	grant.onset_delay = 0
	grant.ramp_duration = 1
	grant.hold_duration = PLAY_OFF_MONTHS - 1
	grant.source_id = grant.id
	grant.portfolio = PORTFOLIO
	state.modifiers.append(grant)
	LeaderSim.judge(state, id, PLAY_OFF_WIN_TRUST, "Played off", false, scale)
	return {"ok": true, "message": line("done_play_off", {"target": target.name})}


## Out of office a meeting needs a seated leader who has not been met lately.
static func _meeting_reason(state: GameState, country_id: String) -> String:
	var leader := LeaderSim.for_country(state, country_id)
	if leader.is_empty():
		return line("no_leader", {"country": state.world_country(country_id).name})
	var left := MEET_COOLDOWN - (state.turn - int(leader.get("last_met_turn", -99)))
	if left > 0:
		return line("cooldown_meet", {"leader": leader["name"], "months": left})
	return ""


## A change of power ends everything the old government was running.
static func lapse_all(state: GameState) -> int:
	var count := state.foreign.initiatives.size()
	state.foreign.initiatives.clear()
	if count > 0:
		Agenda.note(state, line("lapsed", {"count": count}))
	return count
