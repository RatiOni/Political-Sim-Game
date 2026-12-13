class_name LeaderSim
extends RefCounted

## The world's faces (spec section 3): seven fixed seats and up to three
## rotating ones. Outcomes follow tracked state. `roll` only decides when a coup
## or a death starts, from a throwaway generator, so state.rng is never touched.

const FIXED_SEATS: Array[String] = ["concert", "columbria", "krasova", "hanlin", "veldoria", "ozmara", "merova"]
const ROTATING_SEATS := 3
const INVOLVED_FLOOR := 0.35
const STANCES: Array[String] = ["hawk", "pragmatist", "dove"]
const WANTS: Array[String] = ["alignment", "trade", "quiet", "territory"]
const STANCE_TRUST := {"hawk": -0.10, "pragmatist": 0.0, "dove": 0.10}
const RELATION_TRUST := 0.35
const MEMORY_KEPT := 6
## A seated leader whose country sits this cold with another's counts as a rival.
const RIVAL_LINE := -0.3
const RIVAL_SHARE := 0.5
## A seated leader whose country sits this warm with another's counts as an ally.
const ALLY_LINE := 0.5
const ALLY_SHARE := 0.3
const TRADE_INVOLVEMENT := 0.5
const TREATY_INVOLVEMENT := 0.25
const NEAR_INVOLVEMENT := 0.25
const TRUST_EASE := 0.02
const ELECTION_MONTHS := 48
const INCUMBENT_LOSES_BELOW := 0.45
const HYBRID_LOSES_BELOW := 0.35
const COUP_CHANCE := 0.04
## About one leader in twelve hundred months of office: five deaths in a campaign.
const DEATH_CHANCE := 0.0012
const PRESIDENCY_YEARS := 2
const OFFER_TRUST := 0.6
const DEMAND_TRUST := 0.35
const GRUDGE_DELTA := -0.10
const GRUDGE_MONTHS := 12
const VERB_TRUST := {"improve_relations": 0.05, "trade_agreement": 0.06, "foreign_loan": 0.03, "condemn": -0.10,
	"defense_pact": 0.10, "impose_sanctions": -0.18, "lift_sanctions": 0.06, "hold_summit": 0.08, "break_treaty": -0.15}
## The acts a leader answers in public, and the statement key they answer with.
const VERB_SPOKEN := {"condemn": "condemned", "impose_sanctions": "sanctioned", "break_treaty": "betrayed", "hold_summit": "summit",
	"trade_agreement": "signed", "foreign_loan": "lent", "defense_pact": "guaranteed"}
const ORIENTATION_TRUST := {
	"concert_application": {"concert": 0.05, "krasova": -0.05}, "concert_agreement": {"concert": 0.12, "krasova": -0.12},
	"meridian_partnership": {"columbria": 0.08, "krasova": -0.08}, "meridian_guarantee": {"columbria": 0.12, "krasova": -0.15},
	"union_observer": {"krasova": 0.10, "concert": -0.08}, "union_member": {"krasova": 0.15, "concert": -0.12},
	"union_leave": {"krasova": -0.15, "concert": 0.08},
}


static func catalog() -> Dictionary:
	return ContentRepository.load_all().get("catalogs", {}).get("leaders", {}).get("countries", {})


static func statements() -> Dictionary:
	return ContentRepository.load_all().get("catalogs", {}).get("statements", {}).get("statements", {})


static func ensure(state: GameState) -> void:
	var f := state.foreign
	if not f.leaders.is_empty():
		return
	f.world_seed = int(state.rng.to_dict()["state"]) & 0x7FFFFFFF if state.rng != null else 0
	for seat in FIXED_SEATS:
		f.leaders[seat] = _seated(state, seat, String(SphereSim.MEMBERS["concert"][0]) if seat == "concert" else seat, false)
	refresh_rotating(state)


static func _seated(state: GameState, seat: String, country_id: String, rotating: bool) -> Dictionary:
	var c := state.world_country(country_id)
	var person := _person(country_id, c.leader_name)
	return {"id": "%s:%s" % [country_id, c.leader_name], "seat": seat, "country_id": country_id, "name": c.leader_name,
		"gender": person["gender"], "stance": person["stance"],
		"want": want_of(state, seat, country_id, String(person["stance"])),
		"trust": starting_trust(state, country_id, String(person["stance"])),
		"rotating": rotating, "since_turn": state.turn, "last_approach_turn": -99, "memory": []}


