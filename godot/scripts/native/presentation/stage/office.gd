extends RefCounted
## The office's objects: each is one of the player's own decisions, read from
## state (the only save data of the feature is the seen list in
## campaign_meta["office"]). Every new string of the feature is here.

## Read only when the office is opened (NativeGame.stage_query): too costly to
## build with every snapshot.
const ON_DEMAND := true

const DOOR_HINT := "Open your office"
const CLOSE := "Close"
const LAMP := "Miner's lamp: Haldovo pit kept open"
const FRONT_TOOK := "Election: you took office"
const FRONT_HELD := "Election: you held office"
const FRONT_LOST := "Election: you lost office"
const FRONT_OPPOSITION := "Election: you stayed in opposition"
const FRONT_PENDING := "Election: no government yet"
const VETRENKA_NAMES := {"settled": "Vetrenka: peace signed", "talks_failed": "Vetrenka: the talks failed",
	"retaken": "Vetrenka: retaken", "routed": "Vetrenka: the offensive failed",
	"partitioned": "Vetrenka: the line holds", "partitioned_contested": "Vetrenka: the line contested"}
const VASCA_NAMES := {"captured": "Vasca: taken into custody", "dead": "Vasca: found dead",
	"exiled": "Vasca: gone into exile", "isolated": "Vasca: movement gone",
	"unresolved": "Vasca: file still open"}


static func read_model(state: GameState) -> Dictionary:
	var objects: Array = []
	_lamp(state, objects)
	_books(state, objects)
	_fronts(state, objects)
	_plaques(state, objects)
	_flags(state, objects)
	_story(state, objects, "vasca", VASCA_NAMES, [])
	# The partition reports settle themselves; only these two are the player's say.
	_story(state, objects, "vetrenka", VETRENKA_NAMES, ["vetrenka_crossroads", "vetrenka_backlash"])
	var meta: Variant = state.campaign_meta.get("office", {})
	var seen: Variant = (meta as Dictionary).get("seen", []) if meta is Dictionary else []
	return {"objects": objects, "seen": seen if seen is Array else []}


static func _object(state: GameState, id: String, kind: String, name: String, turn: int, extra := {}) -> Dictionary:
	var out := {"id": id, "kind": kind, "name": name, "turn": turn,
		"date": TrailText.month_year(state, turn) if turn >= 0 else ""}
	out.merge(extra)
	return out


## A winter paid for stays on the shelf, even if the pit shuts later.
static func _lamp(state: GameState, out: Array) -> void:
	var pit: Variant = state.campaign_meta.get(RegionDecisions.PIT_KEY, {})
	if not pit is Dictionary or int((pit as Dictionary).get("winters", 0)) <= 0:
		return
	var turn := -1
	for row in state.event_history:
		if turn < 0 and String(row.get("event_id", "")) == "haldovo_pit_failing" \
				and String(row.get("option_id", "")) == "keep_working" and not bool(row.get("lapsed", false)):
			turn = int(row.get("turn", -1))
	out.append(_object(state, "lamp", "lamp", LAMP, turn))


## One volume per law the player's party passed, repealed or not.
static func _books(state: GameState, out: Array) -> void:
	var bound := {}
	for law in state.law_history:
		if law.status != "enacted" or law.proposed_by != state.player.faction_id or bound.has(law.id):
			continue
		bound[law.id] = true
		out.append(_object(state, "book:%s" % law.id, "book", law.name, law.enacted_turn))


static func _fronts(state: GameState, out: Array) -> void:
	var pending := -1
	if not state.domestic.pending_formation.is_empty():
		pending = int(state.domestic.pending_formation.get("history_index", -1))
	for i in state.election_history.size():
		var result: ElectionResult = state.election_history[i]
		var name := FRONT_OPPOSITION
		if i == pending:
			name = FRONT_PENDING
		elif result.player_gained_office:
			name = FRONT_TOOK
		elif result.player_lost_office:
			name = FRONT_LOST
		elif result.player_in_government:
			name = FRONT_HELD
		out.append(_object(state, "front:%d" % i, "front", name, result.turn,
			{"won": name == FRONT_TOOK or name == FRONT_HELD}))


## Only the player starts programmes, so every finished one is theirs.
static func _plaques(state: GameState, out: Array) -> void:
	var definitions: Dictionary = RegionsSim._program_definitions()
	var plaques: Array = []
	for region_id in state.regions:
		var region: RegionState = state.regions[region_id]
		for done in region.programmes_done:
			var program := String(done.get("program_id", ""))
			var month := int(done.get("month", -1))
			var name := "%s, %s" % [String(definitions.get(program, {}).get("name", program.capitalize())),
				TrailText.region_name(String(region_id))]
			plaques.append(_object(state, "plaque:%s:%s:%d" % [region_id, program, month], "plaque", name, month))
	plaques.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["turn"] < b["turn"])
	out.append_array(plaques)


## Treaties the player's government drew up (the player's country is the first
## party) and that still stand: tear one up and its flag goes.
static func _flags(state: GameState, out: Array) -> void:
	for id in state.country.relations:
		var relation: Country.BilateralRelation = state.country.relations[id]
		for treaty in relation.treaties:
			var parties: Array = treaty.get("parties", [])
			if parties.size() != 2 or String(parties[0]) != state.country.id:
				continue
			var treaty_id := String(treaty.get("id", ""))
			var turn := int(treaty_id.get_slice("_", treaty_id.get_slice_count("_") - 1))
			out.append(_object(state, "flag:%s" % treaty_id, "flag", String(treaty.get("name", "")), turn,
				{"country": String(parties[1]), "treaty": String(treaty.get("type", ""))}))


## A story's ending, once it has one and the player had a say in it (`choices`
## names the events that count; empty counts every one of the story's). The
## security desk is the player's say too. The id carries the ending, so a map
## the desk redraws is new to the room again.
static func _story(state: GameState, out: Array, story: String, names: Dictionary, choices: Array) -> void:
	var status := String(state.campaign_meta.get(story + "_status", ""))
	if not names.has(status):
		return
	var had_a_say := false
	var turn := -1
	for row in state.event_history:
		var event_id := String(row.get("event_id", ""))
		if not event_id.begins_with(story + "_") or event_id == "vetrenka_friction":
			continue
		turn = int(row.get("turn", -1))
		if not bool(row.get("lapsed", false)) and (choices.is_empty() or event_id in choices):
			had_a_say = true
	var desk := int(state.campaign_meta.get(SecuritySim.DESK_TURN_KEY, -1)) if story == "vetrenka" else -1
	if desk >= 0:
		had_a_say = true
		turn = maxi(turn, desk)
	if had_a_say:
		out.append(_object(state, "%s:%s" % [story, status], story, String(names[status]), turn, {"status": status}))
