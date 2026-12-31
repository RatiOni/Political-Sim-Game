extends RefCounted
## The one thing the office writes: which objects the player has seen, so only
## new ones glint. Quiet: looking round your own room moves nobody.

const LABELS := {"seen": "the office"}


static func act(state: GameState, kind: String, args: Dictionary) -> Dictionary:
	var ids: Variant = args.get("ids")
	if kind != "seen" or not ids is Array:
		return {"ok": false, "error": "That cannot be done here."}
	state.campaign_meta["office"] = {"seen": (ids as Array).filter(func(id: Variant) -> bool: return id is String)}
	return {"ok": true, "quiet": true}
