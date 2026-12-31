extends SceneTree

## The glossary (lore/glossary.json): the words the screens use, in plain language,
## read in the Codex beside History and Places. One meaning to a word. The figures
## belong to the engine, so a body says what moves a thing and never how far, and no
## number is typed into it. Every check below is run on the real file and again on a
## sample with that fault, so a check that stopped looking would be noticed.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")

const MIN_TERMS := 40
const MAX_NAME := 32
const MIN_BODY := 40
const MAX_BODY := 420
const MAX_SENTENCES := 3
## Words a screen already explains on hover (scripts/app.gd VITAL_TERMS and REGION_TERMS).
## Each has an entry here, so the hover and the Codex never disagree about what exists.
const REQUIRED := ["Approval", "Stability", "Political capital", "Growth", "Unemployment", "Inflation", "Public debt", "Revenue",
	"Expenditure", "Balance", "Pressure", "State reach"]
## Phrases that decorate a sentence instead of saying something.
const STOCK := ["at the end of the day", "double-edged", "delicate balance", "balancing act", "tightrope", "tip of the iceberg",
	"no easy answers", "every vote counts", "game of chance", "in the final analysis"]
## House spelling is British and -ise. These are the slips that have turned up.
const SPELLING := "(?i)\\b(program|programs|defense|labor|favor|favors|center|centers|color|honor|behavior|neighbor|neighbors)\\b|(?i)\\b[a-z]{3,}iz(e|es|ed|ing|ation|ations)\\b"


static func _has(pattern: String, text: String) -> bool:
	return RegEx.create_from_string(pattern).search(text) != null


static func _sentences(text: String) -> int:
	return RegEx.create_from_string("[.!?](\\s+|$)").search_all(text).size()


## What is wrong with the list of terms. `other_titles` are the titles the other
## Codex sections already use; a term must not share one, or Find lists both.
static func term_problems(terms: Variant, other_titles: Array) -> Array:
	if not terms is Array:
		return ["terms: not a list"]
	var out := []
	var seen := {}
	var previous := ""
	var taken := other_titles.map(func(s: Variant) -> String: return String(s).to_lower())
	for row in terms:
		if not row is Dictionary:
			out.append("a term that is not a record")
			continue
		var keys: Array = row.keys()
		keys.sort()
		var name := String(row.get("name", ""))
		var where := "'%s'" % name
		if keys != ["body", "name"] or not row.get("name") is String or not row.get("body") is String:
			out.append("%s: a term is {name, body} and nothing else" % where)
			continue
		if name.length() < 3 or name.length() > MAX_NAME:
			out.append("%s: a name of %d characters, wanted 3 to %d" % [where, name.length(), MAX_NAME])
		if not _has("^[A-Z][A-Za-z' -]*$", name):
			out.append("%s: a name starts with a capital and holds letters, spaces, hyphens and apostrophes" % where)
		if seen.has(name.to_lower()):
			out.append("%s: defined twice" % where)
		seen[name.to_lower()] = true
		if taken.has(name.to_lower()):
			out.append("%s: another Codex section already has this title" % where)
		if previous != "" and name.to_lower() < previous:
			out.append("%s: out of order, after '%s'" % [where, previous])
		previous = name.to_lower()
		out.append_array(body_problems(where, String(row.get("body"))))
	return out


static func body_problems(where: String, body: String) -> Array:
	var out := []
	if body.length() < MIN_BODY or body.length() > MAX_BODY:
		out.append("%s: a body of %d characters, wanted %d to %d" % [where, body.length(), MIN_BODY, MAX_BODY])
	if body == "":
		return out
	var first := body.unicode_at(0)
	if first < 65 or first > 90:
		out.append("%s: the body does not start with a capital" % where)
	if not body.ends_with("."):
		out.append("%s: the body does not end with a full stop" % where)
	if _has("[0-9]", body):
		out.append("%s: a figure typed into the words" % where)
	if body.contains("{") or body.contains("}") or body.contains("  ") or body != body.strip_edges():
		out.append("%s: a brace or a stray space" % where)
	if body.contains("\u2014") or body.contains("\u2013") or body.contains(";") or body.contains("!") or body.contains("?"):
		out.append("%s: a dash, a semicolon or a mark that is not a full stop" % where)
	if body.containsn("e.g.") or body.containsn("i.e.") or body.containsn("etc."):
		out.append("%s: an abbreviation the sentence count cannot read" % where)
	if body.containsn("placeholder") or body.contains("[draft]") or body.containsn("todo") or body.containsn("tbd"):
		out.append("%s: still a placeholder" % where)
	if _sentences(body) > MAX_SENTENCES or _sentences(body) < 1:
		out.append("%s: %d sentences, wanted 1 to %d" % [where, _sentences(body), MAX_SENTENCES])
	for phrase in STOCK:
		if body.containsn(phrase):
			out.append("%s: stock phrase '%s'" % [where, phrase])
	if _has(SPELLING, body):
		out.append("%s: not the house spelling" % where)
	return out


