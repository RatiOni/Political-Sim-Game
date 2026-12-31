class_name InitiativeOptions
extends RefCounted

## What the initiatives page reads (snapshot["initiatives"]). The page builds no
## number of its own: every figure here is read from the constants the act uses.


static func read_model(state: GameState) -> Dictionary:
	if state == null or state.foreign == null or not state.foreign.seeded:
		return {"mode": "government", "note": "", "capacity": {}, "running": [], "countries": [], "targets": [], "isf": {}}
	var governing := state.player.in_government
	# The ministry's load is the same for every row; computing it per row was
	# half the cost of a snapshot.
	var gate := MinistryGate.load_of(state, InitiativeSim.PORTFOLIO)
	var countries: Array = []
	for c in state.world:
		countries.append({"id": c.id, "name": c.name, "options": country_options(state, c, gate)})
	var suspended := bool(state.foreign.isf.get("suspended", false))
	var capacity := InitiativeSim.capacity_model(state)
	return {"mode": "government" if governing else "opposition",
		"note": String(capacity["loyalty_note"]) if governing else InitiativeSim.line("opposition_note"),
		"capacity": capacity, "running": running_rows(state),
		"countries": countries, "targets": bloc_targets(state, gate), "isf": option_row(state, "isf", "", InitiativeSim.ISF_ID, gate) if governing and suspended else {}}


## Blocs and the ISF as targets in their own right: {id, name, kind "bloc"/"isf", options[]}.
## Options are country option rows: pass the row's kind, country_id and terms to
## start_initiative (a bloc row's country_id is its anchor; the bloc id also works).
static func bloc_targets(state: GameState, gate: Dictionary = {}) -> Array:
	var out: Array = []
	for bloc in InitiativeSim.BLOC_STEPS:
		var anchor := String(ForeignSim.power(bloc).get("anchor", ""))
		var open := InitiativeSim.bloc_steps_for(state, anchor)
		var options: Array = []
		for step in InitiativeSim.BLOC_STEPS[bloc]:
			if step in open:
				options.append(option_row(state, "bloc", step, anchor, gate))
		out.append({"id": bloc, "name": String(ForeignSim.power(bloc).get("name", bloc.capitalize())), "kind": "bloc", "options": options})
	out.append({"id": InitiativeSim.ISF_ID, "name": "The ISF", "kind": "isf",
		"options": [option_row(state, "isf", "", InitiativeSim.ISF_ID, gate)] if state.player.in_government else []})
	return out


## Out of office a country offers a meeting and nothing else.
static func country_options(state: GameState, c: Country, gate: Dictionary = {}) -> Array:
	var out: Array = []
	if not state.player.in_government:
		out.append(option_row(state, "meet", "", c.id, gate))
		return out
	out.append(option_row(state, "improve", "", c.id, gate))
	out.append(option_row(state, "meet", "", c.id, gate))
	out.append(option_row(state, "trade", "", c.id, gate))
	out.append(option_row(state, "aid", InitiativeSim.aid_terms_for(state, c.id), c.id, gate))
	for step in InitiativeSim.bloc_steps_for(state, c.id):
		out.append(option_row(state, "bloc", step, c.id, gate))
	out.append(option_row(state, "guarantee", "", c.id, gate))
	var p := DiplomacySim.pair(state, c.id)
	var sanctioned: bool = not p.is_empty() and (p[0] as Country.BilateralRelation).sanctioned
	out.append(option_row(state, "sanction", "condemn", c.id, gate))
	out.append(option_row(state, "sanction", "sanction", c.id, gate))
	if sanctioned:
		out.append(option_row(state, "sanction", "lift", c.id, gate))
	if InitiativeSim.play_off_lever(state, c.id) != "":
		out.append(option_row(state, "play_off", "", c.id, gate))
	if not p.is_empty():
		for tr in (p[0] as Country.BilateralRelation).treaties:
			out.append(option_row(state, "withdraw", String(tr.get("id", "")), c.id, gate))
	return out


static func option_row(state: GameState, kind: String, terms: String, country_id: String, gate: Dictionary = {}) -> Dictionary:
	var s := InitiativeSim.spec(kind, terms)
	var governing := state.player.in_government
	var reason := InitiativeSim.reason_for(state, kind, country_id, terms)
	var added := float(s.get("load", 0.0)) if governing else 0.0
	if gate.is_empty():
		gate = MinistryGate.load_of(state, InitiativeSim.PORTFOLIO)
	var after := InitiativeSim.capacity_after(state, added, gate)
	return {"id": "%s:%s" % [kind, terms], "kind": kind, "terms": terms, "country_id": country_id,
		"label": InitiativeSim.label_for(state, kind, terms, country_id), "group": String(s.get("group", "")),
		"blurb": String(s.get("blurb", "")), "months": int(s.get("months", 1)) if governing else int(s.get("opposition_months", 0)),
		"currency": "ministry", "portfolio": InitiativeSim.PORTFOLIO, "added_load": added,
		"eligible": reason == "", "disabled_reason": reason,
		"load_after": float(after["load"]), "pace_after": float(after["pace"]),
		"effects_preview": preview_rows(state, kind, terms, country_id, added, after, gate, s)}


