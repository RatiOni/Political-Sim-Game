class_name FindIndex
extends RefCounted

## What the Find overlay searches: one row per law, party, minister, commitment,
## country, region and codex entry, read from the snapshot. Pure and display
## only: a row says what a thing is called and where it opens; it never moves a
## figure. A row is {kind, name, line, route, haystack}; `route` is what
## App._follow_route takes, plus {codex: [section, entry]} and {desk: "politics"}
## which the app opens itself; {desk, target} also picks that item on the desk.

## Kind ids, the names the dropdown shows, in the order results are grouped.
const KINDS := [
	["all", "Everything"],
	["law", "Laws"],
	["party", "Parties"],
	["minister", "Ministers"],
	["commitment", "Commitments"],
	["country", "Countries"],
	["region", "Regions"],
	["codex", "Codex"],
]
## One row's own kind, as it leads the row.
const SINGULAR := {"law": "Law", "party": "Party", "minister": "Minister", "commitment": "Commitment",
	"country": "Country", "region": "Region", "codex": "Codex"}


static func build(snapshot: Dictionary, codex_sections: Array) -> Array:
	var rows: Array = []
	var enacted: Array = snapshot.get("enacted_law_ids", [])
	for bill: Dictionary in _rows(snapshot.get("legislation", {}).get("bills", [])):
		var id := String(bill.get("id", ""))
		var line := "Enacted" if id in enacted else PortfolioName.of(bill.get("portfolio", ""))
		rows.append(_row("law", String(bill.get("name", id)), line, {"desk": "legislation", "target": id},
			String(bill.get("description", "")) + " " + String(bill.get("portfolio", ""))))
	for faction: Dictionary in _rows(snapshot.get("factions", [])):
		var name := String(faction.get("short_name", faction.get("name", "")))
		var seats := int(faction.get("seats", 0))
		rows.append(_row("party", name, "%d seat%s" % [seats, "" if seats == 1 else "s"], {"desk": "politics"},
			String(faction.get("name", ""))))
	for post: Dictionary in _rows(snapshot.get("cabinet", {}).get("portfolios", [])):
		var minister: Dictionary = post.get("incumbent", {}) if post.get("incumbent") is Dictionary else {}
		if minister.is_empty():
			continue
		rows.append(_row("minister", String(minister.get("name", "")),
			"%s · %s" % [PortfolioName.of(post.get("portfolio", "")), minister.get("faction_name", "")],
			{"desk": "cabinet", "target": String(post.get("portfolio", ""))}, String(post.get("portfolio", ""))))
	var trail: Dictionary = snapshot.get("trail", {})
	for item: Dictionary in _rows(trail.get("open", []) + trail.get("settled", [])):
		rows.append(_row("commitment", String(item.get("title", "")), String(item.get("status_label", "")),
			{"trail_id": int(item.get("id", -1))}))
	for country: Dictionary in _rows(snapshot.get("diplomacy", [])):
		rows.append(_row("country", String(country.get("name", "")),
			"%s · %s" % [country.get("status", ""), country.get("leader", "")],
			{"desk": "diplomacy", "target": String(country.get("id", ""))},
			String(country.get("leader", ""))))
	for region: Dictionary in _rows(snapshot.get("regions", [])):
		var id := String(region.get("id", ""))
		var held := String(region.get("control", "")) == "separatist"
		rows.append(_row("region", String(region.get("name", id.capitalize())), "Held by separatists" if held else "Region",
			{"region_id": id}))
	for s in codex_sections.size():
		var entries: Array = codex_sections[s]["entries"]
		for e in entries.size():
			rows.append(_row("codex", String(entries[e]["title"]), String(codex_sections[s]["name"]),
				{"codex": [s, e]}, String(entries[e]["body"])))
	return rows


## Rows whose name, line or extra text hold every word of the query, best first:
## the name starting with the first word, then containing it, then the rest; ties
## by kind order, then name. An empty query lists nothing under "all" and every
## row of a chosen kind (the overlay then works as a filter).
static func search(index: Array, query: String, kind := "all") -> Array:
	var words := Array(query.to_lower().split(" ", false))
	if words.is_empty() and kind == "all":
		return []
	var order := KINDS.map(func(k: Array) -> String: return k[0])
	var found: Array = []
	for row: Dictionary in index:
		if kind != "all" and row["kind"] != kind:
			continue
		if not words.is_empty() and not words.all(func(w: String) -> bool: return String(row["haystack"]).contains(w)):
			continue
		var name := String(row["name"]).to_lower()
		var rank := 0 if words.is_empty() or name.begins_with(words[0]) else (1 if name.contains(words[0]) else 2)
		found.append([rank, order.find(row["kind"]), name, row])
	found.sort_custom(func(a: Array, b: Array) -> bool:
		return a.slice(0, 3) < b.slice(0, 3))
	return found.map(func(f: Array) -> Dictionary: return f[3])


static func _row(kind: String, name: String, line: String, route: Dictionary, extra := "") -> Dictionary:
	return {"kind": kind, "name": name, "line": line, "route": route,
		"haystack": ("%s %s %s" % [name, line, extra]).to_lower()}


## The dictionaries in a snapshot list; anything else in it is skipped.
static func _rows(list: Variant) -> Array:
	return (list as Array).filter(func(x: Variant) -> bool: return x is Dictionary) if list is Array else []
