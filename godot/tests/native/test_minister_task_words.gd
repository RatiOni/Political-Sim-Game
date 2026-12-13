extends SceneTree

## The standing tasks a minister can hold (L4 spec, review revisions 18 Nov):
## three per core portfolio, two for Justice now that Rights review is dropped.
## Each has a plain name and a line saying what it does, with no figure (the
## engine owns the magnitudes). Round 12: the three refusals when a task cannot
## be set, and the cause label shown alone in a "because" row.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NAME := 24
const LINE := 60
const TARGETS := ["", "region", "ministry", "country"]
const WORDS := {"refusals": [["no_minister", "unknown_task", "needs_target"], 60],
	"labels": [["task_reaction"], 30]}


static func _bad_words(catalog: Dictionary) -> Array:
	var out := []
	for section in WORDS:
		for key in WORDS[section][0]:
			var line := String((catalog.get(section, {}) as Dictionary).get(key, ""))
			if line.is_empty() or line.length() > int(WORDS[section][1]):
				out.append("%s.%s" % [section, key])
	return out


static func _bad(rows: Array) -> Array:
	var out := []
	for row in rows:
		var id := String(row.get("id", "?"))
		if String(row.get("name", "")).is_empty() or String(row["name"]).length() > NAME:
			out.append("%s: name" % id)
		var line := String(row.get("line", ""))
		if line.is_empty() or line.length() > LINE or RegEx.create_from_string("[0-9%]").search(line) != null:
			out.append("%s: line" % id)
		if not TARGETS.has(String(row.get("target", "?"))):
			out.append("%s: target" % id)
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var catalog: Dictionary = ContentRepository.load_all()["catalogs"].get("minister_tasks", {})
	t.equal(_bad_words(catalog), [], "the refusals and the task label are there and fit their slots")
	t.equal(_bad_words({"labels": {"task_reaction": "x".repeat(31)}}), ["refusals.no_minister", "refusals.unknown_task", "refusals.needs_target", "labels.task_reaction"], "a missing refusal or a label too long is caught")
	var rows: Array = catalog.get("minister_tasks", [])
	var per := {}
	for row in rows:
		per[String(row["portfolio"])] = int(per.get(String(row["portfolio"]), 0)) + 1
	var expected := {}
	for p in CabinetActions.CORE_PORTFOLIOS:
		expected[p] = 2 if p == "Justice" else 3
	t.equal(per, expected, "three tasks per core portfolio, two for Justice")
	t.equal(_bad(rows), [], "each has a short name, a plain line with no figure, and a known target")
	t.equal(_bad([{"id": "x", "name": "Collect", "line": "Revenue +0.3% while it runs.", "target": "party"}]), ["x: line", "x: target"], "a figure in a line or an unknown target is caught")
	quit(t.finish())
