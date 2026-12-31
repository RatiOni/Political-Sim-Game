extends SceneTree

## L7 words: movements.json, the group names and demand frames in
## household_groups.json, and the two situations a movement opens. Every line is
## filled with the longest region, name and demand the game can make, so a line
## that only breaks for "Southern Mining Basin" is caught here, not in play.
## Numbers belong to the engine ({cost}, {share}); none is typed into the words.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")

## section -> key -> [fields the line must use, fields it may also use].
const SPEC := {
	"log": {"formed": [["movement", "demand"], ["region"]], "faded": [["movement"], []], "ignored": [["movement"], []],
		"met": [["movement"], []], "refused": [["movement"], []]},
	"trail": {"title": [["movement"], []], "claim": [["movement", "demand"], []], "met_reversed": [[], []],
		"faded": [[], []], "ignored": [[], []], "refused": [[], []], "met_left": [[], []], "office_left": [[], []]},
	"messages": {"meet": [["demand"], []], "refuse": [["movement"], []], "champion": [["movement"], []]},
	"reasons": {"only_opposition": [[], []], "not_live": [[], []], "already_met": [[], []], "other_champion": [[], []],
		"already_champion": [[], []], "needs_capital": [["cost"], []]},
}
## The longest a filled line may be, by section.
const LIMITS := {"log": 160, "trail": 160, "messages": 160, "reasons": 60}
const MAX_TITLE := 60
const MAX_DESCRIPTION := 190
const MAX_LABEL := 40
const MAX_OPTION := 102
const MAX_NAME := 46
const MAX_SUFFIX := 24
const MAX_DEMAND := 72
## The fields the two situations are given (MovementsSim._found).
const EVENT_FIELDS := ["movement", "region", "demand"]
const EVENT_OPTIONS := {"movement_formed": ["meet", "refuse", "ignore"], "movement_formed_opposition": ["champion", "leave"]}
const FRAME_FIELDS := {"bill": ["what"], "programme": ["what", "region"], "line": ["what", "share"]}


static func _fields(text: String) -> Array:
	var found := []
	for m in RegEx.create_from_string("\\{([a-z_]+)\\}").search_all(text):
		if not found.has(m.get_string(1)):
			found.append(m.get_string(1))
	return found


static func _has(pattern: String, text: String) -> bool:
	return RegEx.create_from_string(pattern).search(text) != null


static func _longest(texts: Array) -> String:
	var best := ""
	for t in texts:
		if String(t).length() > best.length():
			best = String(t)
	return best


## What is wrong with one line, as the player would read it once filled in.
static func text_problems(where: String, template: String, shown: String, max_len: int, title := false) -> Array:
	var out := []
	if template.strip_edges() == "":
		return ["%s: empty" % where]
	if template.containsn("placeholder") or template.contains("[draft]") or template.contains("[L"):
		out.append("%s: still a placeholder" % where)
	if _has("[0-9]", template):
		out.append("%s: a figure typed into the words" % where)
	if shown.contains("{") or shown.contains("}"):
		out.append("%s: leaves a brace" % where)
	if shown.contains("  ") or shown != shown.strip_edges():
		out.append("%s: a stray space" % where)
	if template.contains("{movement}'s") or template.contains("{movement}\u2019s"):
		out.append("%s: adds 's to a name that can end in an apostrophe" % where)
	if shown.length() > max_len:
		out.append("%s: %d long, limit %d" % [where, shown.length(), max_len])
	var first := shown.unicode_at(0) if shown != "" else 0
	if title:
		if shown.ends_with("."):
			out.append("%s: a title with a full stop" % where)
	else:
		if first < 65 or first > 90:
			out.append("%s: does not start with a capital" % where)
		if not shown.ends_with("."):
			out.append("%s: no full stop" % where)
	return out


static func catalog_problems(movements: Dictionary, sample: Dictionary) -> Array:
	var out := []
	for section in SPEC:
		var rows: Variant = movements.get(section)
		if not rows is Dictionary:
			out.append("%s: missing" % section)
			continue
		for key in SPEC[section]:
			var where := "%s.%s" % [section, key]
			var template: Variant = rows.get(key)
			if not template is String:
				out.append("%s: missing" % where)
				continue
			var need: Array = SPEC[section][key][0]
			var used := _fields(template)
			for f in used:
				if not need.has(f) and not (SPEC[section][key][1] as Array).has(f):
					out.append("%s: {%s} is not carried" % [where, f])
			for f in need:
				if not used.has(f):
					out.append("%s: no {%s}" % [where, f])
			out.append_array(text_problems(where, template, template.format(sample), int(LIMITS[section]), where == "trail.title"))
		for key in rows:
			if not (SPEC[section] as Dictionary).has(key):
				out.append("%s.%s: nothing reads this key" % [section, key])
	return out


