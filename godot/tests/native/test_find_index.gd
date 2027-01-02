extends SceneTree

## Find (Early Access 2 Dec: search and filter): the index reads the snapshot and
## the codex, and search ranks and filters it. Pure; no scene.

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _snapshot() -> Dictionary:
	return {
		"legislation": {"bills": [
			{"id": "minimum_wage_act", "name": "Minimum Wage Increase Act", "description": "Raises the wage floor.", "portfolio": "Economy"},
			{"id": "press_law", "name": "Press Freedom Act", "description": "Ends licensing of newspapers.", "portfolio": "Interior"},
			"not a row"]},
		"enacted_law_ids": ["press_law"],
		"factions": [
			{"id": "liberal_democrats", "name": "Liberal Democrats", "short_name": "Liberals", "seats": 67},
			{"id": "agrarian", "name": "Agrarian Union", "seats": 12}],
		"cabinet": {"ok": true, "portfolios": [
			{"portfolio": "Finance", "incumbent": {"name": "Elena Voss", "faction_name": "Liberal Democrats"}},
			{"portfolio": "Defence", "incumbent": null}]},
		"trail": {"open": [{"id": 3, "title": "Minimum wage rise", "status_label": "Promised"}],
			"settled": [{"id": 1, "title": "Open the border", "status_label": "Kept"}]},
		"diplomacy": [
			{"id": "veldoria", "name": "Veldoria", "leader": "Katarina Ruys", "status": "Friendly"},
			{"id": "krasova", "name": "Krasova", "leader": "Ivan Petrov", "status": "Hostile"}],
		"regions": [
			{"id": "anera", "name": "Anera", "control": "state"},
			{"id": "vetrenka", "control": "separatist"}],
	}


func _sections() -> Array:
	return [{"id": "history", "name": "History", "entries": [
			{"title": "1993  The handover", "body": "The Union ended and Ardenia kept its wage laws."},
			{"title": "1989  The strikes", "body": "Miners walked out."}]}]


func _names(rows: Array) -> Array:
	return rows.map(func(r: Dictionary) -> String: return String(r["name"]))


func _run() -> void:
	var t = T.new()
	var index := FindIndex.build(_snapshot(), _sections())

	var one := FindIndex.build({"factions": [{"id": "a", "name": "A", "seats": 1}, {"id": "b", "name": "B", "seats": 2}]}, [])
	t.equal(one.map(func(r: Dictionary) -> String: return r.line), ["1 seat", "2 seats"], "one seat is singular")

	# Every kind is read, and what is not a row is skipped.
	var kinds := {}
	for row: Dictionary in index:
		kinds[row["kind"]] = int(kinds.get(row["kind"], 0)) + 1
	t.equal(kinds, {"law": 2, "party": 2, "minister": 1, "commitment": 2, "country": 2, "region": 2, "codex": 2},
		"one row per law, party, minister with a post, commitment, country, region and codex entry")
	t.equal(FindIndex.build({}, []), [], "an empty snapshot and no codex index nothing")
	for kind in kinds:
		t.truth(FindIndex.SINGULAR.has(kind), "%s has a name to lead its row" % kind)

	# Each row says where it opens.
	var by_name := {}
	for row: Dictionary in index:
		by_name[row["name"]] = row
	t.equal(by_name["Minimum Wage Increase Act"]["route"], {"desk": "legislation", "target": "minimum_wage_act"}, "a law opens the Legislation desk on it")
	t.equal(by_name["Liberals"]["route"], {"desk": "politics"}, "a party opens the Politics desk")
	t.equal(by_name["Elena Voss"]["route"], {"desk": "cabinet", "target": "Finance"}, "a minister opens the Cabinet desk on the post")
	t.equal(by_name["Minimum wage rise"]["route"], {"trail_id": 3}, "a commitment opens the Record at its id")
	t.equal(by_name["Veldoria"]["route"], {"desk": "diplomacy", "target": "veldoria"}, "a country opens the Diplomacy desk on it")
	t.equal(by_name["Anera"]["route"], {"region_id": "anera"}, "a region selects itself on the map")
	t.equal(by_name["1993  The handover"]["route"], {"codex": [0, 0]}, "a codex entry names its section and place")

	# Lines tell the state, both ways.
	t.equal(by_name["Press Freedom Act"]["line"], "Enacted", "an enacted law says so")
	t.equal(by_name["Minimum Wage Increase Act"]["line"], "Economy", "a law not enacted names its portfolio")
	t.equal(by_name["Anera"]["line"], "Region", "a held region is just a region")
	t.equal(by_name["Vetrenka"]["line"], "Held by separatists", "a region without a name falls back to its id, and says who holds it")
	t.equal(by_name["Agrarian Union"]["line"], "12 seats", "a party without a short name uses its name")

	# Search: empty, filtered, ranked.
	t.equal(FindIndex.search(index, "", "all"), [], "nothing typed and no kind chosen lists nothing")
	t.equal(FindIndex.search(index, "   ", "all"), [], "spaces alone are nothing typed")
	t.equal(_names(FindIndex.search(index, "", "country")), ["Krasova", "Veldoria"], "a chosen kind with nothing typed lists that kind, by name")
	t.equal(_names(FindIndex.search(index, "WAGE", "all")),
		["Minimum Wage Increase Act", "Minimum wage rise", "1993  The handover"],
		"case does not matter; names with the word rank first, a body match comes last; laws lead commitments by kind")
	t.equal(_names(FindIndex.search(index, "wage", "commitment")), ["Minimum wage rise"], "the kind filter keeps only that kind")
	t.equal(_names(FindIndex.search(index, "minimum act", "all")), ["Minimum Wage Increase Act"], "every word must match, in any order")
	t.equal(_names(FindIndex.search(index, "ivan", "all")), ["Krasova"], "a country is found by its leader")
	t.equal(_names(FindIndex.search(index, "finance", "minister")), ["Elena Voss"], "a minister is found by their post")
	t.equal(_names(FindIndex.search(index, "ardenia", "codex")), ["1993  The handover"], "a codex entry is found by its body")
	t.equal(FindIndex.search(index, "zzz", "all"), [], "no match is an empty list")
	# Rank: a name that starts with the word, then one that contains it, then a
	# match in the line or body; each group by name.
	var countries := FindIndex.build({"diplomacy": [
		{"name": "Zanera", "leader": "A. Smith", "status": "Friendly"},
		{"name": "Krasova", "leader": "Dan Hale", "status": "Hostile"},
		{"name": "Bhutan", "leader": "B. Jones", "status": "Friendly"},
		{"name": "Anara", "leader": "C. Wu", "status": "Hostile"}]}, [])
	t.equal(_names(FindIndex.search(countries, "an", "all")), ["Anara", "Bhutan", "Zanera", "Krasova"],
		"starts with, then contains (by name), then only in the leader")

	quit(t.finish())
