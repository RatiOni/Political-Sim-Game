class_name RegionHistory
extends RefCounted

## What the player did in one region, dated, for its dossier (commitment
## trail slice 2a, V1). Only what the game recorded: the promise the player
## saw, the share delivered in this region, when it started and its review,
## and each programme that ran to completion. No before/after figures: no
## record keeps them yet. Pure: reads the snapshot, changes nothing.


## The promise rows shown: the first are the region outcomes (unemployment,
## reach, unrest); costs and party loyalty follow and stay in the hover.
# Positional cut: a row kind would be sturdier if the preview grows one.
const PROMISE_ROWS := 3


static func lines(snapshot: Dictionary, region: Dictionary) -> Array[String]:
	var id := String(region.get("id", ""))
	var out: Array[String] = []
	var trail: Dictionary = snapshot.get("trail", {})
	for row in (trail.get("open", []) as Array) + (trail.get("settled", []) as Array):
		var here := _here(row, id)
		if here.is_empty():
			continue
		var text := "%s, started %s." % [row.get("title", ""), row.get("opened_text", "")]
		var promised: Array = row.get("hover", {}).get("claim", [])
		if not promised.is_empty():
			text += " You promised: %s." % _promise(promised.slice(0, PROMISE_ROWS))
		var share := float(here.get("share", -1.0))
		if share < 0.0:
			text += " %s." % row.get("status_label", "")
		else:
			text += " %s: %s here." % [row.get("status_label", ""), TrailText.share_text(share)]
		if share >= 0.0:
			text += " %s." % _first_upper(String(row.get("review_text", "")))
		out.append(text)
	var names: Dictionary = RegionsSim._program_definitions()
	for done in region.get("programmes_done", []):
		var program := String((done as Dictionary).get("program_id", ""))
		var name := String(names.get(program, {}).get("name", program.capitalize()))
		var line := "%s finished in %s." % [name, month_year(snapshot.get("date", {}), int(done.get("month", 0)))]
		# Who it helped here; nothing when the snapshot has no party names.
		var moved := ProgrammeParties.sentence(ProgrammeParties.of(program, region, snapshot.get("factions", [])), true)
		out.append(line if moved.is_empty() else "%s %s" % [line, moved])
	# A decision taken for this region (RegionDecisions), as the game logged it.
	for row in region.get("decisions", []):
		out.append("%s: %s" % [month_year(snapshot.get("date", {}), int((row as Dictionary).get("turn", 0))), String(row.get("text", ""))])
	return out


## The row's reading for this region, or {} when the row never touched it.
static func _here(row: Dictionary, id: String) -> Dictionary:
	for w in row.get("where", []):
		if String((w as Dictionary).get("id", "")) == id:
			return w
	return {}


## The promised change as the player saw it: the hover rows' text, joined.
static func _promise(rows: Array) -> String:
	var parts: Array[String] = []
	for r in rows:
		var text := String((r as Dictionary).get("text", r)) if r is Dictionary else String(r)
		if not text.is_empty():
			parts.append(text)
	return "; ".join(parts)


## The month `turn` fell in, counted back from the snapshot's date.
static func month_year(date: Dictionary, turn: int) -> String:
	var index := int(date.get("year", 0)) * 12 + int(date.get("month", 1)) - 1 - (int(date.get("turn", 0)) - turn)
	return "%s %d" % [Press.MONTHS[posmod(index, 12)], int(floor(float(index) / 12.0))]


static func _first_upper(text: String) -> String:
	return text if text.is_empty() else text[0].to_upper() + text.substr(1)
