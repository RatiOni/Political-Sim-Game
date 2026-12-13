class_name DefectionSim
extends RefCounted

## A country that is firmly in one sphere leaves it (spec section 2: "a new
## government, a coup or a better offer flips its sphere"). Four causes: a coup,
## a new government after an election, a lost war, and a better offer from
## another power held for three months. A defection is a full reversal: the old
## patron keeps a little and the heir takes the rest, and it is made only if the
## result classifies as aligned to the heir. It is named news with the leader's
## statement and a flash on the map. When it happens is a roll from
## LeaderSim.roll; this file never touches state.rng.

const MAX_PER_CAMPAIGN := 5
const COOLDOWN_MONTHS := 36
const PATRON_KEEPS := 0.05
const FLASH_DAYS := 14
## The chance that a new government acts on a change of course. A death changes nothing.
const CHANCE := {"coup": 0.8, "election": 0.35}
## A rival power must outbid the patron by this much, this many months in a row.
const OFFER_GAP := 0.5
const OFFER_MONTHS := 3
const OFFER_WEIGHT := 0.5
## A leader's stance adds to the powers it leans to.
const STANCE_LEAN := {"hawk": {"krasova": 0.10, "hanlin": 0.05}, "dove": {"concert": 0.10, "columbria": 0.05}, "pragmatist": {}}
const CAUSE_LABELS := {"coup": "after a coup", "election": "under a new government",
	"war": "after losing a war", "offer": "lured by a better offer"}


## True if `c` left its sphere. `hint` names the heir when the cause already says (a winner's backer, the outbidder).
static func consider(state: GameState, c: Country, cause: String, hint: String, notes: Array[String]) -> bool:
	var f := state.foreign
	if f == null or f.influence.is_empty() or c == null or c == state.country or SphereSim.power_of(c.id) != "":
		return false
	if f.defection_count >= MAX_PER_CAMPAIGN or state.turn - int(f.defected_turn.get(c.id, -999)) < COOLDOWN_MONTHS:
		return false
	var shares: Dictionary = f.influence[c.id]
	var seen := SphereSim.classify(shares)
	if String(seen["status"]) != "aligned":
		return false
	var patron := String(seen["sphere"])
	var heir := hint if hint != "" and hint != patron else heir_for(state, c, patron)
	var moved := float(shares[patron]) - PATRON_KEEPS
	if heir == "" or moved <= 0.0:
		return false
	var after := SphereSim.shifted(SphereSim.shifted(shares, patron, -moved), heir, moved)
	var landed := SphereSim.classify(after)
	if String(landed["status"]) != "aligned" or String(landed["sphere"]) != heir:
		return false
	SphereSim._shift(state, c.id, patron, -moved)
	SphereSim._shift(state, c.id, heir, moved)
	_record(state, c, cause, patron, heir, notes)
	return true


## The power a country turns to: the best of share + what the government leans to + the leader's stance + the offers made.
static func heir_for(state: GameState, c: Country, patron: String) -> String:
	var shares: Dictionary = state.foreign.influence[c.id]
	var family := String(Country.REGIME_FAMILIES.get(c.regime_type, "hybrid"))
	var stance := String(LeaderSim.speaker(state, c.id).get("stance", "pragmatist"))
	var offers: Dictionary = state.foreign.offers.get(c.id, {})
	var best := ""
	var best_score := -INF
	for p in SphereSim.POWERS:
		if p == patron:
			continue
		var score := float(shares[p]) + float(SphereSim.REGIME_LEAN[family][p]) \
			+ float((STANCE_LEAN[stance] as Dictionary).get(p, 0.0)) + OFFER_WEIGHT * float(offers.get(p, 0.0))
		if score > best_score:
			best = p
			best_score = score
	return best


## LeaderSim.take_over calls this for every world country whose government changed.
static func on_new_government(state: GameState, c: Country, how: String, notes: Array[String]) -> void:
	if not CHANCE.has(how) or state.foreign == null:
		return
	if LeaderSim.roll(state, "defect:%s:%s" % [how, c.id]) >= float(CHANCE[how]):
		return
	consider(state, c, how, "", notes)


## WorldCrisisSim._end calls this for every crisis that had a loser.
static func on_war_end(state: GameState, winner_id: String, loser_id: String, row: Dictionary, notes: Array[String]) -> void:
	if String(row["kind"]) != "war" or winner_id == "" or loser_id == "":
		return
	var winning_side := "a" if String(row["a"]) == winner_id else "b"
	var hint := ""
	var backs: Dictionary = row["backs"]
	var ids: Array = backs.keys()
	ids.sort()
	for id in ids:
		if String(id) in SphereSim.POWERS and String(backs[id]) == winning_side:
			hint = String(id)
			break
	consider(state, state.world_country(loser_id), "war", hint, notes)


## The close's step: a patron outbid for three months running loses the country.
static func monthly(state: GameState) -> Array[String]:
	var notes: Array[String] = []
	var f := state.foreign
	if f == null or f.influence.is_empty():
		return notes
	var ids: Array = f.influence.keys()
	ids.sort()
	for id in ids:
		var c := state.world_country(String(id))
		if c == null or SphereSim.power_of(c.id) != "":
			continue
		var seen := SphereSim.classify(f.influence[id])
		if String(seen["status"]) != "aligned":
			f.offer_streak.erase(id)
			continue
		var patron := String(seen["sphere"])
		var offers: Dictionary = f.offers.get(id, {})
		var rival := ""
		for p in SphereSim.POWERS:
			if p != patron and (rival == "" or float(offers.get(p, 0.0)) > float(offers.get(rival, 0.0))):
				rival = p
		if rival != "" and float(offers.get(rival, 0.0)) - float(offers.get(patron, 0.0)) >= OFFER_GAP:
			f.offer_streak[id] = int(f.offer_streak.get(id, 0)) + 1
		else:
			f.offer_streak.erase(id)
		if int(f.offer_streak.get(id, 0)) >= OFFER_MONTHS and consider(state, c, "offer", rival, notes):
			f.offer_streak.erase(id)
	return notes


static func _record(state: GameState, c: Country, cause: String, patron: String, heir: String, notes: Array[String]) -> void:
	var f := state.foreign
	var leader := LeaderSim.speaker(state, c.id)
	var said := LeaderSim.statement(state, leader, "defects", String(SphereSim.NAMES[heir]))
	f.defection_count += 1
	f.defected_turn[c.id] = state.turn
	f.defections.append({"id": "defection:%d" % f.defection_count, "country_id": c.id, "from": patron, "to": heir,
		"cause": cause, "turn": state.turn, "day_index": state.day_index,
		"date_text": "%d %s" % [state.day, Agenda.MONTHS[clampi(state.month, 1, 12) - 1]],
		"leader": String(leader.get("name", "")), "statement": said})
	while f.defections.size() > ForeignState.DEFECTIONS_KEPT:
		f.defections.pop_front()
	notes.append(Voice.say(state, "world_defection", {"country": c.name, "from": SphereSim.NAMES[patron],
		"to": SphereSim.NAMES[heir], "leader": String(leader.get("name", "")), "speaker": String(leader.get("name", "")),
		"statement": said, "portrait": LeaderSim.portrait(state, leader)}))
	if said != "":
		Agenda.note_world(state, LeaderSim.quote(leader, said))
	var welcome := LeaderSim.statement(state, f.leaders[heir], "welcomes", c.name)
	if welcome != "":
		Agenda.note_world(state, LeaderSim.quote(f.leaders[heir], welcome))
