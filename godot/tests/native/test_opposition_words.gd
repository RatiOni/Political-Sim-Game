extends SceneTree

## L10 words: opposition.json (the claims, courting a bloc, calling in a favour, the
## answers to the published alternative) and the follow-up situation that asks for
## them. Every claim line is filled with each of the claimable issues, so a phrase
## that only reads badly in the middle of a sentence is caught here, not in play.
## Numbers belong to the engine ({months}); none is typed into the words.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")

## group -> key -> fields the line must use (and may use: nothing else).
const SPEC := {
	"court.reasons": {"not_governing": [], "cooldown_one": [], "cooldown_many": ["months"]},
	"court.messages": {"heard": ["bloc"], "refused": ["bloc"]},
	"favour.reasons": {"not_opposition": [], "unknown_vote": [], "owes_nothing": [], "already_called": [], "already_against": [], "no_bill": []},
	"favour.messages": {"called_in": []},
	"results": {"holds": [], "fails": [], "revised": []},
}
## The longest a filled line may be, by group (reasons sit beside a button).
const LIMITS := {"court.reasons": 90, "court.messages": 130, "favour.reasons": 90, "favour.messages": 130, "results": 120}
const ROW_PREFIX := "Your issue: "
const MAX_LABEL := 60
const MAX_ISSUE := 42
const MAX_COUNTER := 120
const MAX_TITLE := 60
const MAX_DESCRIPTION := 190
const MAX_OPTION_LABEL := 40
const MAX_OPTION := 102
const EVENT_ID := "opposition_alternative_tested"
const EVENT_OPTIONS := ["stand_by_costings", "revise_quietly"]
const NEGATION := "\\b(not|fail|fails|failed|lose|loses|lost|collapse|collapses)\\b"


static func _fields(text: String) -> Array:
	var found := []
	for m in RegEx.create_from_string("\\{([a-z_]+)\\}").search_all(text):
		if not found.has(m.get_string(1)):
			found.append(m.get_string(1))
	return found


static func _has(pattern: String, text: String) -> bool:
	return RegEx.create_from_string(pattern).search(text.to_lower()) != null


## What is wrong with one line, as the player would read it once filled in.
static func text_problems(where: String, template: String, shown: String, max_len: int, title := false) -> Array:
	var out := []
	if template.strip_edges() == "":
		return ["%s: empty" % where]
	if template.containsn("placeholder") or template.contains("[L10") or template.contains("[draft]"):
		out.append("%s: still a placeholder" % where)
	if _has("[0-9]", template):
		out.append("%s: a figure typed into the words" % where)
	if shown.contains("{") or shown.contains("}"):
		out.append("%s: leaves a brace" % where)
	if shown.contains("  ") or shown != shown.strip_edges():
		out.append("%s: a stray space" % where)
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


static func claim_problems(claims: Dictionary, signal_ids: Array) -> Array:
	var out := []
	var labels: Variant = claims.get("labels")
	var issues: Variant = claims.get("issues")
	if not labels is Dictionary or not issues is Dictionary:
		return ["claims: labels or issues missing"]
	var seen := {}
	for id in signal_ids:
		var issue := String(issues.get(id, ""))
		var label := String(labels.get(id, ""))
		if issue == "" or label == "":
			out.append("%s: no label or no issue" % id)
			continue
		var first := issue.unicode_at(0)
		if first < 97 or first > 122:
			out.append("%s: the issue '%s' does not start in lower case" % [id, issue])
		if issue.ends_with(".") or issue.containsn("placeholder") or _has("[0-9{}]", issue) or issue.length() > MAX_ISSUE:
			out.append("%s: the issue '%s' has a stop, a figure, a brace or is over %d long" % [id, issue, MAX_ISSUE])
		if issue.begins_with("the government"):
			out.append("%s: the issue '%s' starts with 'the government', which the counter line already says" % [id, issue])
		if seen.has(issue):
			out.append("%s: the same issue as %s" % [id, seen[issue]])
		seen[issue] = id
		if not label.begins_with(ROW_PREFIX) or not label.ends_with(issue):
			out.append("%s: the label '%s' is not '%s' and the issue" % [id, label, ROW_PREFIX])
		if label.length() > MAX_LABEL or label.ends_with("."):
			out.append("%s: the label is over %d long or ends in a stop" % [id, MAX_LABEL])
	for id in labels:
		if not signal_ids.has(id):
			out.append("%s: a label for an issue nobody can claim" % id)
	for id in issues:
		if not signal_ids.has(id):
			out.append("%s: an issue nobody can claim" % id)
	var counter := String(claims.get("counter", ""))
	if _fields(counter) != ["issue"]:
		out.append("claims.counter: must use {issue} and nothing else")
	for id in signal_ids:
		out.append_array(text_problems("claims.counter with %s" % id, counter, counter.format({"issue": String(issues.get(id, ""))}), MAX_COUNTER))
	return out