## Terms the screens already explain on hover, each of which must be defined.
static func missing_terms(terms: Array, required: Array) -> Array:
	var have := terms.map(func(r: Dictionary) -> String: return String(r.get("name", "")).to_lower())
	return required.filter(func(n: String) -> bool: return not have.has(n.to_lower()))


func _initialize() -> void:
	var t = TestSupportScript.new()

	# Both branches: each fault is caught, and a clean list passes. These need no file.
	var clean := [{"name": "Approval", "body": "How the public rates the government. It moves each month with the economy and public services."},
		{"name": "Bill", "body": "A proposed law. It becomes law only if the Chamber votes for it."}]
	t.equal(term_problems(clean, []), [], "a clean list passes")
	var faults := {
		"a term is {name, body}": [{"name": "Approval", "body": "How the public rates the government.", "id": "approval"}],
		"a name of": [{"name": "Ab", "body": "How the public rates the government in every month of the year."}],
		"a name starts with a capital": [{"name": "approval", "body": "How the public rates the government in every month of the year."}],
		"defined twice": [{"name": "Bill", "body": "A proposed law. It becomes law only if the Chamber votes for it."},
			{"name": "bill", "body": "A proposed law. It becomes law only if the Chamber votes for it."}],
		"another Codex section already has this title": [{"name": "Crown", "body": "A proposed law. It becomes law only if the Chamber votes for it."}],
		"out of order": [{"name": "Bill", "body": "A proposed law. It becomes law only if the Chamber votes for it."},
			{"name": "Approval", "body": "How the public rates the government. It moves each month with the economy."}],
		"a body of": [{"name": "Bill", "body": "A law."}],
		"does not start with a capital": [{"name": "Bill", "body": "a proposed law that the Chamber has yet to vote on in full."}],
		"does not end with a full stop": [{"name": "Bill", "body": "A proposed law that the Chamber has yet to vote on in full"}],
		"a figure typed into the words": [{"name": "Bill", "body": "A proposed law that needs 89 votes in the Chamber to pass."}],
		"a brace or a stray space": [{"name": "Bill", "body": "A proposed law that needs {votes} in the Chamber to pass."}],
		"a dash, a semicolon": [{"name": "Bill", "body": "A proposed law \u2014 it needs the Chamber to vote for it in full."}],
		"an abbreviation": [{"name": "Bill", "body": "A proposed law, e.g. a budget bill that the Chamber must vote on."}],
		"still a placeholder": [{"name": "Bill", "body": "[draft] A proposed law that the Chamber has yet to vote on."}],
		"sentences, wanted": [{"name": "Bill", "body": "A proposed law. The Chamber votes on it. A majority passes it. A minority loses. Then it is law."}],
		"stock phrase": [{"name": "Bill", "body": "A proposed law, and a delicate balance for any government to strike."}],
		"not the house spelling": [{"name": "Programme", "body": "A program of public works that the government starts in a region."}],
		"not a record": [5],
	}
	for expected in faults:
		var found := term_problems(faults[expected], ["Crown"])
		t.truth(found.any(func(p: String) -> bool: return p.contains(expected)), "term fault caught: %s" % expected)
	t.truth(term_problems("nothing", []).size() == 1, "a glossary that is not a list is caught")
	t.equal(missing_terms(clean, ["Approval", "Stability"]), ["Stability"], "a missing required word is named, a present one is not")

	# The real file.
	var lore: Dictionary = ContentRepository.load_all().get("lore", {})
	var file: Variant = lore.get("glossary")
	t.truth(file is Dictionary, "lore/glossary.json loads under lore.glossary")
	if not file is Dictionary:
		quit(t.finish())
		return
	t.equal((file as Dictionary).keys(), ["terms"], "the file holds one list, terms")
	var terms: Array = file.get("terms", [])
	t.truth(terms.size() >= MIN_TERMS, "the glossary defines enough words (%d)" % terms.size())

	var other: Array = []
	for section: Dictionary in CodexModel.sections(lore):
		if String(section.get("id", "")) in ["terms", "glossary"]:
			continue
		for entry: Dictionary in section["entries"]:
			other.append(entry["title"])
	t.truth(other.size() > 20, "the other Codex sections give titles to keep clear of")

	t.equal(term_problems(terms, other), [], "every term is named, sorted, plain, short and free of typed figures")
	t.equal(missing_terms(terms, REQUIRED), [], "every word a screen explains on hover is defined here")

	# The Codex reads a lore file's {name, body} records; each term must become one entry.
	var entries: Array = CodexModel.sections({"timeline": file})[0]["entries"]
	t.equal(entries.size(), terms.size(), "the Codex turns every term into an entry")
	var same := true
	for i in terms.size():
		same = same and entries[i]["title"] == terms[i]["name"] and entries[i]["body"] == terms[i]["body"]
	t.truth(same, "each entry carries its term's name and body")
	quit(t.finish())
