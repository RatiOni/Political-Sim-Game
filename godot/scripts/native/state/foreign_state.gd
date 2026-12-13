class_name ForeignState
extends RefCounted


var powers: Dictionary = {}
var reached: Dictionary = {}
var members: Dictionary = {}
var isf: Dictionary = default_isf()
var western_qualifying_months: int = 0
var union_left_turn: int = -1
var hostile_log: Array = []
var seeded: bool = false
## country_id -> {power_id: share}. See SphereSim.
var influence: Dictionary = {}
## country_id -> {power_id: {share, pull}}: where a share rests, and what drew it then.
var influence_anchor: Dictionary = {}
## segment -> share of world weight when the spheres were first seeded.
var balance_start: Dictionary = {}
## seat -> leader record; see LeaderSim.
var leaders: Dictionary = {}
## The powers' recent moves, oldest first; see PowerSim.
var world_moves: Array = []
## country_id -> {power_id: net offers less threats}, decaying monthly.
var offers: Dictionary = {}
## Keys LeaderSim.roll; read once from state.rng when leaders are seeded.
var world_seed: int = 0
var approach_last_turn: int = -99
## The player's running foreign initiatives; see InitiativeSim.
var initiatives: Array = []

const CRISIS_KINDS: Array[String] = ["border", "trade", "war"]
const CRISIS_OUTCOMES: Array[String] = ["a", "b", "draw", "defused"]
const DEFECTION_CAUSES: Array[String] = ["coup", "election", "war", "offer"]
const MAX_OPEN_CRISES := 3
const CRISIS_LOG_KEPT := 24
const DEFECTIONS_KEPT := 24

## Open crises between other countries, oldest first; see WorldCrisisSim.
var crises: Array = []
## Ended crises, oldest first, at most CRISIS_LOG_KEPT.
var crisis_log: Array = []
var crisis_seq: int = 0
## "a|b" (WorldSim.arc_key) -> heat towards a crisis; see WorldCrisisSim.
var crisis_heat: Dictionary = {}
## "a|b" -> the turn that pair's last crisis ended.
var crisis_cooled: Dictionary = {}
## Aligned countries that left their sphere, oldest first; see DefectionSim.
var defections: Array = []
var defection_count: int = 0
## country_id -> the turn it last defected.
var defected_turn: Dictionary = {}
## country_id -> months in a row a rival power has outbid its patron.
var offer_streak: Dictionary = {}


static func default_isf() -> Dictionary:
	return {"reviews_held": 0, "passed": 0, "failed": 0, "renegotiations": 0,
		"suspended": false, "disbursed": 0.0, "last_review_turn": -1, "last_result": ""}


static func new_crisis(id: String, kind: String, a: String, b: String, turn: int) -> Dictionary:
	return {"id": id, "kind": kind, "path": [kind], "a": a, "b": b, "started_turn": turn, "kind_turn": turn,
		"months": 0, "backs": {}, "announced": [], "player_side": "", "approach": "", "asker": {},
		"touched": false, "voiced": [], "last_statement": {}}


func to_dict() -> Dictionary:
	return {
		"powers": powers.duplicate(true),
		"reached": reached.duplicate(),
		"members": members.duplicate(true),
		"isf": isf.duplicate(),
		"western_qualifying_months": western_qualifying_months,
		"union_left_turn": union_left_turn,
		"hostile_log": hostile_log.duplicate(true),
		"seeded": seeded,
		"influence": influence.duplicate(true),
		"influence_anchor": influence_anchor.duplicate(true),
		"balance_start": balance_start.duplicate(),
		"leaders": leaders.duplicate(true),
		"world_moves": world_moves.duplicate(true),
		"offers": offers.duplicate(true),
		"world_seed": world_seed,
		"approach_last_turn": approach_last_turn,
		"initiatives": initiatives.duplicate(true),
		"crises": crises.duplicate(true),
		"crisis_log": crisis_log.duplicate(true),
		"crisis_seq": crisis_seq,
		"crisis_heat": crisis_heat.duplicate(),
		"crisis_cooled": crisis_cooled.duplicate(),
		"defections": defections.duplicate(true),
		"defection_count": defection_count,
		"defected_turn": defected_turn.duplicate(),
		"offer_streak": offer_streak.duplicate(),
	}


