extends SceneTree

## Visual polish, item 5: every kind of Needs You row has a mark. Each event
## category in the catalogue and each alert kind `Alerts.rows` adds resolves
## to a 16x16 picture, the kinds that mean different things look different,
## and an unknown tag still gets one.

const T = preload("res://scripts/native/testing/test_support.gd")
const EVENTS := "res://data/native/catalogs/events.json"
## The tags `Alerts.rows` and `Relevance` add themselves.
const ALERT_TAGS := ["Ministry", "Armed clash", "Incident", "Confidence", "Budget"]


func _initialize() -> void:
	var t = T.new()
	var tags := {}
	var events: Variant = JSON.parse_string(FileAccess.get_file_as_string(EVENTS))
	var rows: Array = events if events is Array else (events as Dictionary).get("events", [])
	for row in rows:
		if row is Dictionary and row.has("category"):
			tags[String(row["category"])] = true
	t.truth(tags.size() >= 8, "the event catalogue names its categories (%d)" % tags.size())
	for tag in ALERT_TAGS:
		tags[tag] = true
	for tag in tags:
		t.truth(NeedsMarks.MARK_OF.has(tag), "%s has a mark of its own, not the fallback" % tag)
		var tex := NeedsMarks.texture(tag)
		t.truth(tex != null and tex.get_size() == Vector2(16, 16), "%s's mark is a 16x16 picture" % tag)
	t.equal(NeedsMarks.mark_of("Something new"), NeedsMarks.FALLBACK, "an unknown tag falls back")
	t.truth(NeedsMarks.texture("Something new") != null, "and the fallback has a picture")
	var seen := {}
	for mark in NeedsMarks.MARK_OF.values() + [NeedsMarks.FALLBACK]:
		if seen.has(mark):
			continue
		var img := (load(NeedsMarks.PATH % mark) as Texture2D).get_image()
		var key := img.get_data().hex_encode()
		t.truth(not seen.values().has(key), "the %s mark differs from every other" % mark)
		seen[mark] = key
	quit(t.finish())
