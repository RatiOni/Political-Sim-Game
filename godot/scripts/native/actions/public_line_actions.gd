class_name PublicLineActions
extends RefCounted

## The player's public line on another country's move (spec section 3): cheap,
## and never free. Paid in trust, in government or out.

const WINDOW_DAYS := 30
const LINES := {"praise": "Praise", "criticise": "Criticise", "quiet": "Stay quiet"}
const ORDER := ["praise", "criticise", "quiet"]
const MOVER := {"praise": 0.04, "criticise": -0.04}
const VICTIM := {"praise": -0.03, "criticise": 0.03}
const QUIET_COST := -0.01
const FRIEND_TRUST := 0.6


static func is_open(state: GameState, row: Dictionary) -> bool:
	return String(row.get("text", "")) != "" and String(row.get("line", "")) == "" \
		and String(row.get("target", "")) != state.country.id \
		and state.day_index - int(row.get("day_index", 0)) <= WINDOW_DAYS


## [{leader, delta}] for one line on one move: the act and its hover both read this.
static func effects(state: GameState, row: Dictionary, line: String) -> Array:
	var out: Array = []
	var mover: Dictionary = state.foreign.leaders.get(String(row["power"]), {})
	var victim := LeaderSim.for_country(state, String(row["target"]))
	if mover.is_empty():
		return out
	if line == "quiet":
		for leader in [mover, victim]:
			if not leader.is_empty() and float(leader["trust"]) >= FRIEND_TRUST:
				out.append({"leader": leader, "delta": QUIET_COST})
		return out
	out.append({"leader": mover, "delta": float(MOVER[line])})
	for rival in LeaderSim.rivals_of(state, mover):
		if victim.is_empty() or rival["id"] != victim["id"]:
			out.append({"leader": rival, "delta": -float(MOVER[line]) * LeaderSim.RIVAL_SHARE})
	if not victim.is_empty() and victim["id"] != mover["id"]:
		out.append({"leader": victim, "delta": float(VICTIM[line])})
	return out


static func options(state: GameState, row: Dictionary) -> Array:
	var out: Array = []
	if not is_open(state, row):
		return out
	for line in ORDER:
		var preview: Array = []
		for e in effects(state, row, line):
			var delta := float(e["delta"])
			preview.append({"text": "%s trust %+.0f" % [e["leader"]["name"], delta * 100.0], "tone": int(signf(delta))})
		out.append({"id": line, "label": LINES[line], "preview": preview})
	return out


static func act(state: GameState, move_id: String, line: String) -> Dictionary:
	if not LINES.has(line):
		return {"ok": false, "error": "That is not a line you can take."}
	for row in state.foreign.world_moves:
		if String(row["id"]) != move_id:
			continue
		if not is_open(state, row):
			return {"ok": false, "error": "It is too late to comment on that."}
		_settle(state, row, line)
		if line == "quiet":
			return {"ok": true, "message": "You say nothing about it."}
		var text := "%s %s the move by %s against %s." % [state.country.name, "praises" if line == "praise" else "criticises", row["actor_name"], row["target_name"]]
		Agenda.note_world(state, text)
		return {"ok": true, "message": text}
	return {"ok": false, "error": "That move is no longer in the news."}


static func _settle(state: GameState, row: Dictionary, line: String) -> void:
	for e in effects(state, row, line):
		LeaderSim.adjust(state, e["leader"], float(e["delta"]), "%s on %s" % [LINES[line], row["target_name"]])
	row["line"] = line


## The close's step: a move left alone past its window counts as silence.
static func lapse(state: GameState) -> void:
	for row in state.foreign.world_moves:
		if String(row["text"]) != "" and String(row["line"]) == "" and String(row["target"]) != state.country.id \
				and not is_open(state, row):
			_settle(state, row, "quiet")
