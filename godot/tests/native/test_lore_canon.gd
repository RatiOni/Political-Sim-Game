extends SceneTree

## Canon errors with one right answer (18 November review, W3). Figures in the
## text are checked against the records that own them.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NUMBER_WORDS := {"seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12}


static func _count_named(text: String, noun: String) -> int:
	var m := RegEx.create_from_string("\\b(\\w+) %s\\b" % noun).search(text)
	return int(NUMBER_WORDS.get(m.get_string(1), -1)) if m != null else -1


func _test_region_count_matches_the_records(t, lore: Dictionary) -> void:
	var geo: Dictionary = lore["geography"]
	var stated := _count_named(String(geo["country_profile"]["body"]), "regions")
	t.equal(stated, (geo["regions"] as Array).size(), "the country profile counts the regions it lists")
	t.equal(_count_named("the argument among the nine regions", "regions"), 9, "and the counter reads a number word")


const UNITS := ["", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
const TENS := ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]


## 1 to 999 in British words: "one hundred and seventy-seven".
static func _words(n: int) -> String:
	var rest := n % 100
	var tail: String = UNITS[rest] if rest < 20 else TENS[rest / 10] + ("" if rest % 10 == 0 else "-" + UNITS[rest % 10])
	if n < 100:
		return tail
	return UNITS[n / 100] + " hundred" + ("" if rest == 0 else " and " + tail)


## The Chamber's size and majority follow the party seats (19 November cut it
## from 343 and the Codex kept the old figures until 24 December).
func _test_chamber_figures_match_the_parties(t, content: Dictionary) -> void:
	var seats := 0
	for party in content["countries"]["ardenia"]["factions"]:
		seats += int(party["seats"])
	var body := ""
	for entry in content["lore"]["institutions"]["institutions"]:
		if String(entry["id"]) == "national_assembly":
			body = String(entry["body"]).to_lower()
	t.truth(body.begins_with("%s seats" % _words(seats)), "the Chamber entry states the parties' seats")
	t.truth(body.contains("requires %s seats" % _words(seats / 2 + 1)), "and the majority they imply")
	t.equal([_words(89), _words(343), _words(100)], ["eighty-nine", "three hundred and forty-three", "one hundred"], "the word maker reads its own figures")


func _test_timeline_rows_have_titles(t, lore: Dictionary) -> void:
	var dup := []
	var lower := []
	for row in lore["timeline"]["timeline"]:
		if String(row[0]) == String(row[1]):
			dup.append(row[0])
		if String(row[2]).contains("kolvenian union"):
			lower.append(row[1])
	t.equal(dup, [], "no timeline row repeats its date as its title")
	t.equal(lower, [], "the Kolvenian Union is capitalised")
	t.truth("1878–1918" != "Under One Crown", "and a title differs from its date")


func _test_no_fixed_durations_or_cut_systems(t) -> void:
	var content := ContentRepository.load_all()
	var dispatch := JSON.stringify(content["catalogs"]["dispatch_pools"])
	var events := JSON.stringify(content["catalogs"]["events"])
	t.truth(not dispatch.contains("fourteen months"), "Vasca's capture claims no fixed time on the run")
	t.truth(not events.to_lower().contains("pipeline"), "no event names the pipeline after the gas cut")
	t.truth(not events.contains("Our troops"), "events keep to the third person")
	t.truth(not events.contains("the western districts"), "the Vasca events name Anera")
	t.truth(dispatch.contains("capture Vasca"), "while the capture line itself remains")


func _test_owner_canon(t, lore: Dictionary) -> void:
	## Fixed canon for Ardenia's geography.
	var geo: Dictionary = lore["geography"]
	var vetrenka := ""
	for r in geo["regions"]:
		if String(r["id"]) == "vetrenka":
			vetrenka = String(r["body"])
	t.truth(vetrenka.contains("seven per cent") and JSON.stringify(lore["society"]).contains("Vetreni — 7%"), "the Vetreni share and Vetrenka agree at 7%")
	t.truth(geo.has("krasova") and String(geo["krasova"]["body"]).contains("successor state"), "Krasova has its Codex entry")
	t.truth(String(geo["country_profile"]["body"]).contains("Ozmara"), "the four neighbours are named")
	var events := JSON.stringify(ContentRepository.load_all()["catalogs"]["events"])
	t.truth(not RegEx.create_from_string("the Union(?![- ]era)[ .,]").search(events) != null, "the live bloc is always the Economic Union")
	t.truth(events.contains("the Economic Union"), "and it is named")
	t.truth(not JSON.stringify(lore["institutions"]).contains("Chairman of the Council"), "the player is Prime Minister in the lore too")

