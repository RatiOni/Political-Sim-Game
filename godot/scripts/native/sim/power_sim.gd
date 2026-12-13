class_name PowerSim
extends RefCounted

## The four powers' monthly moves (spec section 2). Every choice and outcome is
## a function of tracked state; this file draws no random numbers.

const VERBS: Array[String] = ["improve", "pressure", "sanction", "destabilise", "guarantee"]
const HOSTILE_VERBS := ["pressure", "sanction", "destabilise"]
const FIRST_TURN := 2
const MOVES_KEPT := 40
const RECENT_MONTHS := 6

const CONTESTED_WEIGHT := 0.30
const OPEN_WEIGHT := 0.15
const HELD_WEIGHT := 0.40
const BORDER_WEIGHT := 0.20
const PLAYER_WEIGHT := 0.55
const RECENCY_PENALTY := 0.35

const STANCE_MOOD := {"hawk": -0.15, "pragmatist": 0.0, "dove": 0.15}
const SANCTION_LINE := -0.80
const DESTABILISE_LINE := -0.55
const HOSTILE_LINE := -0.30
const PRESSURE_LINE := -0.10
## A small state contested with this power, or aligned to a rival, sours the mood:
## contests between powers read as pressure and destabilising.
const RIVAL_MOOD := -0.35
const SANCTION_LIFTS_ABOVE := -0.40

const IMPROVE_SHIFT := 0.015
const IMPROVE_RELATION := 0.03
const PRESSURE_SHIFT := 0.015
const PRESSURE_RELATION := -0.04
const DESTABILISE_SHIFT := 0.025
const DESTABILISE_RELATION := -0.06
const SANCTION_RELATION := -0.08
const GUARANTEE_SHIFT := 0.03
const GUARANTEE_RELATION := 0.06
const UNSETTLE := 0.02
const UNSETTLE_FLOOR := 0.22
const SANCTION_STABILITY := 0.03
const INSURGENCY_STEP := 0.02
const INSURGENCY_CAP := 0.6
const SANCTION_GROWTH := -0.002
const SANCTION_MONTHS := 12
## A power does not move against a state seated at its own table.
const TABLE_MILESTONE := {"krasova": "union_observer"}
## A leader the player has courted is gentler with the player: mood moves by
## this much per point of trust above or below even.
const TRUST_MOOD := 0.5
const OFFER := 1.0
const THREAT := -1.0
const COUNTER_MIN_SHARE := 0.25
const DAYS := {"concert": 6, "columbria": 12, "krasova": 18, "hanlin": 24}
const LARGE_VERBS := ["sanction", "destabilise", "guarantee"]
## A routine move lands silently once the month's wire holds this many lines.
const ROUTINE_LINE_CEILING := 4
const READ_ROWS := 12
const RESPOND_RATE := 0.004
const OFFER_DECAY := 0.7
const SPEAK_AT_GAIN := 0.015


## The state that speaks and acts for the power this month.
static func lead_of(state: GameState, power: String) -> Country:
	return state.world_country(String(state.foreign.leaders[power]["country_id"]))


## One or two moves for this power today. Moves at Ardenia stop the clock only
## when they are a sanction or destabilising.
static func act(state: GameState, power: String) -> Dictionary:
	var moved := {"lines": [] as Array[String], "stop": false}
	if state.foreign.influence.is_empty() or state.turn < FIRST_TURN:
		return moved
	_lift_thawed(state, power)
	var target := target_for(state, power)
	if target == null:
		return moved
	_move(state, power, target, verb_for(state, power, target), moved)
	var counter := _counter_target(state, power, target)
	if counter != null:
		_move(state, power, counter, "improve", moved)
	return moved


static func target_for(state: GameState, power: String) -> Country:
	var best: Country = null
	var best_score := -INF
	var ids: Array = state.foreign.influence.keys()
	ids.sort()
	# Counted once here rather than once per country.
	var recent := {}
	for r: Dictionary in state.foreign.world_moves:
		if String(r["power"]) == power and state.turn - int(r["turn"]) < RECENT_MONTHS:
			recent[r["target"]] = int(recent.get(r["target"], 0)) + 1
	for id in ids:
		var c := WorldSim.country_by_id(state, String(id))
		if c == null:
			continue
		var score := importance(state, power, c, int(recent.get(String(id), 0)))
		if score > best_score:
			best = c
			best_score = score
	return best