static func from_dict(data: Variant) -> ForeignState:
	var out := ForeignState.new()
	if data == null:
		return out
	if not (data is Dictionary):
		push_error("ForeignState.from_dict: expected a Dictionary")
		return null
	var d: Dictionary = data
	for field in ["powers", "reached", "members", "isf", "influence", "influence_anchor", "balance_start", "leaders", "offers"]:
		if not (d.get(field, {}) is Dictionary):
			push_error("ForeignState.from_dict: malformed %s" % field)
			return null
	var power_rows: Dictionary = d.get("powers", {})
	for id in power_rows:
		var row: Variant = power_rows[id]
		if not (row is Dictionary):
			push_error("ForeignState.from_dict: malformed power '%s'" % id)
			return null
		out.powers[String(id)] = {"dependence": float(row.get("dependence", 0.0)),
			"commitment": float(row.get("commitment", 0.0)), "leverage": float(row.get("leverage", 0.0))}
	var milestones: Dictionary = d.get("reached", {})
	for id in milestones:
		out.reached[String(id)] = int(milestones[id])
	var blocs: Dictionary = d.get("members", {})
	for id in blocs:
		if not (blocs[id] is Array):
			push_error("ForeignState.from_dict: malformed members of '%s'" % id)
			return null
		var ids: Array = []
		for country_id in blocs[id]:
			ids.append(String(country_id))
		out.members[String(id)] = ids
	var isf_data: Dictionary = d.get("isf", {})
	for key in out.isf.keys():
		if not isf_data.has(key):
			continue
		match typeof(out.isf[key]):
			TYPE_INT:
				out.isf[key] = int(isf_data[key])
			TYPE_FLOAT:
				out.isf[key] = float(isf_data[key])
			TYPE_BOOL:
				out.isf[key] = bool(isf_data[key])
			_:
				out.isf[key] = String(isf_data[key])
	out.western_qualifying_months = int(d.get("western_qualifying_months", 0))
	out.union_left_turn = int(d.get("union_left_turn", -1))
	var entries: Variant = d.get("hostile_log", [])
	if not (entries is Array):
		push_error("ForeignState.from_dict: malformed hostile_log")
		return null
	for entry in entries:
		if not (entry is Dictionary):
			push_error("ForeignState.from_dict: malformed hostile_log entry")
			return null
		out.hostile_log.append({"turn": int(entry.get("turn", 0)), "actor": String(entry.get("actor", "")),
			"relation": float(entry.get("relation", 0.0)), "economy": float(entry.get("economy", 0.0)),
			"stability": float(entry.get("stability", 0.0))})
	var held: Dictionary = d.get("influence", {})
	for id in held:
		if not (held[id] is Dictionary):
			push_error("ForeignState.from_dict: malformed influence of '%s'" % id)
			return null
		var held_shares := {}
		for power in held[id]:
			held_shares[String(power)] = float(held[id][power])
		out.influence[String(id)] = held_shares
	var anchors: Dictionary = d.get("influence_anchor", {})
	for id in anchors:
		if not (anchors[id] is Dictionary):
			push_error("ForeignState.from_dict: malformed anchor of '%s'" % id)
			return null
		var row := {}
		for power in anchors[id]:
			if not (anchors[id][power] is Dictionary):
				push_error("ForeignState.from_dict: malformed anchor of '%s'" % id)
				return null
			row[String(power)] = {"share": float(anchors[id][power].get("share", 0.0)),
				"pull": float(anchors[id][power].get("pull", 0.0))}
		out.influence_anchor[String(id)] = row
	var start: Dictionary = d.get("balance_start", {})
	for key in start:
		out.balance_start[String(key)] = float(start[key])
	var seated: Dictionary = d.get("leaders", {})
	for seat in seated:
		var person: Variant = seated[seat]
		if not (person is Dictionary) or not (person.get("memory", []) is Array):
			push_error("ForeignState.from_dict: malformed leader '%s'" % seat)
			return null
		var clean: Dictionary = (person as Dictionary).duplicate(true)
		clean["trust"] = float(person.get("trust", 0.5))
		clean["rotating"] = bool(person.get("rotating", false))
		clean["since_turn"] = int(person.get("since_turn", 0))
		clean["last_approach_turn"] = int(person.get("last_approach_turn", -99))
		clean["memory"] = (person.get("memory", []) as Array).map(func(m: Dictionary) -> Dictionary:
			return {"turn": int(m.get("turn", 0)), "delta": float(m.get("delta", 0.0)), "note": String(m.get("note", ""))})
		out.leaders[String(seat)] = clean
	var moves: Variant = d.get("world_moves", [])
	if not (moves is Array):
		push_error("ForeignState.from_dict: malformed world_moves")
		return null
	for row in moves:
		if not (row is Dictionary):
			push_error("ForeignState.from_dict: malformed world move")
			return null
		var move: Dictionary = (row as Dictionary).duplicate()
		move["turn"] = int(row.get("turn", 0))
		move["day_index"] = int(row.get("day_index", 0))
		move["large"] = bool(row.get("large", false))
		out.world_moves.append(move)
	var ledger: Dictionary = d.get("offers", {})
	for id in ledger:
		if not (ledger[id] is Dictionary):
			push_error("ForeignState.from_dict: malformed offers of '%s'" % id)
			return null
		var per_power := {}
		for power in ledger[id]:
			per_power[String(power)] = float(ledger[id][power])
		out.offers[String(id)] = per_power
	var running: Variant = d.get("initiatives", [])
	if not (running is Array):
		push_error("ForeignState.from_dict: malformed initiatives")
		return null
	for row in running:
		if not (row is Dictionary):
			push_error("ForeignState.from_dict: malformed initiative")
			return null
		out.initiatives.append({"id": String(row.get("id", "")), "kind": String(row.get("kind", "")),
			"terms": String(row.get("terms", "")), "country_id": String(row.get("country_id", "")),
			"started_turn": int(row.get("started_turn", 0)), "months": int(row.get("months", 1)),
			"progress": float(row.get("progress", 0.0)), "load": float(row.get("load", 0.0)),
			"pace_sum": float(row.get("pace_sum", 0.0)), "ticks": int(row.get("ticks", 0))})
	for field in ["crises", "crisis_log", "defections"]:
		if not (d.get(field, []) is Array):
			push_error("ForeignState.from_dict: malformed %s" % field)
			return null
	for field in ["crisis_heat", "crisis_cooled", "defected_turn", "offer_streak"]:
		if not (d.get(field, {}) is Dictionary):
			push_error("ForeignState.from_dict: malformed %s" % field)
			return null
	for row in d.get("crises", []):
		if not (row is Dictionary):
			push_error("ForeignState.from_dict: malformed crisis")
			return null
		out.crises.append(_clean_crisis(row))
	for row in d.get("crisis_log", []):
		if not (row is Dictionary):
			push_error("ForeignState.from_dict: malformed crisis log row")
			return null
		out.crisis_log.append(_clean_log(row))
	for row in d.get("defections", []):
		if not (row is Dictionary):
			push_error("ForeignState.from_dict: malformed defection")
			return null
		out.defections.append(_clean_defection(row))
	for key in d.get("crisis_heat", {}):
		out.crisis_heat[String(key)] = float(d["crisis_heat"][key])
	for key in d.get("crisis_cooled", {}):
		out.crisis_cooled[String(key)] = int(d["crisis_cooled"][key])
	for key in d.get("defected_turn", {}):
		out.defected_turn[String(key)] = int(d["defected_turn"][key])
	for key in d.get("offer_streak", {}):
		out.offer_streak[String(key)] = int(d["offer_streak"][key])
	out.crisis_seq = int(d.get("crisis_seq", 0))
	out.defection_count = int(d.get("defection_count", 0))
	out.world_seed = int(d.get("world_seed", 0))
	out.approach_last_turn = int(d.get("approach_last_turn", -99))
	out.seeded = bool(d.get("seeded", false))
	return out


