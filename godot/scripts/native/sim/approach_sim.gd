class_name ApproachSim
extends RefCounted

## A leader comes to the player a few times a year (spec section 3), in office
## or in opposition. An approach is a catalogue event carrying an `approach`
## block; the generic monthly draw skips those and this file offers them instead.

const QUIET_MONTHS := 3
const MONTHLY_CHANCE := 0.7
const MIN_GAP_MONTHS := 2
const MAX_OPEN := 2
const SPECIFIC_SHARE := 0.5
const SPOKE_RECENTLY_MONTHS := 12
const SPOKE_PENALTY := 1.0
const POWER_SALIENCE := 0.3
## Out of office a leader courts the opposition leader instead: the in-office
## kind its trust would bring maps to an opposition kind. Event ids are
## approach_opposition_<kind>; add a kind by adding an event and a row here.
const OPPOSITION_KIND := {"offer": "support", "warning": "meeting", "demand": "warning"}


static func monthly(state: GameState, taken: Array) -> void:
	var f := state.foreign
	if state.turn <= QUIET_MONTHS \
			or state.pending_situations.size() >= EventsSim.MAX_PENDING \
			or open_count(state) >= MAX_OPEN \
			or state.turn - f.approach_last_turn < MIN_GAP_MONTHS \
			or LeaderSim.roll(state, "approach") >= MONTHLY_CHANCE:
		return
	var pick := choose(state)
	if pick.is_empty():
		return
	f.approach_last_turn = state.turn
	pick["leader"]["last_approach_turn"] = state.turn
	var id := String(pick["event"]["id"])
	state.event_fire_history[id] = state.turn
	# A minister's watch stops some warnings; event_factor is the share still coming.
	# The month and the cooldown are spent either way, so nothing else shifts.
	var share := MinisterTasks.event_factor(state, id)
	if share < 1.0 and LeaderSim.roll(state, "approach_watch") >= share:
		return
	var last := Calendar.days_in_month(state.year, state.month)
	var first := EventsSim.FIRST_ARRIVAL_DAY
	var day := EventsSim._spaced_day(first + floori(LeaderSim.roll(state, "approach_day") * maxi(1, last - first + 1)), last, taken)
	taken.append(day)
	Agenda.schedule(state, Agenda.day_of_month(state, day), "situation_arrives",
		{"event_id": id, "target_country_id": String(pick["target"]), "follows_on": false})


## Approaches waiting on the player: arrived and unanswered, or booked to arrive.
static func open_count(state: GameState) -> int:
	var n := 0
	for s in state.pending_situations:
		n += 1 if EventsSim.event_by_id(s.event_id).has("approach") else 0
	for b in Agenda._beats(state):
		n += 1 if String(b["kind"]) == "situation_arrives" and EventsSim.event_by_id(String(b["data"]["event_id"])).has("approach") else 0
	return n


## Half the time a story the world has made possible, otherwise what the
## most pressing leader wants.
static func choose(state: GameState) -> Dictionary:
	var specific := _specific(state)
	if not specific.is_empty() and LeaderSim.roll(state, "approach_specific") < SPECIFIC_SHARE:
		return specific[floori(LeaderSim.roll(state, "approach_which") * specific.size())]
	var wanted := _want_driven(state)
	if not wanted.is_empty():
		return wanted
	return {} if specific.is_empty() else specific[0]


static func _specific(state: GameState) -> Array:
	var out: Array = []
	for event in EventsSim.catalog():
		if not event.has("approach") or event["approach"].has("want") or not EventsSim._eligible(state, event):
			continue
		var target := EventsSim._diplomatic_target(state, event)
		var leader := LeaderSim.leader_for(state, event, target)
		if not leader.is_empty():
			out.append({"event": event, "target": target, "leader": leader})
	return out


static func _want_driven(state: GameState) -> Dictionary:
	var leaders: Array = state.foreign.leaders.values()
	leaders.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var x := salience(state, a)
		var y := salience(state, b)
		return x > y or (x == y and String(a["id"]) < String(b["id"])))
	for leader in leaders:
		var event := EventsSim.event_by_id(want_event_id(state, leader))
		if not event.is_empty() and EventsSim._eligible(state, event):
			return {"event": event, "target": String(leader["country_id"]), "leader": leader}
	return {}


## The want-driven event a leader would bring the player in their current role.
static func want_event_id(state: GameState, leader: Dictionary) -> String:
	var kind := kind_for(state, leader)
	if state.player.in_government:
		return "approach_%s_%s" % [leader["want"], kind]
	return "approach_opposition_%s" % OPPOSITION_KIND[kind]