## One group of lines (court.reasons, results, ...) against its SPEC.
static func group_problems(catalog: Dictionary, group: String, sample: Dictionary) -> Array:
	var out := []
	var rows: Variant = catalog
	for part in group.split("."):
		rows = rows.get(part) if rows is Dictionary else null
	if not rows is Dictionary:
		return ["%s: missing" % group]
	for key in SPEC[group]:
		var where := "%s.%s" % [group, key]
		var template: Variant = rows.get(key)
		if not template is String:
			out.append("%s: missing" % where)
			continue
		var need: Array = SPEC[group][key]
		var used := _fields(template)
		for f in used:
			if not need.has(f):
				out.append("%s: {%s} is not carried" % [where, f])
		for f in need:
			if not used.has(f):
				out.append("%s: no {%s}" % [where, f])
		out.append_array(text_problems(where, template, template.format(sample), int(LIMITS[group])))
	for key in rows:
		if not (SPEC[group] as Dictionary).has(key):
			out.append("%s.%s: nothing reads this key" % [group, key])
	return out


## The lines that must say opposite things must not be swapped.
static func meaning_problems(catalog: Dictionary) -> Array:
	var out := []
	var results: Dictionary = catalog.get("results", {})
	if _has(NEGATION, String(results.get("holds", ""))):
		out.append("results.holds reads as a failure")
	if not _has(NEGATION, String(results.get("fails", ""))):
		out.append("results.fails does not say the costings failed")
	var messages: Dictionary = catalog.get("court", {}).get("messages", {})
	if not _has("listen", String(messages.get("heard", ""))) or _has("turns you down|refuse|closes ranks", String(messages.get("heard", ""))):
		out.append("court.messages.heard does not read as a bloc that listens")
	if not _has("turns you down|refuse", String(messages.get("refused", ""))) or _has("listens", String(messages.get("refused", ""))):
		out.append("court.messages.refused does not read as a bloc that refuses")
	var reasons: Dictionary = catalog.get("court", {}).get("reasons", {})
	if _has("\\bnext month\\b", String(reasons.get("cooldown_many", ""))) or not String(reasons.get("cooldown_one", "")).contains("next month"):
		out.append("court.reasons: cooldown_one must say next month, cooldown_many must say how many")
	return out


