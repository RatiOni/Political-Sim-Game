extends RefCounted
## The square's two answers (NativeGame.stage_action). Waiting is not an
## action: it writes nothing.

const Square = preload("res://scripts/native/presentation/stage/square.gd")
const LABELS := {"speak": Square.TEXT.speak_label, "concede": Square.TEXT.concede_label}


static func act(state: GameState, kind: String, args: Dictionary) -> Dictionary:
	var id := String(args.get("movement_id", ""))
	var reason := "That cannot be done here."
	match kind:
		"speak":
			reason = Square.speak_reason(state, id)
		"concede":
			reason = Square.concede_reason(state, id)
	if reason != "":
		return {"ok": false, "error": reason}
	return _speak(state, id) if kind == "speak" else _concede(state, id)


static func _speak(state: GameState, id: String) -> Dictionary:
	var m := MovementsSim.find(state, id)
	state.player.political_capital -= Square.SPEAK_COST
	m["size"] = float(m.size) * (1.0 - Square.SPEAK_SHRINK)
	var memory: Dictionary = state.campaign_meta.get(Square.KEY, {})
	var spoken: Array = memory.get("spoke", [])
	spoken.append(id)
	memory["spoke"] = spoken
	state.campaign_meta[Square.KEY] = memory
	return {"ok": true, "message": Square.TEXT.spoken}


## With its question on the desk this is the card's Meet; without one the
## movement takes the same answer.
static func _concede(state: GameState, id: String) -> Dictionary:
	for s in state.pending_situations:
		if s.event_id == "movement_formed" and String(s.subject.get("movement_id", "")) == id:
			return EventActions.resolve(state, s.event_id, "meet")
	return {"ok": true, "message": MovementsSim.run(state, "movement_meet", {"movement_id": id})}
