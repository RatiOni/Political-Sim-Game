class_name GuideRules
extends RefCounted

## The guide's vocabulary: rule ids -> predicates over the snapshot and the
## events heard so far, and {placeholders} -> live values. Nothing else lives
## here; the content may name only what this file knows (the lint test checks).

const EVENT_RULES: Array[String] = ["continue", "region_selected", "clock_started", "situation_answered",
	"bill_voted", "programme_launched", "diplomacy_acted", "shadow_named", "bill_responded"]
const DESK_PREFIXES: Array[String] = ["desk_opened:", "desk_closed:"]
const STATE_RULES: Array[String] = ["budget_touched", "first_situation", "first_report", "first_vote", "three_pledges"]
const PLACEHOLDERS: Array[String] = ["leader", "office", "party", "partner", "seats", "majority",
	"deficit", "unemployment", "unrest_count", "next_fy"]
## Matches the desk rail's and the map's UNREST mark.
const UNREST := 0.6


## catalogs/guide.json, through ContentRepository (review S12): frozen, so read only.
static func load_content() -> Dictionary:
	var parsed: Variant = ContentRepository.load_all().get("catalogs", {}).get("guide", {})
	return parsed if parsed is Dictionary else {}


static func known_rule(rule: String) -> bool:
	for part in rule.split("&"):
		var atom := part.strip_edges().trim_prefix("!")
		if atom.begins_with("date>="):
			if atom.trim_prefix("date>=").split("-").size() != 3:
				return false
		elif DESK_PREFIXES.any(func(p: String) -> bool: return atom.begins_with(p)):
			continue
		elif not (EVENT_RULES.has(atom) or STATE_RULES.has(atom)):
			return false
	return true


static func holds(rule: String, snapshot: Dictionary, events: Dictionary) -> bool:
	for part in rule.split("&"):
		var atom := part.strip_edges()
		var negate := atom.begins_with("!")
		if _atom(atom.trim_prefix("!"), snapshot, events) == negate:
			return false
	return true


static func _atom(atom: String, snapshot: Dictionary, events: Dictionary) -> bool:
	if atom.begins_with("date>="):
		var want := atom.trim_prefix("date>=").split("-")
		var date: Dictionary = snapshot.get("date", {})
		var have := int(date.get("year", 0)) * 10000 + int(date.get("month", 0)) * 100 + int(date.get("day", 0))
		return have >= int(want[0]) * 10000 + int(want[1]) * 100 + int(want[2])
	match atom:
		"budget_touched":
			return int(snapshot.get("budget", {}).get("edits", 0)) > 0
		"first_situation":
			return not (snapshot.get("situations", []) as Array).is_empty()
		"first_report":
			return not (snapshot.get("digest", []) as Array).is_empty()
		"first_vote":
			return bool(events.get("bill_voted", false))
		"three_pledges":
			return (snapshot.get("opposition", {}).get("pledges", []) as Array).size() >= 3
	return bool(events.get(atom, false))


static func fill(text: String, snapshot: Dictionary) -> String:
	var values := _values(snapshot)
	for key in values:
		text = text.replace("{%s}" % key, str(values[key]))
	return text


static func _values(snapshot: Dictionary) -> Dictionary:
	var player: Dictionary = snapshot.get("player", {})
	var economy: Dictionary = snapshot.get("economy", {})
	var seats := 0
	var party := ""
	var partner := ""
	var party_seats := 0
	for f in snapshot.get("factions", []):
		seats += int(f.get("seats", 0))
		if String(f.get("id", "")) == String(player.get("party_id", "")):
			party = String(f.get("name", ""))
			party_seats = int(f.get("seats", 0))
		elif bool(f.get("in_coalition", false)) and partner == "":
			partner = "the %s" % String(f.get("name", ""))
	var unrest := 0
	for r in snapshot.get("regions", []):
		if String(r.get("control", "")) != "separatist" and float(r.get("pressure", 0.0)) > UNREST:
			unrest += 1
	return {
		"leader": String(player.get("name", "")), "office": String(player.get("title", "")).to_lower(),
		"party": party, "partner": partner if partner != "" else "no partner",
		"seats": party_seats, "majority": seats / 2 + 1,
		"deficit": "%.0f M" % maxf(0.0, float(economy.get("expenditure", 0.0)) - float(economy.get("revenue", 0.0))),
		"unemployment": "%.0f%%" % (float(economy.get("unemployment", 0.0)) * 100.0),
		"unrest_count": unrest,
		"next_fy": int(snapshot.get("date", {}).get("year", 0)) + 1,
	}
