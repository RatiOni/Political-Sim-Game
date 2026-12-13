class_name CrisisApproach
extends RefCounted

## A crisis that touches Ardenia asks the player to take a side (spec section 2:
## "where it touches Ardenia an approach"). The three events carry
## `approach.want = "crisis"`, so the generic draw and ApproachSim._specific skip
## them and this file books them, under the same throttles ApproachSim uses.
## Answering costs only trust (spec section 4). No random numbers except the
## arrival day, from LeaderSim.roll.

const EVENTS := {"border": "approach_crisis_border", "trade": "approach_crisis_trade", "war": "approach_crisis_war"}
const TOUCH_TRADE := 300.0
const EVENT_COOLDOWN := 18
const HANDLERS: Array[String] = ["crisis_back_asker", "crisis_back_other"]


## Every country that lists Ardenia as a neighbour, or that Ardenia lists.
static func ardenia_neighbours(state: GameState) -> Array[String]:
	var data: Dictionary = ContentRepository.load_all().get("countries", {})
	var mine: Array = (data.get(state.country.id, {}) as Dictionary).get("neighbours", [])
	var out: Array[String] = []
	for id in data:
		if String(id) != state.country.id and (String(id) in mine or state.country.id in (data[id] as Dictionary).get("neighbours", [])):
			out.append(String(id))
	return out


## A party borders Ardenia, Ardenia trades with it or holds a treaty with it, or the player has taken a side.
static func touches(state: GameState, row: Dictionary) -> bool:
	if String(row["player_side"]) != "":
		return true
	var near := ardenia_neighbours(state)
	for id in [String(row["a"]), String(row["b"])]:
		if id in near:
			return true
		var rel: Country.BilateralRelation = state.country.relations.get(id)
		if rel != null and (rel.trade_volume >= TOUCH_TRADE or not rel.treaties.is_empty()):
			return true
	return false


## Who asks: a party with a seated leader first (a, then b), else a backing
## power's lead state (first by id). {"country_id", "side"} or {}.
static func asker(state: GameState, row: Dictionary) -> Dictionary:
	var candidates: Array = [[String(row["a"]), "a"], [String(row["b"]), "b"]]
	var backs: Dictionary = row["backs"]
	var ids: Array = backs.keys()
	ids.sort()
	for id in ids:
		if String(id) in SphereSim.POWERS:
			candidates.append([PowerSim.lead_of(state, String(id)).id, String(backs[id])])
	for candidate in candidates:
		if not LeaderSim.for_country(state, String(candidate[0])).is_empty():
			return {"country_id": String(candidate[0]), "side": String(candidate[1])}
	return {}


## The close's step, in office only: remember which crises touch Ardenia, and
## book one approach if ApproachSim would allow one.
static func monthly(state: GameState) -> void:
	var f := state.foreign
	if f == null or state.player == null or not state.player.in_government:
		return
	var rows: Array = f.crises.duplicate()
	rows.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return String(x["id"]) < String(y["id"]))
	for row in rows:
		row["touched"] = bool(row["touched"]) or touches(state, row)
	if state.pending_situations.size() >= EventsSim.MAX_PENDING or ApproachSim.open_count(state) >= ApproachSim.MAX_OPEN \
			or state.turn - f.approach_last_turn < ApproachSim.MIN_GAP_MONTHS:
		return
	for row in rows:
		if String(row["approach"]) != "" or not bool(row["touched"]):
			continue
		var who := asker(state, row)
		var id := String(EVENTS[String(row["kind"])])
		if who.is_empty() or EventsSim.event_by_id(id).is_empty() \
				or state.turn - int(state.event_fire_history.get(id, -999)) < EVENT_COOLDOWN:
			continue
		_send(state, row, who, id)
		return


static func _send(state: GameState, row: Dictionary, who: Dictionary, event_id: String) -> void:
	var f := state.foreign
	var last := Calendar.days_in_month(state.year, state.month)
	var first := EventsSim.FIRST_ARRIVAL_DAY
	var day := EventsSim._spaced_day(first + floori(LeaderSim.roll(state, "crisis_day") * maxi(1, last - first + 1)), last, [])
	f.approach_last_turn = state.turn
	LeaderSim.for_country(state, String(who["country_id"]))["last_approach_turn"] = state.turn
	state.event_fire_history[event_id] = state.turn
	row["approach"] = "sent"
	row["asker"] = who.duplicate()
	Agenda.schedule(state, Agenda.day_of_month(state, day), "situation_arrives",
		{"event_id": event_id, "target_country_id": String(who["country_id"]), "follows_on": false})


## The answer: `which` is "asker" (take the asker's side) or "other". A crisis
## that has ended since the approach arrived is a quiet no-op.
static func back(state: GameState, asker_id: String, which: String) -> String:
	for row in state.foreign.crises:
		var who: Dictionary = row.get("asker", {})
		if String(who.get("country_id", "")) != asker_id:
			continue
		var side := String(who["side"])
		if which == "other":
			side = "b" if side == "a" else "a"
		row["player_side"] = side
		return "Ardenia backs %s." % state.world_country(String(row[side])).name
	return ""