## Hover rows {text, tone}: the ministry's load, the time, what finishing does,
## trust per leader, and the shift in a power's hold. Trust is green or red; a
## shift in hold is neutral (it is good or bad only by what the player wants).
static func preview_rows(state: GameState, kind: String, terms: String, country_id: String, added: float, after: Dictionary, gate: Dictionary = {}, s: Dictionary = {}) -> Array:
	var rows: Array = []
	if gate.is_empty():
		gate = MinistryGate.load_of(state, InitiativeSim.PORTFOLIO)
	if s.is_empty():
		s = InitiativeSim.spec(kind, terms)
	if added > 0.0:
		var now := float(gate["load"])
		rows.append({"text": "Foreign Affairs workload %d%% to %d%%" % [roundi(now * 100.0), roundi(float(after["load"]) * 100.0)],
			"tone": -1 if float(after["load"]) > 1.0 else 0})
		if float(after["pace"]) < 1.0:
			rows.append({"text": "Every initiative slows to %d%%" % roundi(float(after["pace"]) * 100.0), "tone": -1})
	var months := int(s.get("months", 1)) if state.player.in_government else int(s.get("opposition_months", 0))
	if months > 0:
		rows.append({"text": "Takes %d month%s" % [months, "" if months == 1 else "s"], "tone": 0})
	rows.append_array(effect_rows(state, kind, terms, country_id))
	for r in InitiativeSim.trust_rows(state, kind, terms, country_id):
		var delta := float(r["delta"])
		rows.append({"text": "%s trust %+.0f" % [r["leader"]["name"], delta * 100.0], "tone": int(signf(delta))})
	for r in InitiativeSim.influence_rows(state, kind, terms, country_id):
		rows.append({"text": "%s's hold on %s %+.0f" % [SphereSim.NAMES[r["power"]], state.country.name, float(r["delta"]) * 100.0], "tone": 0})
	return rows


## What the act itself does, from the same functions the act calls.
static func effect_rows(state: GameState, kind: String, terms: String, country_id: String) -> Array:
	var other := state.world_country(country_id)
	var governing := state.player.in_government
	match kind:
		"improve":
			return DiplomacyActions.preview(state, "improve_relations", other, {}, InitiativeSim.IMPROVE_BOOST_SCALE)
		"meet":
			return DiplomacyActions.preview(state, "hold_summit", other) if governing else []
		"trade", "guarantee":
			return DiplomacyActions.preview(state, InitiativeSim.verb_of(kind, terms), other)
		"sanction":
			return DiplomacyActions.preview(state, InitiativeSim.verb_of(kind, terms), other)
		"aid":
			var s := InitiativeSim.spec("aid", terms)
			var out: Array = DiplomacyActions.preview(state, "foreign_loan", other, {}, 1.0, InitiativeSim.loan_extra(state, country_id, terms))
			out.append_array(OptionPreview.rows(state, {"effects": s.get("effects", {})}, country_id))
			if float(s.get("trade_volume", 0.0)) > 0.0:
				out.append({"text": "Trade with %s %+.0f M" % [other.name, float(s["trade_volume"])], "tone": 1})
			return out
		"withdraw":
			var p := DiplomacySim.pair(state, country_id)
			var treaty: Dictionary = {}
			for tr in (p[0] as Country.BilateralRelation).treaties:
				if String(tr.get("id", "")) == terms:
					treaty = tr
			return DiplomacyActions.preview(state, "break_treaty", other, treaty)
		"bloc":
			return OrientationActions.preview(state, terms)
		"isf":
			return OrientationActions.preview(state, "isf_renegotiate")
		"play_off":
			var lever := InitiativeSim.play_off_lever(state, country_id)
			var leader: Dictionary = state.foreign.leaders.get(lever, {})
			if leader.is_empty():
				return []
			var fields := {"leader": leader["name"], "trust": roundi(float(leader["trust"]) * 100.0), "needed": roundi(InitiativeSim.PLAY_OFF_TRUST * 100.0)}
			if InitiativeSim.play_off_works(state, country_id):
				return [{"text": InitiativeSim.line("prospect_good", fields), "tone": 1},
					{"text": "Revenue %+.0f M a year for %d months" % [state.country.economy.gdp * InitiativeSim.PLAY_OFF_REVENUE, InitiativeSim.PLAY_OFF_MONTHS], "tone": 1}]
			return [{"text": InitiativeSim.line("prospect_bad", fields), "tone": -1}]
	return []


static func running_rows(state: GameState) -> Array:
	var out: Array = []
	for row in state.foreign.initiatives:
		var id := String(row["country_id"])
		var other := state.world_country(id)
		var kind := String(row["kind"])
		var terms := String(row["terms"])
		var ticks := int(row["ticks"])
		var months := int(row["months"])
		var preview: Array = effect_rows(state, kind, terms, id)
		for r in InitiativeSim.trust_rows(state, kind, terms, id):
			var delta := float(r["delta"])
			preview.append({"text": "%s trust %+.0f" % [r["leader"]["name"], delta * 100.0], "tone": int(signf(delta))})
		for r in InitiativeSim.influence_rows(state, kind, terms, id):
			preview.append({"text": "%s's hold on %s %+.0f" % [SphereSim.NAMES[r["power"]], state.country.name, float(r["delta"]) * 100.0], "tone": 0})
		var pace := InitiativeSim.pace(state)
		if pace < 1.0:
			preview.push_front({"text": "Running at %d%%: effects are cut to match" % roundi(pace * 100.0), "tone": -1})
		out.append({"id": row["id"], "kind": kind, "terms": terms, "label": InitiativeSim.label_for(state, kind, terms, id),
			"country_id": id, "country_name": other.name if other != null else "The ISF",
			"months": months, "months_left": ceili(maxf(0.0, float(months) - float(row["progress"]))),
			"progress": clampf(float(row["progress"]) / float(months), 0.0, 1.0), "load": float(row["load"]),
			"effect_scale": clampf(float(row["pace_sum"]) / float(ticks), InitiativeSim.MIN_PACE, 1.0) if ticks > 0 else 1.0,
			"effects_preview": preview, "can_cancel": true})
	return out
