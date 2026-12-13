class_name OpeningBand
extends RefCounted

## On the first day the dashboard's
## bottom band is never a set of empty frames. Until the first real report,
## dispatch or world item exists, each band shows the opening lines
## (catalogs/opening.json), in the same boxes: nothing changes size.
## Only in the campaign's first month: they describe the opening and would be
## wrong once play has moved on, also after loading a later save.


## The opening lines ({report, wire, world}); empty while absent.
static func words() -> Dictionary:
	var content := ContentRepository.load_all()
	if content.has("error"):
		return {}
	return content.get("catalogs", {}).get("opening", {})


static func first_month(snapshot: Dictionary) -> bool:
	return int(snapshot.get("date", {}).get("turn", -1)) == 0


## The report's lead, or the opening's in its place while there is no report.
static func lead(lead: Dictionary, snapshot: Dictionary, opening: Dictionary) -> Dictionary:
	var report: Dictionary = opening.get("report", {})
	if report.is_empty() or not first_month(snapshot) or not (snapshot.get("digest", []) as Array).is_empty():
		return lead
	var out := lead.duplicate()
	out["changed"] = String(report.get("changed", ""))
	out["because"] = String(report.get("because", ""))
	var region_id := String(report.get("look_at_region", ""))
	for row: Dictionary in snapshot.get("regions", []):
		if String(row.get("id", "")) == region_id:
			out["region_id"] = region_id
			out["region_name"] = String(row.get("name", region_id))
	return out


## The wire's rows, or the opening's while nothing has been dispatched.
static func wire(snapshot: Dictionary, opening: Dictionary) -> Array:
	var rows: Array = snapshot.get("dispatches", [])
	if rows.is_empty() and first_month(snapshot):
		return (opening.get("wire", []) as Array).duplicate()
	return rows


## The world tier's lines as sentences. A monthly touch too small to touch
## the player also falls into that tier, titled with a bare figure name
## ("Public approval"); it is not news, so it is left out.
static func world_titles(snapshot: Dictionary) -> Array:
	var titles: Array = []
	for item in snapshot.get("tiers", {}).get("world", []):
		if String(item.get("source", "")) != "touch":
			titles.append(String(item.get("title", "")))
	return titles


## The WORLD strip's lines, or the opening's while the world is quiet.
static func world(snapshot: Dictionary, opening: Dictionary) -> Array:
	var titles := world_titles(snapshot)
	if titles.is_empty() and first_month(snapshot):
		return (opening.get("world", []) as Array).duplicate()
	return titles