## The names: one per group, then the two fallbacks. Each starts with its region.
static func name_problems(names: Dictionary, group_ids: Array, region_names: Array) -> Array:
	var out := []
	var by_group: Variant = names.get("by_group")
	if not by_group is Dictionary:
		return ["names.by_group: missing"]
	var rows := {}
	for id in group_ids:
		rows[String(id)] = by_group.get(String(id))
	rows["(fallback group)"] = names.get("group")
	rows["(fallback region)"] = names.get("region")
	var seen := {}
	for id in rows:
		var t: Variant = rows[id]
		if not t is String or String(t) == "":
			out.append("%s: no name" % id)
			continue
		var template := String(t)
		if not template.begins_with("{region} ") or template.count("{region}") != 1:
			out.append("%s: must start with {region} and carry it once" % id)
			continue
		var suffix := template.trim_prefix("{region} ")
		if _fields(suffix).size() > 0 or _has("[0-9]", suffix) or template.containsn("placeholder") or template.contains("[draft]"):
			out.append("%s: a field, figure or placeholder after the region" % id)
		if suffix.length() > MAX_SUFFIX:
			out.append("%s: %d long after the region, limit %d" % [id, suffix.length(), MAX_SUFFIX])
		if suffix.strip_edges() != suffix or suffix.contains("  "):
			out.append("%s: a stray space" % id)
		for region in region_names:
			var shown := template.format({"region": region})
			if shown.length() > MAX_NAME:
				out.append("%s: %d long in %s, limit %d" % [id, shown.length(), region, MAX_NAME])
		if group_ids.has(id):
			if seen.has(suffix):
				out.append("%s: the same name as %s" % [id, seen[suffix]])
			seen[suffix] = id
	for id in by_group:
		if not group_ids.has(id):
			out.append("%s: a name for a group that does not exist" % id)
	return out


## The three frames. Each is a verb phrase that follows "the government".
static func frame_problems(frames: Dictionary, kinds: Array) -> Array:
	var out := []
	for kind in kinds:
		var frame: Variant = frames.get(String(kind))
		if not frame is String or String(frame) == "":
			out.append("demand_lines.%s: missing" % kind)
			continue
		var used := _fields(String(frame))
		for f in FRAME_FIELDS.get(String(kind), ["what"]):
			if not used.has(f):
				out.append("demand_lines.%s: no {%s}" % [kind, f])
		for f in used:
			if not (FRAME_FIELDS.get(String(kind), ["what"]) as Array).has(f):
				out.append("demand_lines.%s: {%s} is not carried" % [kind, f])
		if String(frame).containsn("placeholder") or String(frame).contains("[draft]"):
			out.append("demand_lines.%s: still a placeholder" % kind)
	return out


## A demand as it reads after "the government": lower case, no stop, short.
static func phrase_problems(phrases: Array) -> Array:
	var out := []
	for p in phrases:
		var text := String(p)
		var first := text.unicode_at(0) if text != "" else 0
		if first < 97 or first > 122:
			out.append("'%s' does not start with a lower-case verb" % text)
		if text.ends_with(".") or text.contains("{") or text.contains("  "):
			out.append("'%s' has a stop, a brace or a stray space" % text)
		if text.length() > MAX_DEMAND:
			out.append("'%s' is %d long, limit %d" % [text, text.length(), MAX_DEMAND])
	return out


static func event_problems(events: Array, sample: Dictionary) -> Array:
	var out := []
	for id in EVENT_OPTIONS:
		var row := {}
		for e in events:
			if String(e.get("id", "")) == id:
				row = e
		if row.is_empty():
			out.append("%s: no such situation" % id)
			continue
		var title := String(row.get("title", ""))
		var description := String(row.get("description", ""))
		out.append_array(text_problems("%s title" % id, title, title.format(sample), MAX_TITLE, true))
		out.append_array(text_problems("%s description" % id, description, description.format(sample), MAX_DESCRIPTION))
		for f in _fields(title + " " + description):
			if not EVENT_FIELDS.has(f):
				out.append("%s: {%s} is not carried" % [id, f])
		for f in ["movement", "demand"]:
			if not _fields(description).has(f):
				out.append("%s description: no {%s}" % [id, f])
		var seen := []
		for o: Dictionary in row.get("options", []):
			var oid := String(o.get("id", ""))
			seen.append(oid)
			var label := String(o.get("label", ""))
			var about := String(o.get("description", ""))
			out.append_array(text_problems("%s/%s label" % [id, oid], label, label, MAX_LABEL, true))
			out.append_array(text_problems("%s/%s description" % [id, oid], about, about, MAX_OPTION))
		if seen != EVENT_OPTIONS[id]:
			out.append("%s: options are %s" % [id, seen])
	return out


