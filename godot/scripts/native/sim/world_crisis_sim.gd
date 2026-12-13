class_name WorldCrisisSim
extends RefCounted

## Crises between other countries (spec section 2). A standing feud between two
## states that are not great powers builds heat; at 1.0 it opens a border crisis
## or a trade war, a border crisis may become a short war, and each ends by the
## two sides' strength and their backers (CrisisStrength). Every number is a
## function of tracked state. Only WHEN a crisis starts is jittered, from
## LeaderSim.roll, which never touches state.rng.

const KINDS: Array[String] = ["border", "trade", "war"]
const LABELS := {"border": "Border crisis", "trade": "Trade war", "war": "War"}
const MAX_OPEN := ForeignState.MAX_OPEN_CRISES
const FIRST_TURN := 6
const HEAT_BASE := 0.006
const HEAT_STRESS := 0.015
## The first heat of a pair is this much of a roll, so pairs do not all boil together.
const HEAT_JITTER := 0.5
const COOLDOWN_MONTHS := 12
## Extra heat a month for a proxy pair until its first crisis: the two states lean to
## different great powers, so the powers back sides and the outcome moves their spheres.
const PROXY_HEAT := 0.005
const BORDER_KIND_CHANCE := 0.65
const BORDER_MONTHS := 3
const TRADE_MONTHS := 5
const WAR_MIN_MONTHS := 3
const WAR_EXTRA_MONTHS := 3
const TRADE_WAR_CUT := 0.5
const STABILITY_FLOOR := 0.22
## What opening costs each party, by kind.
const START_STABILITY := {"border": 0.0, "trade": -0.01, "war": -0.01}
const WAR_AGGRESSION_LINE := 0.5
## The aggressor needs this much of the other side's strength to risk a war.
const WAR_ADVANTAGE := 0.6
const WAR_MONTH_STABILITY := -0.008
const WAR_DRAW_STABILITY := 0.02
## [winner, loser] stability change at the end, by kind.
const END_STABILITY := {"war": [0.02, -0.06], "trade": [0.01, -0.02]}
## How much of the full influence swing a kind carries.
const END_SCALE := {"war": 1.0, "trade": 0.5, "border": 0.0}
const WIN_HOLD := 0.05
const WIN_HOME := 0.02
const LOSS_HOLD := -0.03
const DEFUSED_RELATION := 0.05
const PLAYER_WIN_TRUST := 0.06
const PLAYER_LOSS_TRUST := -0.04
const PLAYER_WIN_RELATION := 0.04


static func key_of(a_id: String, b_id: String) -> String:
	return WorldSim.arc_key(a_id, b_id)


## A smaller state: in the world, not Ardenia, not a great power, not in civil war.
static func is_small(state: GameState, c: Country) -> bool:
	return c != null and c != state.country and SphereSim.power_of(c.id) == "" and not c.in_civil_war


## [[Country, Country]] for every standing feud between two smaller states, by key.
static func candidates(state: GameState) -> Array:
	var out: Array = []
	var keys: Array = state.world_arcs.keys()
	keys.sort()
	for key in keys:
		if String(state.world_arcs[key]) != "feud":
			continue
		var ids := String(key).split("|")
		if ids.size() != 2:
			continue
		var a := state.world_country(ids[0])
		var b := state.world_country(ids[1])
		if is_small(state, a) and is_small(state, b):
			out.append([a, b])
	return out


## The powers a state leans to: its sphere if aligned, both if contested, else none.
static func camp(state: GameState, c: Country) -> Array[String]:
	var seen := SphereSim.classify(state.foreign.influence.get(c.id, {}))
	var out: Array[String] = []
	for key in ["sphere", "rival"]:
		if String(seen[key]) != "":
			out.append(String(seen[key]))
	return out


## Both states lean to a great power, and to different ones.
static func is_proxy(state: GameState, a: Country, b: Country) -> bool:
	var ca := camp(state, a)
	var cb := camp(state, b)
	if ca.is_empty() or cb.is_empty():
		return false
	for p in ca:
		if p in cb:
			return false
	return true


static var _border_cache := {}


## Shipped content is frozen, so who borders whom is worked out once per pair.
static func neighbours(a_id: String, b_id: String) -> bool:
	var key := key_of(a_id, b_id)
	if not _border_cache.has(key):
		var data: Dictionary = ContentRepository.load_all().get("countries", {})
		_border_cache[key] = b_id in (data.get(a_id, {}) as Dictionary).get("neighbours", []) \
			or a_id in (data.get(b_id, {}) as Dictionary).get("neighbours", [])
	return _border_cache[key]