## A named successor's details, else the country's first leader's.
static func _person(country_id: String, name: String) -> Dictionary:
	var row: Dictionary = catalog().get(country_id, {})
	for s in row.get("successors", []):
		if String(s[0]) == name:
			return {"gender": String(s[1]), "stance": String(s[2])}
	return {"gender": String(row.get("gender", "m")), "stance": String(row.get("stance", "pragmatist"))}


static func want_of(state: GameState, seat: String, country_id: String, stance: String) -> String:
	var c := state.world_country(country_id)
	if String(c.agenda.get("rival", "")) == state.country.id:
		return "territory" if stance == "hawk" else "alignment"
	if seat in ["concert", "columbria"]:
		return "alignment"
	match WorldSim.agenda_type(c):
		"trader":
			return "trade"
		"survivor":
			return "quiet"
	return "alignment"


static func starting_trust(state: GameState, country_id: String, stance: String) -> float:
	var rel: Country.BilateralRelation = state.country.relations.get(country_id)
	var score := 0.0 if rel == null else rel.score
	return clampf(0.5 + RELATION_TRUST * score + float(STANCE_TRUST[stance]), 0.0, 1.0)


## The Concert's three states answer through its one seat.
static func for_country(state: GameState, country_id: String) -> Dictionary:
	var seat := "concert" if country_id in SphereSim.MEMBERS["concert"] else country_id
	return state.foreign.leaders.get(seat, {})


## Whoever speaks for a country: its seated leader, else its head of government
## as a name, a stance and a face. Both read the same in `statement` and `portrait`.
static func speaker(state: GameState, country_id: String) -> Dictionary:
	var seated := for_country(state, country_id)
	if not seated.is_empty():
		return seated
	var c := state.world_country(country_id)
	if c == null:
		return {}
	var person := _person(country_id, c.leader_name)
	return {"id": "%s:%s" % [country_id, c.leader_name], "seat": country_id, "country_id": country_id,
		"name": c.leader_name, "gender": person["gender"], "stance": person["stance"], "memory": []}


static func involvement(state: GameState, c: Country, near: Array[String]) -> float:
	var rel: Country.BilateralRelation = state.country.relations.get(c.id)
	if rel == null:
		return 0.0
	var out := absf(rel.score) + TRADE_INVOLVEMENT * minf(1.0, rel.trade_volume / DiplomacySim.TRADE_CEILING) \
		+ TREATY_INVOLVEMENT * rel.treaties.size()
	return out + NEAR_INVOLVEMENT if c.id in near else out


static func refresh_rotating(state: GameState) -> void:
	var f := state.foreign
	var near := SphereSim.neighbourhood(state)
	var ranked: Array = []
	for c in state.world:
		if c.id in SphereSim.MEMBERS["concert"] or c.id in FIXED_SEATS:
			continue
		var score := involvement(state, c, near)
		if score >= INVOLVED_FLOOR:
			ranked.append([score, c.id])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var keep := {}
	for row in ranked.slice(0, ROTATING_SEATS):
		keep[row[1]] = true
	for seat in f.leaders.keys():
		if bool(f.leaders[seat]["rotating"]) and not keep.has(seat):
			f.leaders.erase(seat)
	for id in keep:
		if not f.leaders.has(id):
			f.leaders[id] = _seated(state, String(id), String(id), true)


static func roll(state: GameState, salt: String) -> float:
	var local := RandomNumberGenerator.new()
	local.seed = ("%d|%d|%s" % [state.foreign.world_seed, state.turn, salt]).hash()
	return local.randf()


static func adjust(state: GameState, leader: Dictionary, delta: float, note: String) -> void:
	leader["trust"] = clampf(float(leader["trust"]) + delta, 0.0, 1.0)
	var memory: Array = leader["memory"]
	memory.append({"turn": state.turn, "delta": delta, "note": note})
	while memory.size() > MEMORY_KEPT:
		memory.pop_front()


static func rivals_of(state: GameState, leader: Dictionary) -> Array:
	var c := state.world_country(String(leader["country_id"]))
	var out: Array = []
	for seat in state.foreign.leaders:
		var other: Dictionary = state.foreign.leaders[seat]
		var rel: Country.BilateralRelation = c.relations.get(String(other["country_id"]))
		if String(other["id"]) != String(leader["id"]) and rel != null and rel.score < RIVAL_LINE:
			out.append(other)
	return out