static func importance(state: GameState, power: String, c: Country, recent := -1) -> float:
	var shares: Dictionary = state.foreign.influence[c.id]
	var seen := SphereSim.classify(shares)
	var score := float(shares[power])
	match String(seen["status"]):
		"contested":
			score += CONTESTED_WEIGHT if power in [seen["sphere"], seen["rival"]] else 0.0
		"aligned":
			score += HELD_WEIGHT if seen["sphere"] == power and _threatened(state, power, c.id) else 0.0
		_:
			score += OPEN_WEIGHT
	if _borders(power, c.id):
		score += BORDER_WEIGHT
	if recent < 0:
		recent = _recent_moves(state, power, c.id)
	if c == state.country and recent == 0:
		score += PLAYER_WEIGHT
	return score - RECENCY_PENALTY * recent


## Shipped content is frozen, so who borders whom is worked out once per pair.
static var _border_cache := {}


static func _borders(power: String, id: String) -> bool:
	var key := power + ":" + id
	if not _border_cache.has(key):
		var data: Dictionary = ContentRepository.load_all().get("countries", {})
		var theirs: Array = (data.get(id, {}) as Dictionary).get("neighbours", [])
		var found := false
		for member in SphereSim.MEMBERS[power]:
			if member in theirs or id in (data.get(member, {}) as Dictionary).get("neighbours", []):
				found = true
				break
		_border_cache[key] = found
	return _border_cache[key]


static func _recent_moves(state: GameState, power: String, id: String) -> int:
	var n := 0
	for r: Dictionary in state.foreign.world_moves:
		if String(r["power"]) == power and String(r["target"]) == id and state.turn - int(r["turn"]) < RECENT_MONTHS:
			n += 1
	return n


static func _threatened(state: GameState, power: String, id: String) -> bool:
	for r: Dictionary in state.foreign.world_moves:
		if String(r["target"]) == id and String(r["power"]) != power and String(r["verb"]) in HOSTILE_VERBS \
				and state.turn - int(r["turn"]) < RECENT_MONTHS:
			return true
	return false


static func verb_for(state: GameState, power: String, c: Country) -> String:
	var lead := lead_of(state, power)
	var seen := SphereSim.classify(state.foreign.influence[c.id])
	if c != state.country and seen["status"] == "aligned" and seen["sphere"] == power \
			and _threatened(state, power, c.id) and not WorldSim._has_treaty(lead, c, "defense"):
		return "guarantee"
	if power == "hanlin" or (c == state.country and state.foreign.reached.has(String(TABLE_MILESTONE.get(power, "")))):
		return "improve"
	var rel: Country.BilateralRelation = lead.relations.get(c.id)
	var leader: Dictionary = state.foreign.leaders[power]
	var mood := (0.0 if rel == null else rel.score) + float(STANCE_MOOD[leader["stance"]])
	if c == state.country:
		mood += TRUST_MOOD * (float(leader["trust"]) - 0.5)
	elif _rivalled(seen, power):
		mood += RIVAL_MOOD
	if mood <= SANCTION_LINE and not _sanctioning(state, power, lead, c):
		return "sanction"
	if mood <= HOSTILE_LINE:
		return "destabilise" if power == "krasova" or mood <= DESTABILISE_LINE else "pressure"
	return "pressure" if mood <= PRESSURE_LINE else "improve"


static func _sanctioning(state: GameState, power: String, lead: Country, c: Country) -> bool:
	if c == state.country:
		return state.modifiers.any(func(m: Modifier) -> bool: return m.id == "power_sanction_%s" % power)
	var rel: Country.BilateralRelation = lead.relations.get(c.id)
	return rel != null and rel.sanctioned


static func _apply(state: GameState, power: String, lead: Country, c: Country, verb: String) -> void:
	match verb:
		"improve":
			SphereSim._shift(state, c.id, power, IMPROVE_SHIFT)
			_relate(state, lead, c, IMPROVE_RELATION)
			_ledger(state, c.id, power, OFFER)
		"pressure":
			SphereSim._shift(state, c.id, _top_rival(state, power, c), -PRESSURE_SHIFT)
			_relate(state, lead, c, PRESSURE_RELATION)
			_ledger(state, c.id, power, THREAT)
		"sanction":
			_sanction(state, power, c)
			_relate(state, lead, c, SANCTION_RELATION)
			_ledger(state, c.id, power, 2.0 * THREAT)
		"destabilise":
			SphereSim._shift(state, c.id, _top_rival(state, power, c), -DESTABILISE_SHIFT)
			_relate(state, lead, c, DESTABILISE_RELATION)
			_unsettle(state, power, c)
			_ledger(state, c.id, power, THREAT)
		"guarantee":
			_guarantee(state, lead, c)
			SphereSim._shift(state, c.id, power, GUARANTEE_SHIFT)
			_relate(state, lead, c, GUARANTEE_RELATION)
			_ledger(state, c.id, power, 2.0 * OFFER)


