class_name BlocLeaders
extends RefCounted
## Lesson L2, phase 1: each of Ardenia's twelve blocs has a named leader, with a
## one-line stance that follows the bloc's loyalty and a memory of what the
## player did (the cause ledger's). Names are looked up from the catalogue, never
## stored. Changes no figure.

## Below this loyalty a leader speaks in the restive form, above RESTIVE_BELOW..LOYAL_ABOVE the
## form shown last is kept, so a figure hovering at the line does not flicker.
const RESTIVE_BELOW := 0.45
const LOYAL_ABOVE := 0.55
const STANCE_KEY := "bloc_stance"
const MEMORY_SHOWN := 6


static func rows() -> Dictionary:
	var out := {}
	var catalog: Dictionary = ContentRepository.load_all().get("catalogs", {}).get("bloc_leaders", {})
	for row in catalog.get("bloc_leaders", []):
		out[String(row["wing_id"])] = row
	return out


static func row_for(wing_id: String) -> Dictionary:
	return rows().get(wing_id, {})


## The surname a stance names: the player's chosen one for the player's own party, else the party's leader.
static func party_leader_surname(state: GameState, faction: Faction) -> String:
	return PlayerIdentity.leader_surname(state, faction)


## "loyal" or "restive": the form last shown, else the catalogue's opening form.
static func form(state: GameState, wing_id: String) -> String:
	var shown: Dictionary = state.campaign_meta.get(STANCE_KEY, {})
	return String(shown.get(wing_id, row_for(wing_id).get("opening", "loyal")))


## The monthly tick: a leader changes form only once loyalty is clearly past the band.
static func update(state: GameState) -> void:
	var table := rows()
	if table.is_empty() or state.country == null:
		return
	var shown: Dictionary = state.campaign_meta.get(STANCE_KEY, {})
	for f in state.country.factions:
		for w in f.wings:
			if not table.has(w.id):
				continue
			var now := form(state, w.id)
			if w.loyalty < RESTIVE_BELOW:
				now = "restive"
			elif w.loyalty > LOYAL_ABOVE:
				now = "loyal"
			shown[w.id] = now
	state.campaign_meta[STANCE_KEY] = shown


static func stance(state: GameState, faction: Faction, wing: Faction.Wing) -> String:
	var row := row_for(wing.id)
	if row.is_empty():
		return ""
	return String(row.get("stance_" + form(state, wing.id), "")).format({"leader": party_leader_surname(state, faction)})


## The block the Politics desk shows under a bloc: {} for a bloc with no leader.
static func leader_block(state: GameState, faction: Faction, wing: Faction.Wing) -> Dictionary:
	var row := row_for(wing.id)
	if row.is_empty():
		return {}
	return {"id": String(row["id"]), "bloc_id": wing.id, "name": String(row["name"]), "gender": String(row.get("gender", "")),
		"stance": stance(state, faction, wing), "memory": CauseLedger.memory(state, wing).slice(0, MEMORY_SHOWN)}


## The largest rebellion in a vote, ties to the lower wing id: one line on the wire,
## naming the bloc's leader. "" when nobody broke ranks, or the bloc has no leader.
static func rebellion_line(state: GameState, law: Law, rebellions: Array) -> String:
	var pick: Dictionary = {}
	for r in rebellions:
		if int(r.get("seats", 0)) <= 0:
			continue
		if pick.is_empty() or int(r["seats"]) > int(pick["seats"]) \
				or (int(r["seats"]) == int(pick["seats"]) and String(r["wing_id"]) < String(pick["wing_id"])):
			pick = r
	if pick.is_empty():
		return ""
	var row := row_for(String(pick["wing_id"]))
	var faction := EffectBundle.resolve_faction(state, String(pick["faction_id"]))
	if row.is_empty() or faction == null:
		return ""
	var wing_name := String(pick["wing_id"])
	for w in faction.wings:
		if w.id == wing_name:
			wing_name = w.name
	return Voice.say(state, "vote_rebellion", {"leader": String(row["name"]), "count": int(pick["seats"]), "wing": wing_name,
		"party": faction.name, "direction": String(pick.get("direction", "against")), "bill": law.name})