static func busy_ids(state: GameState) -> Dictionary:
	var out := {}
	for row in state.foreign.crises:
		out[String(row["a"])] = true
		out[String(row["b"])] = true
	return out


## The close's step: every open crisis moves on a month, then pairs that have
## boiled over open new ones.
static func monthly(state: GameState) -> Array[String]:
	var notes: Array[String] = []
	var f := state.foreign
	if f == null or f.influence.is_empty():
		return notes
	for row in f.crises.duplicate():
		_step(state, row, notes)
	_heat_and_start(state, notes)
	return notes


static func _heat_and_start(state: GameState, notes: Array[String]) -> void:
	var f := state.foreign
	if state.turn < FIRST_TURN:
		return
	var busy := busy_ids(state)
	for pair in candidates(state):
		var a: Country = pair[0]
		var b: Country = pair[1]
		var key := key_of(a.id, b.id)
		if busy.has(a.id) or busy.has(b.id) or state.turn - int(f.crisis_cooled.get(key, -999)) < COOLDOWN_MONTHS:
			continue
		var heat: float
		if f.crisis_heat.has(key):
			heat = float(f.crisis_heat[key])
		else:
			heat = HEAT_JITTER * LeaderSim.roll(state, "heat:" + key)
		heat += HEAT_BASE + HEAT_STRESS * ((1.0 - a.stability) + (1.0 - b.stability)) / 2.0
		if not f.crisis_cooled.has(key) and is_proxy(state, a, b):
			heat += PROXY_HEAT
		if heat >= 1.0 and f.crises.size() < MAX_OPEN:
			f.crisis_heat[key] = 0.0
			open(state, a, b, notes)
			busy[a.id] = true
			busy[b.id] = true
		else:
			f.crisis_heat[key] = minf(heat, 1.0)


## The more aggressive state first (by agenda; the earlier id breaks a tie).
static func _order(x: Country, y: Country) -> Array:
	var ax := float(WorldSim.AGGRESSION[WorldSim.agenda_type(x)])
	var ay := float(WorldSim.AGGRESSION[WorldSim.agenda_type(y)])
	if ax > ay or (ax == ay and x.id < y.id):
		return [x, y]
	return [y, x]


## Opens a crisis between two states. `forced` is for tests: it names the kind.
static func open(state: GameState, x: Country, y: Country, notes: Array[String], forced: String = "") -> Dictionary:
	var f := state.foreign
	var pair := _order(x, y)
	var a: Country = pair[0]
	var b: Country = pair[1]
	var kind := forced
	if kind == "":
		var by_border := neighbours(a.id, b.id) and LeaderSim.roll(state, "kind:" + key_of(a.id, b.id)) < BORDER_KIND_CHANCE
		kind = "border" if by_border else "trade"
	f.crisis_seq += 1
	var row := ForeignState.new_crisis("crisis:%d" % f.crisis_seq, kind, a.id, b.id, state.turn)
	f.crises.append(row)
	_start_effects(state, row)
	_refresh_backers(state, row, notes)
	_announce(state, row, notes)
	return row


static func _start_effects(state: GameState, row: Dictionary) -> void:
	var a := state.world_country(String(row["a"]))
	var b := state.world_country(String(row["b"]))
	var kind := String(row["kind"])
	if kind == "trade":
		for rel in [a.relations.get(b.id), b.relations.get(a.id)]:
			if rel != null:
				(rel as Country.BilateralRelation).trade_volume *= TRADE_WAR_CUT
	for c in [a, b]:
		(c as Country).stability = maxf(STABILITY_FLOOR, (c as Country).stability + float(START_STABILITY[kind]))


## The backers now; a power or Ardenia that has just taken a side says so once.
static func _refresh_backers(state: GameState, row: Dictionary, notes: Array[String]) -> void:
	var now := CrisisStrength.backers(state, row)
	row["backs"] = now
	var ids: Array = now.keys()
	ids.sort()
	for id in ids:
		var tag := "%s:%s" % [id, now[id]]
		if (row["announced"] as Array).has(tag):
			continue
		(row["announced"] as Array).append(tag)
		if not (String(id) in SphereSim.POWERS):
			continue
		var side := state.world_country(String(row[String(now[id])]))
		var other := state.world_country(String(row["b" if String(now[id]) == "a" else "a"]))
		var leader: Dictionary = state.foreign.leaders[id]
		var said := LeaderSim.statement(state, leader, "backs", side.name)
		_say(state, notes, "world_crisis_backed", {"power": SphereSim.NAMES[id], "side": side.name, "other": other.name},
			{"speaker": String(leader["name"]), "statement": said, "portrait": LeaderSim.portrait(state, leader),
				"line": LeaderSim.quote(leader, said) if said != "" else ""}, row)