## Ardenia goes through DiplomacySim and the hostile log; everyone else is a plain shift.
static func _relate(state: GameState, lead: Country, c: Country, delta: float) -> void:
	if c != state.country:
		DiplomacySim.shift_between(lead, c, delta)
	elif delta > 0.0:
		DiplomacySim.shift(state, lead.id, delta)
	else:
		WorldSim._press_player(state, lead, delta)


static func _top_rival(state: GameState, power: String, c: Country) -> String:
	var shares: Dictionary = state.foreign.influence[c.id]
	var best := ""
	for p in SphereSim.POWERS:
		if p != power and (best == "" or float(shares[p]) > float(shares[best])):
			best = p
	return best


static func _ledger(state: GameState, id: String, power: String, amount: float) -> void:
	var row: Dictionary = state.foreign.offers.get(id, {})
	row[power] = float(row.get(power, 0.0)) + amount
	state.foreign.offers[id] = row


static func _sanction(state: GameState, power: String, c: Country) -> void:
	if c == state.country:
		state.modifiers.append(OrientationSim.timed_modifier("power_sanction_%s" % power,
			"%s's sanctions" % SphereSim.NAMES[power], "gdp_growth", SANCTION_GROWTH, SANCTION_MONTHS, false))
		return
	for member_id in SphereSim.MEMBERS[power]:
		var member := state.world_country(String(member_id))
		for rel in [member.relations.get(c.id), c.relations.get(String(member_id))]:
			if rel != null:
				(rel as Country.BilateralRelation).sanctioned = true
	c.stability = maxf(UNSETTLE_FLOOR, c.stability - SANCTION_STABILITY)


static func _unsettle(state: GameState, power: String, c: Country) -> void:
	if c != state.country:
		c.stability = maxf(UNSETTLE_FLOOR, c.stability - UNSETTLE)
	elif power == "krasova":
		state.insurgency_pressure = minf(INSURGENCY_CAP, state.insurgency_pressure + INSURGENCY_STEP)


static func _guarantee(state: GameState, lead: Country, c: Country) -> void:
	var treaty := {"id": "defense_%s_%s_%d" % [lead.id, c.id, state.turn],
		"name": "%s–%s Defence Guarantee" % [lead.name, c.name], "type": "defense",
		"parties": [lead.id, c.id], "turns_active": 0}
	for rel in [lead.relations.get(c.id), c.relations.get(lead.id)]:
		if rel != null:
			(rel as Country.BilateralRelation).treaties.append(treaty.duplicate(true))


static func _lift_thawed(state: GameState, power: String) -> void:
	for member_id in SphereSim.MEMBERS[power]:
		var member := state.world_country(String(member_id))
		for id in state.foreign.influence:
			var rel: Country.BilateralRelation = member.relations.get(id)
			if String(id) == state.country.id or rel == null or not rel.sanctioned or rel.score <= SANCTION_LIFTS_ABOVE:
				continue
			rel.sanctioned = false
			(WorldSim.country_by_id(state, String(id)).relations[String(member_id)] as Country.BilateralRelation).sanctioned = false


## A rival's hostile move this month, in a state this power holds, draws a second move.
static func _counter_target(state: GameState, power: String, already: Country) -> Country:
	var moves := state.foreign.world_moves
	for i in range(moves.size() - 1, -1, -1):
		var row: Dictionary = moves[i]
		if int(row["turn"]) != state.turn:
			return null
		if String(row["power"]) == power or not (String(row["verb"]) in HOSTILE_VERBS) or String(row["target"]) == already.id:
			continue
		if float((state.foreign.influence.get(String(row["target"]), {}) as Dictionary).get(power, 0.0)) >= COUNTER_MIN_SHARE:
			return WorldSim.country_by_id(state, String(row["target"]))
	return null


static func schedule(state: GameState) -> void:
	for power in DAYS:
		Agenda.schedule(state, Agenda.day_of_month(state, int(DAYS[power])), "power_moves", {"power": power})