static func _strings(value: Variant) -> Array:
	var out: Array = []
	if value is Array:
		for item in value:
			out.append(String(item))
	return out


static func _text_map(value: Variant) -> Dictionary:
	var out := {}
	if value is Dictionary:
		for key in value:
			out[String(key)] = String(value[key])
	return out


static func _clean_crisis(row: Dictionary) -> Dictionary:
	var asker: Variant = row.get("asker", {})
	var said: Variant = row.get("last_statement", {})
	return {"id": String(row.get("id", "")), "kind": String(row.get("kind", "")), "path": _strings(row.get("path", [])),
		"a": String(row.get("a", "")), "b": String(row.get("b", "")),
		"started_turn": int(row.get("started_turn", 0)), "kind_turn": int(row.get("kind_turn", 0)),
		"months": int(row.get("months", 0)), "backs": _text_map(row.get("backs", {})),
		"announced": _strings(row.get("announced", [])), "player_side": String(row.get("player_side", "")),
		"approach": String(row.get("approach", "")),
		"asker": _text_map(asker) if asker is Dictionary and not (asker as Dictionary).is_empty() else {},
		"touched": bool(row.get("touched", false)), "voiced": _strings(row.get("voiced", [])),
		"last_statement": _text_map(said) if said is Dictionary and not (said as Dictionary).is_empty() else {}}


static func _clean_log(row: Dictionary) -> Dictionary:
	return {"id": String(row.get("id", "")), "kind": String(row.get("kind", "")), "path": _strings(row.get("path", [])),
		"a": String(row.get("a", "")), "b": String(row.get("b", "")),
		"started_turn": int(row.get("started_turn", 0)), "ended_turn": int(row.get("ended_turn", 0)),
		"outcome": String(row.get("outcome", "")), "winner": String(row.get("winner", "")),
		"loser": String(row.get("loser", "")), "player_side": String(row.get("player_side", "")),
		"touched": bool(row.get("touched", false)), "approach": String(row.get("approach", "")),
		"voiced": _strings(row.get("voiced", []))}


static func _clean_defection(row: Dictionary) -> Dictionary:
	return {"id": String(row.get("id", "")), "country_id": String(row.get("country_id", "")),
		"from": String(row.get("from", "")), "to": String(row.get("to", "")), "cause": String(row.get("cause", "")),
		"turn": int(row.get("turn", 0)), "day_index": int(row.get("day_index", 0)),
		"date_text": String(row.get("date_text", "")), "leader": String(row.get("leader", "")),
		"statement": String(row.get("statement", ""))}
