class_name SituationLook
extends RefCounted

## Who asks and where: the face beside a decision, and the room behind it.
## The engine sends a face for foreign leaders. A minister named in the story,
## and the few home figures below, get theirs here.

const ROOMS := {"Political": "parliament", "Faction": "parliament", "Social": "parliament", "Cabinet": "parliament",
	"Economic": "treasury", "Diplomatic": "foreign", "Approach": "foreign", "Opposition": "opposition"}
## Home figures with a part of their own in the events, by the event's first word.
const FIGURES := {"media": "media_owner", "vasca": "dorin_vasca"}


static func room(row: Dictionary) -> String:
	return "res://scripts/ui/desk/room_%s.gd" % ROOMS.get(String(row.get("category", "")), "situation")


## {seed, gender, and sphere or faction_id}; {} when nobody in particular asks.
static func person(row: Dictionary, snapshot: Dictionary) -> Dictionary:
	var sent: Dictionary = row.get("portrait", {})
	if not sent.is_empty():
		return sent
	var story := "%s %s" % [row.get("title", ""), row.get("description", "")]
	for post in snapshot.get("cabinet", {}).get("portfolios", []):
		var minister: Variant = post.get("incumbent")
		if minister is Dictionary and String(minister.get("name", "")) != "" and story.contains(String(minister["name"])):
			return {"seed": String(minister.get("id", "")), "gender": String(minister.get("gender", "")), "faction_id": String(minister.get("faction_id", ""))}
	var key := String(row.get("event_id", "")).get_slice("_", 0)
	return {"seed": FIGURES[key], "gender": "m"} if FIGURES.has(key) else {}


## A foreign leader on their power's colour, a minister on their party's, as the
## cabinet desk draws them; anyone else on the plain edge.
static func backdrop(who: Dictionary, factions: Array = []) -> Color:
	var party := String(who.get("faction_id", ""))
	for i in factions.size():
		if party != "" and String(factions[i].get("id", "")) == party:
			return UiPalette.party_colors(factions.map(func(f: Dictionary) -> String: return String(f.get("color", ""))))[i]
	return MapModes.SPHERE_COLOURS.get(String(who.get("sphere", "")), UiPalette.EDGE)