static func _move(state: GameState, power: String, c: Country, verb: String, moved: Dictionary) -> void:
	var lead := lead_of(state, power)
	_apply(state, power, lead, c, verb)
	var leader: Dictionary = state.foreign.leaders[power]
	var on_player := c == state.country
	var large: bool = on_player or verb in LARGE_VERBS
	var said := LeaderSim.statement(state, leader, verb, c.name)
	var row := {"id": "%s:%d:%s" % [power, state.turn, c.id], "turn": state.turn, "day_index": state.day_index,
		"date_text": "%d %s" % [state.day, Agenda.MONTHS[clampi(state.month, 1, 12) - 1]],
		"power": power, "actor": lead.id, "actor_name": SphereSim.NAMES[power], "verb": verb,
		"target": c.id, "target_name": c.name, "leader_id": leader["id"], "speaker": leader["name"],
		"statement": said, "text": "", "large": large, "line": ""}
	if large or Agenda.world_lines(state).size() < ROUTINE_LINE_CEILING:
		var fields := {"actor": row["actor_name"], "target": c.name, "speaker": leader["name"], "statement": said,
			"portrait": LeaderSim.portrait(state, leader)}
		var key := "power_%s" % verb
		row["text"] = "%s %s" % [Voice.render(state, key, fields), LeaderSim.quote(leader, said)]
		if large:
			Voice.record(state, key, fields, row["text"])
		(moved["lines"] as Array).append(row["text"])
	state.foreign.world_moves.append(row)
	while state.foreign.world_moves.size() > MOVES_KEPT:
		state.foreign.world_moves.pop_front()
	moved["stop"] = bool(moved["stop"]) or (on_player and verb in ["sanction", "destabilise"])


## The close's step: each small state leans to whoever offers most and away from
## whoever threatens most, weighted by who governs it. Threats alone move nothing:
## a state needs somewhere to go. Ardenia's position is the player's.
static func respond(state: GameState) -> Array[String]:
	var notes: Array[String] = []
	var f := state.foreign
	var loudest := ""
	var loudest_power := ""
	var loudest_gain := 0.0
	var ids: Array = f.offers.keys()
	ids.sort()
	for id in ids:
		var c := WorldSim.country_by_id(state, String(id))
		if c != null and c != state.country:
			var family := String(Country.REGIME_FAMILIES.get(c.regime_type, "hybrid"))
			var best := ""
			var worst := ""
			var net := {}
			for p in SphereSim.POWERS:
				net[p] = float((f.offers[id] as Dictionary).get(p, 0.0)) * (1.0 + float(SphereSim.REGIME_LEAN[family][p]))
				best = p if best == "" or float(net[p]) > float(net[best]) else best
				worst = p if worst == "" or float(net[p]) < float(net[worst]) else worst
			if float(net[best]) > 0.0:
				var gain := RESPOND_RATE * float(net[best])
				SphereSim._shift(state, String(id), best, gain)
				if float(net[worst]) < 0.0:
					SphereSim._shift(state, String(id), worst, RESPOND_RATE * float(net[worst]))
				if gain > loudest_gain:
					loudest = c.name
					loudest_power = SphereSim.NAMES[best]
					loudest_gain = gain
		for p in f.offers[id]:
			f.offers[id][p] = float(f.offers[id][p]) * OFFER_DECAY
	if loudest_gain >= SPEAK_AT_GAIN:
		notes.append(Voice.say(state, "world_responds", {"country": loudest, "power": loudest_power}))
	return notes


## The `world_moves` section of the snapshot, newest first: moves that spoke.
static func read_model(state: GameState) -> Array:
	var rows: Array = []
	var moves := state.foreign.world_moves
	for i in range(moves.size() - 1, -1, -1):
		if String(moves[i]["text"]) != "":
			var row: Dictionary = (moves[i] as Dictionary).duplicate()
			row["line_open"] = PublicLineActions.is_open(state, row)
			row["options"] = PublicLineActions.options(state, row)
			rows.append(row)
		if rows.size() >= READ_ROWS:
			break
	return rows


## Contested with this power, or aligned to another one.
static func _rivalled(seen: Dictionary, power: String) -> bool:
	if seen["status"] == "contested":
		return power == seen["sphere"] or power == seen["rival"]
	return seen["status"] == "aligned" and seen["sphere"] != power