## The crisis opens: the aggressor speaks on the front page, the other state answers on the wire.
static func _announce(state: GameState, row: Dictionary, notes: Array[String]) -> void:
	var a := state.world_country(String(row["a"]))
	var b := state.world_country(String(row["b"]))
	_say(state, notes, "world_crisis_%s" % String(row["kind"]), {"a": a.name, "b": b.name}, _voice(state, a.id, "claims", b.name), row)
	var reply := _voice(state, b.id, "claims", a.name)
	if not reply.is_empty() and String(reply["line"]) != "":
		Agenda.note_world(state, String(reply["line"]))


## What a country's leader says: {speaker, statement, portrait, line}, or {}.
static func _voice(state: GameState, country_id: String, key: String, target_name: String) -> Dictionary:
	var leader := LeaderSim.speaker(state, country_id)
	if leader.is_empty():
		return {}
	var said := LeaderSim.statement(state, leader, key, target_name)
	return {"speaker": String(leader["name"]), "statement": said, "portrait": LeaderSim.portrait(state, leader),
		"line": LeaderSim.quote(leader, said) if said != "" else ""}


## One dispatch: the front page's story with the leader's quote, the quote on the wire.
static func _say(state: GameState, notes: Array[String], key: String, fields: Dictionary, said: Dictionary, row: Dictionary) -> void:
	var all := fields.duplicate()
	if not said.is_empty():
		all["speaker"] = said["speaker"]
		all["statement"] = said["statement"]
		all["portrait"] = said["portrait"]
		if String(said["line"]) != "":
			Agenda.note_world(state, String(said["line"]))
			row["last_statement"] = {"speaker": String(said["speaker"]), "text": String(said["statement"])}
			_mark(row, "statement")
	notes.append(Voice.say(state, key, all))
	_mark(row, "wire")


static func _mark(row: Dictionary, what: String) -> void:
	if not (row["voiced"] as Array).has(what):
		(row["voiced"] as Array).append(what)


## How many months a war between these sides lasts: three, and up to three more the closer they are.
static func war_months(state: GameState, row: Dictionary) -> int:
	var a := CrisisStrength.side_strength(state, row, "a")
	var b := CrisisStrength.side_strength(state, row, "b")
	var closeness := 1.0 - absf(a - b) / maxf(a + b, 1.0)
	return WAR_MIN_MONTHS + roundi(WAR_EXTRA_MONTHS * closeness)


## The length of the window the crisis is in now.
static func months_total(state: GameState, row: Dictionary) -> int:
	match String(row["kind"]):
		"border":
			return BORDER_MONTHS
		"trade":
			return TRADE_MONTHS
	return war_months(state, row)


## A border crisis becomes a war only if the more aggressive state is aggressive
## enough and not outmatched, backers counted. Pure function of state.
static func will_fight(state: GameState, row: Dictionary) -> bool:
	var aggressor := state.world_country(String(row["a"]))
	var aggression := float(WorldSim.AGGRESSION[WorldSim.agenda_type(aggressor)])
	return aggression >= WAR_AGGRESSION_LINE \
		and CrisisStrength.side_strength(state, row, "a") >= WAR_ADVANTAGE * CrisisStrength.side_strength(state, row, "b")


static func _step(state: GameState, row: Dictionary, notes: Array[String]) -> void:
	row["months"] = int(row["months"]) + 1
	_refresh_backers(state, row, notes)
	match String(row["kind"]):
		"border":
			if int(row["months"]) >= BORDER_MONTHS:
				if will_fight(state, row):
					_escalate(state, row, notes)
				else:
					_end(state, row, "defused", notes)
		"trade":
			if int(row["months"]) >= TRADE_MONTHS:
				_end(state, row, "resolved", notes)
		"war":
			for id in [String(row["a"]), String(row["b"])]:
				var c := state.world_country(id)
				c.stability = maxf(STABILITY_FLOOR, c.stability + WAR_MONTH_STABILITY)
			if int(row["months"]) >= war_months(state, row):
				_end(state, row, "resolved", notes)


