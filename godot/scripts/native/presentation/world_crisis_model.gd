class_name WorldCrisisModel
extends RefCounted

## The `world_crises` and `defections` sections of the snapshot (see the plan's
## contract). Read-only: draws nothing and changes nothing.

const RECENT := 6
const DEFECTIONS_SHOWN := 8
const TAGS := {"border": "BORDER", "trade": "TRADE WAR", "war": "WAR"}


static func crises(state: GameState) -> Dictionary:
	var out := {"open": [], "recent": [], "marks": {}, "counts": {"started": 0, "open": 0}}
	var f := state.foreign
	if f == null:
		return out
	var rows: Array = f.crises.duplicate()
	rows.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return int(x["started_turn"]) < int(y["started_turn"]) or (int(x["started_turn"]) == int(y["started_turn"]) and String(x["id"]) < String(y["id"])))
	for row in rows:
		var a := state.world_country(String(row["a"]))
		var b := state.world_country(String(row["b"]))
		var kind := String(row["kind"])
		var total := WorldCrisisSim.months_total(state, row)
		var backers := {"a": [], "b": []}
		var ids: Array = (row["backs"] as Dictionary).keys()
		ids.sort()
		for id in ids:
			(backers[String(row["backs"][id])] as Array).append(_backer(state, String(id)))
		(out["open"] as Array).append({"id": row["id"], "kind": kind, "kind_label": WorldCrisisSim.LABELS[kind],
			"a_id": a.id, "a_name": a.name, "b_id": b.id, "b_name": b.name,
			"month": mini(int(row["months"]) + 1, total), "months_total": total,
			"progress": clampf(float(row["months"]) / float(total), 0.0, 1.0),
			"strength_a": CrisisStrength.share_of_a(state, row),
			"backers_a": backers["a"], "backers_b": backers["b"],
			"touches_player": bool(row["touched"]) or String(row["player_side"]) != "",
			"player_side": row["player_side"], "statement": (row["last_statement"] as Dictionary).duplicate(),
			"text": "%s: %s %s %s. Month %d of %d." % [WorldCrisisSim.LABELS[kind], a.name,
				"against" if kind == "war" else "and", b.name, mini(int(row["months"]) + 1, total), total]})
		for pair in [[a, b], [b, a]]:
			(out["marks"] as Dictionary)[(pair[0] as Country).id] = {"tag": TAGS[kind], "kind": kind,
				"critical": kind == "war", "other_id": (pair[1] as Country).id, "crisis_id": row["id"]}
	for i in range(f.crisis_log.size() - 1, -1, -1):
		if (out["recent"] as Array).size() >= RECENT:
			break
		(out["recent"] as Array).append(_ended(state, f.crisis_log[i]))
	out["counts"] = {"started": f.crisis_seq, "open": rows.size()}
	return out


static func defections(state: GameState) -> Dictionary:
	var out := {"recent": [], "count": 0, "flash": {}}
	var f := state.foreign
	if f == null:
		return out
	out["count"] = f.defection_count
	for i in range(f.defections.size() - 1, -1, -1):
		var row: Dictionary = f.defections[i]
		var c := state.world_country(String(row["country_id"]))
		var name := c.name if c != null else String(row["country_id"])
		var from_name := String(SphereSim.NAMES.get(String(row["from"]), row["from"]))
		var to_name := String(SphereSim.NAMES.get(String(row["to"]), row["to"]))
		var cause := String(DefectionSim.CAUSE_LABELS.get(String(row["cause"]), ""))
		if (out["recent"] as Array).size() < DEFECTIONS_SHOWN:
			(out["recent"] as Array).append({"id": row["id"], "country_id": row["country_id"], "country_name": name,
				"from": row["from"], "to": row["to"], "from_name": from_name, "to_name": to_name,
				"cause": row["cause"], "cause_label": cause, "turn": row["turn"], "day_index": row["day_index"],
				"date_text": row["date_text"], "leader": row["leader"], "statement": row["statement"],
				"text": "%s leaves %s for %s, %s." % [name, from_name, to_name, cause]})
		if state.day_index - int(row["day_index"]) <= DefectionSim.FLASH_DAYS and not (out["flash"] as Dictionary).has(String(row["country_id"])):
			(out["flash"] as Dictionary)[String(row["country_id"])] = {"from": row["from"], "to": row["to"]}
	return out


static func _backer(state: GameState, id: String) -> Dictionary:
	if id in SphereSim.POWERS:
		return {"id": id, "name": String(SphereSim.NAMES[id]), "power": true}
	var c := WorldSim.country_by_id(state, id)
	return {"id": id, "name": c.name if c != null else id, "power": false}


static func _ended(state: GameState, row: Dictionary) -> Dictionary:
	var a := state.world_country(String(row["a"]))
	var b := state.world_country(String(row["b"]))
	var label := String(WorldCrisisSim.LABELS.get(String(row["kind"]), ""))
	var winner := WorldSim.country_by_id(state, String(row["winner"])) if String(row["winner"]) != "" else null
	var loser := WorldSim.country_by_id(state, String(row["loser"])) if String(row["loser"]) != "" else null
	var text := "%s: %s and %s ended with no winner." % [label, a.name, b.name]
	if winner != null and loser != null:
		text = "%s: %s won against %s." % [label, winner.name, loser.name]
	elif String(row["outcome"]) == "defused":
		text = "%s: %s and %s stepped back." % [label, a.name, b.name]
	return {"id": row["id"], "kind": row["kind"], "kind_label": label, "a_id": a.id, "a_name": a.name,
		"b_id": b.id, "b_name": b.name, "outcome": row["outcome"],
		"winner_id": row["winner"], "winner_name": winner.name if winner != null else "",
		"loser_id": row["loser"], "ended_turn": row["ended_turn"], "text": text}
