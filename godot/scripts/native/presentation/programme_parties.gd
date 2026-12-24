class_name ProgrammeParties
extends RefCounted

## Who a regional programme helps and who it costs.
## Every month a programme runs, RegionsSim moves the region's party support by
## the programme's own `regional_support_deltas`, rivals included, and today that
## shift is kept. This only names the parties, so the programme card and the
## region dossier say what the engine does. Pure: it reads the catalogue's signs
## and the snapshot's names and works nothing out; how far each party moves is
## on the programme's hover (RegionalProgramActions.preview).


## {"helps": [names], "costs": [names]} for `program_id` in `region` (a snapshot
## row), the larger moves first. RegionsSim shifts only the parties a region
## already counts, so a party the row does not list is left out.
static func of(program_id: String, region: Dictionary, factions: Array) -> Dictionary:
	var deltas: Dictionary = RegionsSim._program_definitions().get(program_id, {}).get("regional_support_deltas", {})
	var counted: Variant = region.get("party_support")
	var names := {}
	for faction: Dictionary in factions:
		var short := String(faction.get("short_name", ""))
		names[String(faction.get("id", ""))] = short if short != "" else String(faction.get("name", ""))
	var moves: Array[Dictionary] = []
	for id: String in deltas:
		if names.has(id) and float(deltas[id]) != 0.0 and (not counted is Dictionary or (counted as Dictionary).has(id)):
			moves.append({"name": names[id], "move": float(deltas[id])})
	moves.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var size_a := absf(float(a["move"]))
		var size_b := absf(float(b["move"]))
		return size_a > size_b or (is_equal_approx(size_a, size_b) and String(a["name"]) < String(b["name"])))
	var out := {"helps": [], "costs": []}
	for move: Dictionary in moves:
		(out["helps"] if float(move["move"]) > 0.0 else out["costs"]).append(move["name"])
	return out


## The card's line ("Helps A and B here. Costs C.") or, with `finished`, the
## dossier's ("Raised support for A and B here; C lost ground."). "" when the
## programme moves no party. The wording lives here only.
static func sentence(parties: Dictionary, finished := false) -> String:
	var helps: Array = parties.get("helps", [])
	var costs: Array = parties.get("costs", [])
	if finished:
		var clauses: Array[String] = []
		if not helps.is_empty():
			clauses.append("Raised support for %s here" % _names(helps))
		if not costs.is_empty():
			clauses.append("%s lost ground%s" % [_names(costs), " here" if helps.is_empty() else ""])
		return "" if clauses.is_empty() else "; ".join(clauses) + "."
	var lines: Array[String] = []
	if not helps.is_empty():
		lines.append("Helps %s here." % _names(helps))
	if not costs.is_empty():
		lines.append("Costs %s%s." % [_names(costs), " here" if helps.is_empty() else ""])
	return " ".join(lines)


## "A", "A and B", "A, B and C".
static func _names(names: Array) -> String:
	if names.size() == 1:
		return String(names[0])
	return "%s and %s" % [", ".join(PackedStringArray(names.slice(0, -1))), names[-1]]