static func allies_of(state: GameState, leader: Dictionary) -> Array:
	var c := state.world_country(String(leader["country_id"]))
	var out: Array = []
	if c == null:
		return out
	for seat in state.foreign.leaders:
		var other: Dictionary = state.foreign.leaders[seat]
		var rel: Country.BilateralRelation = c.relations.get(String(other["country_id"]))
		if String(other["id"]) != String(leader["id"]) and rel != null and rel.score >= ALLY_LINE:
			out.append(other)
	return out


## [{leader, delta}] for what the player did to a country: its leader by delta,
## their rivals the other way by half, and with `with_allies` their allies by
## ALLY_SHARE. The act and its hover both read this, so they cannot differ.
static func judgment(state: GameState, country_id: String, delta: float, with_allies := false) -> Array:
	var out: Array = []
	var leader := for_country(state, country_id)
	if leader.is_empty():
		return out
	out.append({"leader": leader, "delta": delta})
	for rival in rivals_of(state, leader):
		out.append({"leader": rival, "delta": -delta * RIVAL_SHARE})
	if with_allies:
		for ally in allies_of(state, leader):
			out.append({"leader": ally, "delta": delta * ALLY_SHARE})
	return out


## What the player did to a country: its leader moves by delta, their rivals the other way.
static func judge(state: GameState, country_id: String, delta: float, note: String, with_allies := false, scale := 1.0) -> void:
	for row in judgment(state, country_id, delta * scale, with_allies):
		adjust(state, row["leader"], float(row["delta"]), note)


## W10: a country's own pool ("pressure_krasova") before the stance pool.
static func pool_for(pools: Dictionary, key: String, leader: Dictionary) -> Array:
	var own: Variant = pools.get("%s_%s" % [key, String(leader.get("country_id", ""))], null)
	if own is Array and not (own as Array).is_empty():
		return own
	return pools.get("%s_%s" % [key, String(leader.get("stance", ""))], [])


static func statement(state: GameState, leader: Dictionary, key: String, target_name: String) -> String:
	var pool := pool_for(statements(), key, leader)
	if pool.is_empty():
		return ""
	return String(pool[Voice.variant_index(state.turn, "said:%s:%s" % [key, leader["id"]], state.day, pool.size())]).format({"target": target_name})


static func quote(leader: Dictionary, said: String) -> String:
	return "%s: \"%s\"" % [leader["name"], said]


static func portrait(state: GameState, leader: Dictionary) -> Dictionary:
	if leader.is_empty():
		return {}
	return {"seed": leader["id"], "gender": leader["gender"], "sphere": SphereSim.segment_of(state, String(leader["country_id"]))}


## The close's step: trust fades towards where it rests, seats refresh in
## January, and any country may change hands.
static func monthly(state: GameState) -> Array[String]:
	var notes: Array[String] = []
	_ease_trust(state)
	PublicLineActions.lapse(state)
	if state.month == 1:
		_pass_presidency(state, notes)
		refresh_rotating(state)
	for c in state.world:
		_turnover(state, c, notes)
	return notes


static func _ease_trust(state: GameState) -> void:
	for seat in state.foreign.leaders:
		var leader: Dictionary = state.foreign.leaders[seat]
		var rest := starting_trust(state, String(leader["country_id"]), String(leader["stance"]))
		leader["trust"] = float(leader["trust"]) + (rest - float(leader["trust"])) * TRUST_EASE


static func _pass_presidency(state: GameState, notes: Array[String]) -> void:
	if state.year % PRESIDENCY_YEARS != 0:
		return
	var members: Array = SphereSim.MEMBERS["concert"]
	var current := String(state.foreign.leaders["concert"]["country_id"])
	var next_id := String(members[(members.find(current) + 1) % members.size()])
	state.foreign.leaders["concert"] = _seated(state, "concert", next_id, false)
	var c := state.world_country(next_id)
	notes.append(Voice.say(state, "leader_presidency", {"country": c.name, "new": c.leader_name}))


static func _turnover(state: GameState, c: Country, notes: Array[String]) -> void:
	if c.in_civil_war:
		return
	if ForeignArcs._fragile(c) and roll(state, "coup:" + c.id) < COUP_CHANCE:
		coup(state, c, notes)
	elif roll(state, "death:" + c.id) < DEATH_CHANCE:
		take_over(state, c, "death", notes)
	elif _election_lost(state, c):
		take_over(state, c, "election", notes)