static func _escalate(state: GameState, row: Dictionary, notes: Array[String]) -> void:
	row["kind"] = "war"
	(row["path"] as Array).append("war")
	row["kind_turn"] = state.turn
	row["months"] = 0
	_start_effects(state, row)
	_announce(state, row, notes)


## `how` is "defused" (a border crisis that died down) or "resolved" (the
## strengths decide: a winner, or a draw).
static func _end(state: GameState, row: Dictionary, how: String, notes: Array[String]) -> void:
	var f := state.foreign
	var side := "defused"
	if how == "resolved":
		side = String(CrisisStrength.verdict(state, row)["side"])
	var winner_id := String(row[side]) if side == "a" or side == "b" else ""
	var loser_id := String(row["b" if side == "a" else "a"]) if winner_id != "" else ""
	_apply_outcome(state, row, side, winner_id, loser_id)
	_voice_end(state, row, winner_id, loser_id, notes)
	var key := key_of(String(row["a"]), String(row["b"]))
	f.crises.erase(row)
	f.crisis_cooled[key] = state.turn
	f.crisis_heat[key] = 0.0
	f.crisis_log.append({"id": row["id"], "kind": row["kind"], "path": (row["path"] as Array).duplicate(),
		"a": row["a"], "b": row["b"], "started_turn": row["started_turn"], "ended_turn": state.turn,
		"outcome": side, "winner": winner_id, "loser": loser_id, "player_side": row["player_side"],
		"touched": row["touched"], "approach": row["approach"], "voiced": (row["voiced"] as Array).duplicate()})
	while f.crisis_log.size() > ForeignState.CRISIS_LOG_KEPT:
		f.crisis_log.pop_front()
	DefectionSim.on_war_end(state, winner_id, loser_id, row, notes)


static func _apply_outcome(state: GameState, row: Dictionary, side: String, winner_id: String, loser_id: String) -> void:
	var a := state.world_country(String(row["a"]))
	var b := state.world_country(String(row["b"]))
	if winner_id == "":
		DiplomacySim.shift_between(a, b, DEFUSED_RELATION)
		if String(row["kind"]) == "war":
			for c in [a, b]:
				(c as Country).stability = maxf(STABILITY_FLOOR, (c as Country).stability - WAR_DRAW_STABILITY)
		return
	var kind := String(row["kind"])
	var scale := float(END_SCALE.get(kind, 0.0))
	var swing: Array = END_STABILITY.get(kind, [0.0, 0.0])
	var won := state.world_country(winner_id)
	var lost := state.world_country(loser_id)
	won.stability = clampf(won.stability + float(swing[0]), STABILITY_FLOOR, 1.0)
	lost.stability = clampf(lost.stability + float(swing[1]), STABILITY_FLOOR, 1.0)
	var backs: Dictionary = row["backs"]
	var ids: Array = backs.keys()
	ids.sort()
	for id in ids:
		if not (String(id) in SphereSim.POWERS):
			continue
		if String(backs[id]) == side:
			SphereSim._shift(state, loser_id, String(id), scale * WIN_HOLD)
			SphereSim._shift(state, winner_id, String(id), scale * WIN_HOME)
		else:
			SphereSim._shift(state, loser_id, String(id), scale * LOSS_HOLD)
	var chosen := String(row["player_side"])
	if chosen != "":
		var right := chosen == side
		LeaderSim.judge(state, winner_id, PLAYER_WIN_TRUST if right else PLAYER_LOSS_TRUST,
			"Ardenia backed the winning side" if right else "Ardenia backed the losing side")
		if right:
			DiplomacySim.shift(state, winner_id, PLAYER_WIN_RELATION)


static func _voice_end(state: GameState, row: Dictionary, winner_id: String, loser_id: String, notes: Array[String]) -> void:
	if winner_id == "":
		var a := state.world_country(String(row["a"]))
		var b := state.world_country(String(row["b"]))
		_say(state, notes, "world_crisis_defused", {"a": a.name, "b": b.name}, {}, row)
		return
	var won := state.world_country(winner_id)
	var lost := state.world_country(loser_id)
	_say(state, notes, "world_crisis_won", {"winner": won.name, "loser": lost.name}, _voice(state, winner_id, "wins", lost.name), row)
	var reply := _voice(state, loser_id, "loses", won.name)
	if not reply.is_empty() and String(reply["line"]) != "":
		Agenda.note_world(state, String(reply["line"]))
