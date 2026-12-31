class_name ReportLead
extends RefCounted

## The monthly report in three lines:
## what changed most, why, and where to look. Read from the digest the engine
## already writes ("Government stability deteriorates (-0.2 points), weighed
## down by unrest.") and the snapshot's regions; the rest of the digest
## follows underneath as before.

const CHANGE := "^(.+) (improves|deteriorates) \\(([-+]?[0-9.]+) points\\)(, (driven by|weighed down by|hardest for) (.+))?\\.$"


## Where approval and stability stood when the month closed, for `lead`: the
## same capture the digest's changes come from, so a change and its level always
## agree (the live figures move again within the month). {} before the first close.
static func closing_levels(front_page: Dictionary) -> Dictionary:
	var numbers: Array = front_page.get("numbers", [])
	if numbers.size() != 2:
		return {}
	return {"Public approval": float(numbers[1].get("approval", 0.0)), "Government stability": float(numbers[1].get("stability", 0.0))}


## {changed, because, region_id, region_name}; every value "" when the digest
## has no measured change yet. `rest` is the digest without the lead line.
## `levels` maps a figure's name to where it stands now, 0..1.
static func lead(digest: Array, regions: Array, levels := {}) -> Dictionary:
	var out := {"changed": "", "because": "", "region_id": "", "region_name": "", "rest": digest.duplicate()}
	var pattern := RegEx.create_from_string(CHANGE)
	for i in digest.size():
		var found := pattern.search(String(digest[i]))
		if found == null:
			continue
		var points := absf(float(found.get_string(3)))
		var up := String(found.get_string(3)).begins_with("+")
		var now := ", to %.0f%%" % (float(levels[found.get_string(1)]) * 100.0) if levels.has(found.get_string(1)) else ""
		out["changed"] = "%s %s %.1f points%s." % [found.get_string(1), "up" if up else "down", points, now]
		out["because"] = _because(found.get_string(5), found.get_string(6), found.get_string(2) == "improves", up)
		var region := _look_at(found.get_string(1) + " " + found.get_string(6), regions)
		out["region_id"] = String(region.get("id", ""))
		out["region_name"] = String(region.get("name", ""))
		(out["rest"] as Array).remove_at(i)
		break
	return out


static func _because(link: String, cause: String, improves: bool, up: bool) -> String:
	match link:
		"driven by":
			return "%s pushed it %s." % [_sentence(cause), "up" if up else "down"]
		"weighed down by":
			return "%s pulled it down." % _sentence(cause)
		"hardest for":
			return "Hardest for %s." % cause
	return "No single cause, only lots of small changes." if not improves else "Many small gains."


static func _sentence(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


## The administered region the change points at: hardship and jobs by their
## own figure, anything else by pressure.
static func _look_at(words: String, regions: Array) -> Dictionary:
	var key := "pressure"
	var lowered := words.to_lower()
	if lowered.contains("hardship"):
		key = "hardship"
	elif lowered.contains("unemployment") or lowered.contains("jobs"):
		key = "unemployment"
	var best := {}
	for row in regions:
		if String(row.get("control", "")) == "separatist":
			continue
		if best.is_empty() or float(row.get(key, 0.0)) > float(best.get(key, 0.0)):
			best = row
	return best
