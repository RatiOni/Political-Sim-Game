extends RefCounted

## The replay reads its record through the stage. It changes nothing, and it is
## "read_only", so nobody reacts to it and no snapshot is rebuilt.


static func act(state: GameState, kind: String, _args: Dictionary) -> Dictionary:
	if kind != "history":
		return {"ok": false, "error": "That cannot be done here."}
	return {"ok": true, "read_only": true, "months": ReplayRecord.months(state).duplicate(true)}