static func salience(state: GameState, leader: Dictionary) -> float:
	var out := absf(float(leader["trust"]) - 0.5)
	if SphereSim.power_of(String(leader["country_id"])) != "":
		out += POWER_SALIENCE
	if state.turn - int(leader["last_approach_turn"]) < SPOKE_RECENTLY_MONTHS:
		out -= SPOKE_PENALTY
	return out


static func kind_for(state: GameState, leader: Dictionary) -> String:
	var trust := float(leader["trust"])
	var kind := "offer" if trust >= LeaderSim.OFFER_TRUST else ("warning" if trust >= LeaderSim.DEMAND_TRUST else "demand")
	if kind == "offer" and LeaderSim.holds_grudge(state, leader):
		return "warning"
	return kind


const TRUST_PER_RELATION := 1.5


static func leader_id(state: GameState, event: Dictionary, target: String) -> String:
	return String(LeaderSim.leader_for(state, event, target).get("id", ""))


static func leader_name(state: GameState, event: Dictionary, target: String) -> String:
	return String(LeaderSim.leader_for(state, event, target).get("name", ""))


static func kind_of(event: Dictionary) -> String:
	return String(event.get("approach", {}).get("kind", ""))


static func portrait(state: GameState, event: Dictionary, target: String) -> Dictionary:
	return LeaderSim.portrait(state, LeaderSim.leader_for(state, event, target))


## [{leader, delta}]: the speaker and their rivals, from `trust_deltas` when
## authored, else 1.5 times the option's relation change (plan, decision 6).
static func _trust_rows(state: GameState, option: Dictionary, leader: Dictionary) -> Array:
	var deltas: Dictionary = option.get("trust_deltas", {}) if option.get("trust_deltas") is Dictionary else {}
	var own := float(deltas.get("__leader__", TRUST_PER_RELATION * _relation_delta(option)))
	var rivals := float(deltas.get("__rivals__", -own * LeaderSim.RIVAL_SHARE))
	var out: Array = []
	if not is_zero_approx(own):
		out.append({"leader": leader, "delta": own})
	if not is_zero_approx(rivals):
		for rival in LeaderSim.rivals_of(state, leader):
			out.append({"leader": rival, "delta": rivals})
	return out


static func _relation_delta(option: Dictionary) -> float:
	var relations: Dictionary = option.get("relation_deltas", {}) if option.get("relation_deltas") is Dictionary else {}
	for key in relations:
		if String(key) in EventsSim.TARGET_KEYS:
			return float(relations[key])
	return 0.0


## [{power, delta}] for Ardenia's shares. A leader who is not a power moves none.
static func _influence_rows(state: GameState, option: Dictionary, leader: Dictionary) -> Array:
	var deltas: Dictionary = option.get("influence_deltas", {}) if option.get("influence_deltas") is Dictionary else {}
	var power := SphereSim.power_of(String(leader["country_id"]))
	var out: Array = []
	if power == "" or deltas.is_empty():
		return out
	if deltas.has("__leader_power__"):
		out.append({"power": power, "delta": float(deltas["__leader_power__"])})
	if deltas.has("__rival_power__"):
		out.append({"power": PowerSim._top_rival(state, power, state.country), "delta": float(deltas["__rival_power__"])})
	return out


static func apply_option(state: GameState, event: Dictionary, option: Dictionary, target: String) -> void:
	var leader := LeaderSim.leader_for(state, event, target)
	if leader.is_empty():
		return
	for row in _trust_rows(state, option, leader):
		LeaderSim.adjust(state, row["leader"], float(row["delta"]), String(option.get("label", "")))
	for row in _influence_rows(state, option, leader):
		SphereSim._shift(state, state.country.id, String(row["power"]), float(row["delta"]))


## Hover rows: trust in green and red, a shift in hold neutral.
static func preview_rows(state: GameState, event: Dictionary, option: Dictionary, target: String) -> Array:
	var leader := LeaderSim.leader_for(state, event, target)
	var out: Array = []
	if leader.is_empty():
		return out
	for row in _trust_rows(state, option, leader):
		var delta := float(row["delta"])
		out.append({"text": "%s trust %+.0f" % [row["leader"]["name"], delta * 100.0], "tone": int(signf(delta))})
	for row in _influence_rows(state, option, leader):
		out.append({"text": "%s's hold on %s %+.0f" % [SphereSim.NAMES[row["power"]], state.country.name, float(row["delta"]) * 100.0], "tone": 0})
	return out