## Lorvaury: Ardenia's highest ground is about 100 m, so
## the Ardenian records that describe its land claim no highlands, passes or
## valleys. Only these records are read: the neighbours keep their own relief.
const RELIEF := "(?i)\\b(highlands?|uplands?|mountains?|hills?|foothills?|gorges?|valleys?|pass(es)?)\\b"


static func _relief(texts: Dictionary) -> Array:
	var re := RegEx.create_from_string(RELIEF)
	var out := []
	for key in texts:
		var m := re.search(String(texts[key]))
		if m != null:
			out.append("%s: %s" % [key, m.get_string()])
	return out


static func _by_id(rows: Array, ids: Array, label: String) -> Dictionary:
	var out := {}
	for row in rows:
		if String(row["id"]) in ids:
			out["%s %s" % [label, row["id"]]] = String(row["body"])
	return out


func _test_ardenia_is_low_country(t, lore: Dictionary) -> void:
	var geo: Dictionary = lore["geography"]
	var texts := {"country_profile": String(geo["country_profile"]["body"]), "ceasefire_line": String(geo["ceasefire_line"]["body"])}
	var regions := _by_id(geo["regions"], ["anera", "karsen", "orvena", "sela"], "region")
	var cities := _by_id(geo["cities"], ["vashtera_city", "karvel", "lestara", "ordel"], "city")
	t.equal([regions.size(), cities.size()], [4, 4], "sanity: every scanned region and city is found")
	texts.merge(regions)
	texts.merge(cities)
	t.equal(_relief(texts), [], "Ardenia's geography claims no highlands, passes or valleys")
	t.equal(_relief({"probe": "The western highlands are stone villages."}), ["probe: highlands"], "and the scan finds one when it is there")
	t.truth(String(regions["region anera"]).contains("forest and savanna back country"), "Anera's west is forest and savanna back country")
	t.truth(String(geo["ceasefire_line"]["body"]).contains("the ungoverned back country of Anera"), "the ceasefire entry names Anera's back country")
	t.truth(String(geo["ceasefire_line"]["body"]).contains("more than a tenth of the map"), "and claims only the share the map backs (Vetrenka alone is 10.9%)")
	t.truth(String(regions["region sela"]).contains("120,000 hectares") and not String(regions["region sela"]).contains("340,000"), "Sela's farmland fits inside its 160,000 ha")
	var sevra := ""
	for row in lore["timeline"]["timeline"]:
		if String(row[2]).contains("Queen Sevra"):
			sevra = String(row[2])
	t.equal(_relief({"timeline 1340s": sevra}), [], "Sevra's kingdom ran from no northern mountains")
	t.truth(sevra.contains("from the northern forests to the whole of the Kelvet coast"), "but from the northern forests to the coast")


## Vasca's insurgency is in Anera's back country and forests, not its hills.
func _test_vasca_has_no_hills(t) -> void:
	var catalog: Dictionary = ContentRepository.load_all()["catalogs"]["events"]
	var texts := {}
	for event in catalog["events"]:
		if String(event["id"]).begins_with("vasca_"):
			texts[String(event["id"])] = JSON.stringify(event)
	t.equal(texts.size(), 7, "sanity: the seven Vasca events are read")
	t.equal(_relief(texts), [], "no Vasca event puts him in hills, highlands or a valley")
	t.truth(String(texts.get("vasca_stirs", "")).contains("a customs post in the Anera back country"), "the raid is on a back-country customs post")
	t.truth(String(texts.get("vasca_stirs", "")).contains("Sweep the Anera forests"), "and the sweep goes through the forests")


static func _strings(o, path: String, out: Dictionary) -> void:
	if o is String:
		out[path] = o
	elif o is Dictionary:
		for k in o:
			if not String(k).ends_with("id"):
				_strings(o[k], "%s.%s" % [path, k], out)
	elif o is Array:
		for i in (o as Array).size():
			_strings(o[i], "%s[%d]" % [path, i], out)