## The three causes a movement writes onto a party's ledger (MovementsSim._support
## and _penalty). The ruling party carries them whoever governs, and the ledger is
## on screen while the AI governs, so none says "you".
const CAUSE_IDS := ["movement_met", "movement_refused", "movement_ignored"]


static func cause_problems(labels: Dictionary) -> Array:
	var out := []
	for id in CAUSE_IDS:
		var line := String(labels.get(id, ""))
		if line == "":
			out.append("%s: missing" % id)
			continue
		if _has("(?i)\\byou(r|rs|rself)?\\b", line):
			out.append("%s: says you, but the ruling party carries it" % id)
		if not line.contains("movement"):
			out.append("%s: does not name a movement" % id)
		if line.ends_with("."):
			out.append("%s: ends in a stop" % id)
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var catalogs: Dictionary = ContentRepository.load_all()["catalogs"]
	var movements: Dictionary = catalogs.get("movements", {})
	var h: Dictionary = catalogs["household_groups"]["movements"]
	var group_ids: Array = []
	for g: Dictionary in catalogs["household_groups"]["groups"]:
		group_ids.append(String(g.id))
	var region_names: Array = []
	for id in catalogs["regions_and_programs"]["region_profiles"]:
		region_names.append(String(catalogs["regions_and_programs"]["region_profiles"][id].get("name", id)))
	var longest_region := _longest(region_names)

	t.truth(movements.size() > 0, "movements.json is loaded")
	t.equal(name_problems(h["names"], group_ids, region_names), [], "every group has its own name, starting with its region and short enough everywhere")
	var kinds: Array = []
	for group in h["demands"]:
		for row: Dictionary in h["demands"][group]:
			if not kinds.has(String(row.kind)):
				kinds.append(String(row.kind))
	t.equal(frame_problems(h["demand_lines"], kinds), [], "each kind of demand has a frame with the fields it needs")

	# Every demand row, in its frame, with the longest region.
	var programmes: Dictionary = catalogs["regions_and_programs"]["regional_programs"]
	var lines := {}
	for e: Dictionary in catalogs["budget"]["envelopes"]:
		lines[String(e.id)] = e
	var phrases: Array = []
	for group in h["demands"]:
		for row: Dictionary in h["demands"][group]:
			var what := String(row.id)
			var share := 0.0
			match String(row.kind):
				"bill":
					var law := LawActions.catalog_law(what)
					what = what if law == null else law.name
				"programme":
					what = String(programmes.get(what, {}).get("name", what))
				"line":
					var envelope: Dictionary = lines.get(what, {})
					what = String(envelope.get("name", what))
					share = float(envelope.get("share", 0.0)) + 0.01
			phrases.append(String(h["demand_lines"].get(String(row.kind), "{what}")).format(
				{"what": what, "region": longest_region, "share": "%.1f%%" % (share * 100.0)}))
	t.truth(phrases.size() >= 12, "the catalogue has demands to read")
	t.equal(phrase_problems(phrases), [], "every demand reads as a verb phrase after 'the government'")

	var names: Array = []
	for id in h["names"]["by_group"]:
		names.append(String(h["names"]["by_group"][id]).format({"region": longest_region}))
	names.append(String(h["names"]["region"]).format({"region": longest_region}))
	var sample := {"movement": _longest(names), "demand": _longest(phrases), "region": longest_region, "cost": "6"}
	t.equal(catalog_problems(movements, sample), [], "every movement line is written, carries what it needs, and fits")
	t.equal(event_problems(catalogs["events"]["events"], sample), [], "the two situations are written and fit with the longest name")

	# Both branches: each fault is caught.
	var broken := movements.duplicate(true)
	broken["log"].erase("faded")
	broken["log"]["met"] = "The demand of {movement} has been met"
	broken["log"]["refused"] = "[draft] The demand of {movement} was refused."
	broken["log"]["ignored"] = "{movement}'s demand was ignored by {who}."
	broken["trail"]["title"] = "Demand of {movement}."
	broken["trail"]["claim"] = "The movement demands that the government {demand}."
	broken["messages"]["meet"] = "You promise to {demand} by month 9."
	broken["reasons"]["needs_capital"] = "Requires political capital."
	broken["reasons"]["not_live"] = "That movement is over, or its demand has been met, so there is nothing left for you to champion."
	broken["reasons"]["oddity"] = "Nothing reads this."
	var found := catalog_problems(broken, sample)
	for expected in ["log.faded: missing", "log.met: no full stop", "still a placeholder", "adds 's", "{who} is not carried",
			"trail.title: a title with a full stop", "trail.claim: no {movement}", "a figure typed into the words",
			"reasons.needs_capital: no {cost}", "reasons.not_live: ", "reasons.oddity: nothing reads this key"]:
		t.truth(found.any(func(p: String) -> bool: return p.contains(expected)), "catalogue fault caught: %s" % expected)
	var fixed := broken.duplicate(true)
	fixed["log"]["faded"] = "{movement} has faded."
	t.truth(not catalog_problems(fixed, sample).any(func(p: String) -> bool: return p.begins_with("log.faded")), "a written line passes")

	var odd_names: Dictionary = (h["names"] as Dictionary).duplicate(true)
	odd_names["by_group"]["pensioners"] = "Pensioners' League"
	odd_names["by_group"]["urban_workers"] = "{region} Workers' Committee of the Wage Earners' Union"
	odd_names["by_group"]["salaried_middle"] = h["names"]["by_group"]["small_business"]
	odd_names["by_group"].erase("rural_households")
	odd_names["by_group"]["fishers"] = "{region} Fishers' League"
	var odd := name_problems(odd_names, group_ids, region_names)
	for expected in ["pensioners: must start with {region}", "urban_workers: ", "small_business: the same name as salaried_middle", "rural_households: no name",
			"fishers: a name for a group that does not exist"]:
		t.truth(odd.any(func(p: String) -> bool: return p.contains(expected)), "name fault caught: %s" % expected)

	t.equal(frame_problems({"bill": "pass the Act", "programme": "start {what}", "line": "raise {what} to {share} by {when}"}, kinds).size(), 3,
		"a frame without its field, or with a field nothing fills, is caught")
	t.equal(phrase_problems(["Pass the Act", "start the plan.", "raise Defence spending to 16.0% of the budget"]).size(), 2,
		"a phrase that starts in capitals or ends in a stop is caught, a good one passes")

	var bad_events: Array = (catalogs["events"]["events"] as Array).duplicate(true)
	for e: Dictionary in bad_events:
		if String(e.get("id", "")) == "movement_formed":
			e["title"] = "[draft] {movement} Takes to the Streets, Demanding {demand}, and Nothing Less Than the Whole Budget"
			e["description"] = "In {region}, {movement} demands: {demand}"
			e["options"][0]["description"] = "Commit to it. " + "It counts only when it is done. ".repeat(4)
			e["options"].remove_at(2)
		if String(e.get("id", "")) == "movement_formed_opposition":
			e["description"] = "After months of hardship, {leader} has formed."
	var bad := event_problems(bad_events, sample)
	for expected in ["movement_formed title: still a placeholder", "movement_formed title: ", "movement_formed description: no full stop",
			"movement_formed/meet description: ", "movement_formed: options are", "movement_formed_opposition: {leader} is not carried",
			"movement_formed_opposition description: no {demand}"]:
		t.truth(bad.any(func(p: String) -> bool: return p.contains(expected)), "situation fault caught: %s" % expected)
	t.truth(event_problems([], sample).size() == 2, "a missing situation is caught")
	# The causes a movement writes onto the ruling party's ledger.
	t.equal(cause_problems(catalogs["causes"]["labels"]), [], "the movement causes on a party's ledger do not say you")
	var you_found := cause_problems({"movement_met": "You met a movement's demand", "movement_refused": "A movement was refused.", "movement_ignored": "Your move was ignored"})
	for expected in ["movement_met: says you", "movement_refused: ends in a stop", "movement_ignored: says you", "movement_ignored: does not name a movement"]:
		t.truth(you_found.any(func(p: String) -> bool: return p.contains(expected)), "cause fault caught: %s" % expected)
	t.equal(cause_problems({"movement_met": "A movement's demand was met", "movement_refused": "A movement was refused", "movement_ignored": "A movement was ignored"}), [],
		"neutral causes pass")
	t.truth(cause_problems({}).size() == 3, "a missing cause is caught")
	quit(t.finish())