static func event_problems(events: Array) -> Array:
	var row := {}
	for e in events:
		if String(e.get("id", "")) == EVENT_ID:
			row = e
	if row.is_empty():
		return ["%s: no such situation" % EVENT_ID]
	var out := []
	var title := String(row.get("title", ""))
	var description := String(row.get("description", ""))
	out.append_array(text_problems("%s title" % EVENT_ID, title, title, MAX_TITLE, true))
	out.append_array(text_problems("%s description" % EVENT_ID, description, description, MAX_DESCRIPTION))
	if _fields(title + description).size() > 0:
		out.append("%s: it is given no fields" % EVENT_ID)
	var seen := []
	for o: Dictionary in row.get("options", []):
		var oid := String(o.get("id", ""))
		seen.append(oid)
		var label := String(o.get("label", ""))
		var about := String(o.get("description", ""))
		out.append_array(text_problems("%s/%s label" % [EVENT_ID, oid], label, label, MAX_OPTION_LABEL, true))
		out.append_array(text_problems("%s/%s description" % [EVENT_ID, oid], about, about, MAX_OPTION))
	if seen != EVENT_OPTIONS:
		out.append("%s: options are %s" % [EVENT_ID, seen])
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var loaded: Dictionary = ContentRepository.load_all()
	var catalogs: Dictionary = loaded["catalogs"]
	var words: Dictionary = catalogs.get("opposition", {})
	var signal_ids: Array = []
	for d: Dictionary in MonthlyMoves.DEFINITIONS:
		if not signal_ids.has(String(d["signal"])):
			signal_ids.append(String(d["signal"]))
	var blocs: Array = []
	for f: Dictionary in loaded["countries"]["ardenia"]["factions"]:
		for w: Dictionary in f.get("wings", []):
			blocs.append(String(w["name"]))
	var longest_bloc := ""
	for b in blocs:
		if String(b).length() > longest_bloc.length():
			longest_bloc = String(b)
	var sample := {"bloc": longest_bloc, "months": "3"}

	t.truth(words.size() > 0 and signal_ids.size() >= 17, "opposition.json is loaded, and there are issues to claim")
	t.equal(claim_problems(words.get("claims", {}), signal_ids), [], "every claimable issue has a row label and a phrase that reads in the counter line")
	for group in SPEC:
		t.equal(group_problems(words, group, sample), [], "%s are written, carry what they need, and fit" % group)
	t.equal(meaning_problems(words), [], "the lines that say opposite things are not swapped")
	t.equal(event_problems(catalogs["events"]["events"]), [], "the follow-up situation is written and fits")

	# Both branches: each fault is caught.
	var broken: Dictionary = words.duplicate(true)
	broken["claims"]["labels"].erase("inflation_pressure")
	broken["claims"]["issues"]["rural_hardship"] = "Rural hardship."
	broken["claims"]["issues"]["debt_pressure"] = "the government's debt"
	broken["claims"]["issues"]["new_law"] = "weak administration"
	broken["claims"]["labels"]["unemployment_pressure"] = "Unemployment"
	broken["claims"]["issues"]["fake_signal"] = "nothing"
	broken["claims"]["counter"] = "The government moves on {topic} in 3 months."
	var found := claim_problems(broken["claims"], signal_ids)
	for expected in ["inflation_pressure: no label or no issue", "does not start in lower case", "starts with 'the government'",
			"new_law: the same issue as bureaucratic_gap", "unemployment_pressure: the label", "fake_signal: an issue nobody can claim",
			"claims.counter: must use {issue}", "a figure typed into the words"]:
		t.truth(found.any(func(p: String) -> bool: return p.contains(expected)), "claim fault caught: %s" % expected)

	var bad: Dictionary = words.duplicate(true)
	bad["court"]["reasons"].erase("cooldown_one")
	bad["court"]["reasons"]["cooldown_many"] = "You courted them recently. Try again later."
	bad["court"]["messages"]["heard"] = "{bloc} turns you down and closes ranks."
	bad["court"]["messages"]["refused"] = "The Grange listens to your approach, and {who} knows."
	bad["favour"]["reasons"]["no_bill"] = "[L10 placeholder] No government bill is before parliament."
	bad["favour"]["reasons"]["extra"] = "Nothing reads this."
	bad["favour"]["messages"]["called_in"] = "you call in the favour"
	bad["results"]["holds"] = "The costings do not hold."
	bad["results"]["fails"] = "Your costings survive the scrutiny."
	bad["results"]["revised"] = "You correct the weak sums quietly before anyone checks them, and the sums are right again, but it costs you a little credibility with the voters who were watching."
	for expected in [["court.reasons", "cooldown_one: missing"], ["court.reasons", "cooldown_many: no {months}"], ["court.messages", "refused: {who} is not carried"],
			["favour.reasons", "still a placeholder"], ["favour.reasons", "extra: nothing reads this key"], ["favour.messages", "does not start with a capital"],
			["results", "revised: "]]:
		t.truth(group_problems(bad, expected[0], sample).any(func(p: String) -> bool: return p.contains(expected[1])), "line fault caught in %s: %s" % expected)
	var meaning := meaning_problems(bad)
	for expected in ["results.holds reads as a failure", "results.fails does not say", "court.messages.heard does not read", "court.messages.refused does not read",
			"court.reasons: cooldown_one must say next month"]:
		t.truth(meaning.any(func(p: String) -> bool: return p.contains(expected)), "swapped or vague meaning caught: %s" % expected)

	var bad_events: Array = (catalogs["events"]["events"] as Array).duplicate(true)
	for e: Dictionary in bad_events:
		if String(e.get("id", "")) == EVENT_ID:
			e["title"] = "[L10] The Alternative Is Tested."
			e["description"] = "[L10 placeholder] The economists have a look at {plan}"
			e["options"][0]["description"] = "Defend every figure in public. " + "It holds only if voters already trust your party. ".repeat(3)
			e["options"].remove_at(1)
	var problems := event_problems(bad_events)
	for expected in ["title: still a placeholder", "title: a title with a full stop", "description: no full stop", "it is given no fields",
			"stand_by_costings description: ", "options are"]:
		t.truth(problems.any(func(p: String) -> bool: return p.contains(expected)), "situation fault caught: %s" % expected)
	t.equal(event_problems([]), ["%s: no such situation" % EVENT_ID], "a missing situation is caught")
	quit(t.finish())