## Every region, issue and programme line is Ardenian, so the whole catalog is
## read; ids such as highland_corridor are keys for saves and stay.
func _test_regions_have_no_highlands(t) -> void:
	var catalog: Dictionary = ContentRepository.load_all()["catalogs"]["regions_and_programs"]
	var texts := {}
	_strings(catalog, "", texts)
	t.truth(texts.size() > 100, "sanity: the region catalog's text is read (%d lines)" % texts.size())
	t.equal(_relief(texts), [], "no region, issue or programme line claims highlands, uplands or passes")
	var corridor: Dictionary = catalog["regional_issues"]["highland_corridor"]
	t.equal([String(corridor["name"]), String(catalog["region_profiles"]["karsen"]["issue_name"])], ["The Karsen road", "The Karsen road"], "Karsen's issue is its road, named alike in both places")
	t.equal(String(catalog["regional_programs"]["electrification"]["name"]), "Rural electrification scheme", "and the grid scheme is rural, not upland")


## Two lines the code writes (text only): the invitation's
## question for Karsen and the Vasca sweep's report.
func _test_code_lines_have_no_highlands(t) -> void:
	var questions := {}
	for id in Invitation.QUESTIONS:
		questions["question " + String(id)] = String(Invitation.QUESTIONS[id])
	t.truth(questions.size() >= 12, "sanity: the invitation questions are read")
	t.equal(_relief(questions), [], "no invitation question asks about passes or highlands")
	t.equal(String(Invitation.QUESTIONS["highland_corridor"]), "Who keeps Karsen's road open?", "Karsen's asks about its road")
	var arcs := FileAccess.get_file_as_string("res://scripts/native/sim/arcs.gd")
	t.truth(arcs.contains("\"Security forces sweep the Anera forests and close in.\""), "the Vasca sweep goes through the forests")
	t.truth(not arcs.contains("Anera highlands"), "and never the highlands")


## The world map's land borders (Lorvaury, round 11): a country description
## never puts a border where the map has none. "Between A and B" and "beyond A"
## must name countries it borders; the neighbour lists are the map's.
const BORDER_CLAIMS := ["between ([A-Z]\\w+) and (?:the )?([A-Z]\\w+)", "beyond ([A-Z]\\w+)"]
## Waiting on the review (round 11): these stories rest on borders the map moved
## (Haravan's war with Turaz, Yaskar's inland-sea shore), not on a phrase.
const OPEN_BORDER_CLAIMS := ["haravan", "yaskar"]


static func _border_claims(countries: Dictionary) -> Array:
	var ids := {}
	for id in countries:
		ids[String(countries[id].get("name", id))] = String(id)
	var out := []
	for id in countries:
		var text := String(countries[id].get("meta", {}).get("short_description", ""))
		var borders: Array = countries[id].get("neighbours", [])
		for pattern in BORDER_CLAIMS:
			for m in RegEx.create_from_string(pattern).search_all(text):
				for g in range(1, m.get_group_count() + 1):
					var other := String(ids.get(m.get_string(g), ""))
					if other != "" and not borders.has(other) and not out.has(id):
						out.append(String(id))
	out.sort()
	return out


func _test_descriptions_follow_the_map(t) -> void:
	var countries: Dictionary = ContentRepository.load_all().get("countries", {})
	t.equal(_border_claims(countries), OPEN_BORDER_CLAIMS, "every 'between' and 'beyond' names a real border, but the two waiting on the review")
	var probe := {"xan": {"name": "Xan", "neighbours": ["yon"], "meta": {"short_description": "A state between Yon and Zed, beyond Yon."}},
		"yon": {"name": "Yon"}, "zed": {"name": "Zed"}}
	t.equal(_border_claims(probe), ["xan"], "and a claimed border the map lacks is caught")
	probe["xan"]["neighbours"] = ["yon", "zed"]
	t.equal(_border_claims(probe), [], "while one it has passes")
	var kalvia := String(countries["kalvia"].get("meta", {}).get("short_description", ""))
	var beyta := String(countries["beyta"].get("meta", {}).get("short_description", ""))
	t.truth((countries["kalvia"]["neighbours"] as Array).has("krasova") and kalvia.contains("across the border"), "Kalvia borders Krasova, and says so")
	t.truth(beyta.contains("south-east of Azhara") and not beyta.contains("Ilmar"), "Beyta lies south-east of Azhara, far from Ilmar")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepository.load_all()
	var lore: Dictionary = content.get("lore", {})
	_test_chamber_figures_match_the_parties(t, content)
	_test_region_count_matches_the_records(t, lore)
	_test_timeline_rows_have_titles(t, lore)
	_test_no_fixed_durations_or_cut_systems(t)
	_test_owner_canon(t, lore)
	_test_ardenia_is_low_country(t, lore)
	_test_vasca_has_no_hills(t)
	_test_regions_have_no_highlands(t)
	_test_code_lines_have_no_highlands(t)
	_test_descriptions_follow_the_map(t)
	quit(t.finish())