static func _election_lost(state: GameState, c: Country) -> bool:
	var family := String(Country.REGIME_FAMILIES.get(c.regime_type, "hybrid"))
	var offset := absi(c.id.hash()) % ELECTION_MONTHS
	if family == "autocracy" or state.turn <= 0 or (state.turn + offset) % ELECTION_MONTHS != 0:
		return false
	if family == "hybrid":
		return c.stability < HYBRID_LOSES_BELOW
	return c.stability < INCUMBENT_LOSES_BELOW or (state.turn + offset) / ELECTION_MONTHS % 2 == 0


static func coup(state: GameState, c: Country, notes: Array[String]) -> void:
	c.regime_type = ForeignArcs.COUP_REGIME
	c.stability = maxf(c.stability, ForeignArcs.COUP_ORDER)
	take_over(state, c, "coup", notes)


static func take_over(state: GameState, c: Country, how: String, notes: Array[String]) -> void:
	var old := c.leader_name
	c.leader_name = _successor(state, c)
	var leaders := state.foreign.leaders
	if leaders.has(c.id):
		leaders[c.id] = _seated(state, c.id, c.id, bool(leaders[c.id]["rotating"]))
	if leaders.has("concert") and String(leaders["concert"]["country_id"]) == c.id:
		leaders["concert"] = _seated(state, "concert", c.id, false)
	notes.append(Voice.say(state, "leader_%s" % how, {"country": c.name, "old": old, "new": c.leader_name}))
	DefectionSim.on_new_government(state, c, how, notes)


static func _successor(state: GameState, c: Country) -> String:
	var options: Array = (catalog().get(c.id, {}) as Dictionary).get("successors", []).filter(
		func(s: Array) -> bool: return String(s[0]) != c.leader_name)
	if options.is_empty():
		return c.leader_name
	return String(options[floori(roll(state, "next:" + c.id) * options.size())][0])


## Who speaks for a catalogue event: its named seat, else the leader of its target.
static func leader_for(state: GameState, event: Dictionary, target: String) -> Dictionary:
	if not event.has("approach"):
		return {}
	var seat := String(event["approach"].get("seat", ""))
	return state.foreign.leaders.get(seat, {}) if seat != "" else for_country(state, target)


static func holds_grudge(state: GameState, leader: Dictionary) -> bool:
	return (leader["memory"] as Array).any(func(m: Dictionary) -> bool:
		return float(m["delta"]) <= GRUDGE_DELTA and state.turn - int(m["turn"]) < GRUDGE_MONTHS)


static func on_diplomacy(state: GameState, verb: String, country_id: String, scale := 1.0) -> void:
	judge(state, country_id, float(VERB_TRUST.get(verb, 0.0)), String(DiplomacyActions.LABELS.get(verb, verb)), true, scale)
	if VERB_SPOKEN.has(verb):
		speak(state, country_id, String(VERB_SPOKEN[verb]))


static func on_orientation(state: GameState, verb: String) -> void:
	var moved: Dictionary = ORIENTATION_TRUST.get(verb, {})
	for seat in moved:
		adjust(state, state.foreign.leaders[seat], float(moved[seat]), String(OrientationActions.LABELS.get(verb, verb.replace("_", " "))))


## A leader answers the player by name, on the wire and in the month's news.
static func speak(state: GameState, country_id: String, key: String) -> void:
	var leader := for_country(state, country_id)
	if leader.is_empty():
		return
	var said := statement(state, leader, key, state.country.name)
	if said == "":
		return
	var line := quote(leader, said)
	Voice.record(state, "leader_statement", {"speaker": leader["name"], "statement": said, "portrait": portrait(state, leader)}, line)
	Agenda.note_world(state, line)


## The `leaders` section of the snapshot: fixed seats in order, then rotating by id.
static func read_model(state: GameState) -> Array:
	var f := state.foreign
	var seats: Array = []
	seats.append_array(FIXED_SEATS)
	var rotating: Array = f.leaders.keys().filter(func(k: Variant) -> bool: return bool(f.leaders[k]["rotating"]))
	rotating.sort()
	seats.append_array(rotating)
	var rows: Array = []
	for seat in seats:
		if f.leaders.has(seat):
			var leader: Dictionary = f.leaders[seat]
			rows.append({"id": leader["id"], "seat": leader["seat"], "country_id": leader["country_id"],
				"country_name": state.world_country(String(leader["country_id"])).name, "name": leader["name"],
				"gender": leader["gender"], "portrait_seed": leader["id"], "stance": leader["stance"], "want": leader["want"],
				"trust": leader["trust"], "rotating": leader["rotating"],
				"sphere": SphereSim.segment_of(state, String(leader["country_id"])), "memory": (leader["memory"] as Array).duplicate(true)})
	return rows
