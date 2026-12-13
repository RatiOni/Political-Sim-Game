extends SceneTree

## Each Needs You row
## carries its kind's mark (visual-polish's NeedsMarks) and its deadline. No
## row changes height, and the detail line keeps its 30-character budget
## (TextBudget.NEEDS_DETAIL) at 1280x720 and 1920x1080. The mark is 16 px in a
## narrow column. The asker's face is not shown (no
## faces in Needs You, the detail stays 30): beside the 32 px face slot the
## detail line holds 28 characters at both sizes, measured here.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const FACE := {"seed": "envoy_krasova", "sphere": "krasova", "gender": "f"}


func _initialize() -> void:
	_run.call_deferred()


func _whole(label: Label) -> bool:
	var font := label.get_theme_font("font")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x <= label.size.x + 0.5


func _fits(label: Label) -> int:
	var font := label.get_theme_font("font")
	var n := 0
	while font.get_string_size("W".repeat(n + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x <= label.size.x:
		n += 1
	return n


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_needs_row_marks")
	var app: Node = await h.fresh("government")
	var needs: NeedsPanel = app.find_child("NeedsPanel", true, false)
	var rows := needs._rows
	var snap: Dictionary = app.snapshot.duplicate(true)
	snap["tiers"] = snap.get("tiers", {}).merged({"needs": [
		{"title": "Krasova asks for an answer", "tag_name": "Diplomatic", "portrait": FACE, "decision": true, "days_left": 5, "route": {"desk": "diplomacy"}},
		{"title": "The budget is due", "tag_name": "Budget", "route": {"desk": "budget"}},
		{"title": "A clash on the border", "tag_name": "Something new", "route": {"desk": "diplomacy"}}], "needs_more": 0}, true)

	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var tag: String = "%d" % size.y
		root.size = size
		app._resize_layout()
		await h.frames(3)
		needs.show_items([], 0, {})
		await h.frames(2)
		var heights: Array = rows.map(func(r: Control) -> float: return r.size.y)
		app.apply_snapshot(snap)
		app._decisions_key = 0
		app._show_tiers()
		await h.frames(2)
		var agenda: int = app._guide.agenda_rows(app.snapshot).size()
		t.equal(agenda, 0, "%s: sanity: the guide adds no rows of its own here" % tag)
		var expect := [NeedsMarks.texture("Diplomatic"), NeedsMarks.texture("Budget"), NeedsMarks.texture("other")]
		for i in 3:
			var mark := rows[i].find_child("Mark", true, false) as TextureRect
			t.truth(mark.visible and mark.texture == expect[i] and mark.size == NeedsPanel.BADGE, "%s row %d: the row shows its kind's mark at 16 px (an unknown kind the fallback)" % [tag, i])
			t.equal(mark.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "%s row %d: drawn with nearest filtering" % [tag, i])
			t.truth(not (rows[i].find_child("Portrait", true, false) as Control).visible, "%s row %d: no face, even where the engine sends one" % [tag, i])
			t.equal((rows[i].get_child(0) as Control).offset_left, NeedsPanel.MARK_ROOM, "%s row %d: the words start after the mark" % [tag, i])
			t.truth(mark.position.x + mark.size.x <= NeedsPanel.MARK_ROOM, "%s row %d: and clear of it" % [tag, i])
		t.truth(String((rows[0].find_child("Due", true, false) as Label).text) != "", "%s: a decision's deadline shows" % tag)
		t.truth(not (rows[3].find_child("Mark", true, false) as Control).visible, "%s: an empty row has no mark" % tag)
		t.equal(rows.map(func(r: Control) -> float: return r.size.y), heights, "%s: no row changed height" % tag)

		# The detail budget holds beside a mark; beside a face it would not.
		needs.show_items([{"title": "Business", "detail": "W".repeat(TextBudget.NEEDS_DETAIL), "tag_name": "Diplomatic", "route": {"desk": "diplomacy"}}], 0, {})
		await h.frames(2)
		t.truth(_whole(rows[0].find_child("Detail", true, false) as Label), "%s: a %d-character detail reads whole beside a mark" % [tag, TextBudget.NEEDS_DETAIL])
		needs.show_items([{"title": "Business", "detail": "x", "tag_name": "Diplomatic", "portrait": FACE, "route": {"desk": "diplomacy"}}], 0, {})
		await h.frames(2)
		var beside_face := _fits(rows[0].find_child("Detail", true, false) as Label)
		print("NEEDS DETAIL %s beside a face: %d characters" % [tag, beside_face])
		t.truth(beside_face < TextBudget.NEEDS_DETAIL, "%s: beside a face the line holds fewer than %d (%d), as the no-faces rule assumes" % [tag, TextBudget.NEEDS_DETAIL, beside_face])
		# The invitation row (nothing to decide) carries no mark.
		needs.show_items([], 0, {"region_id": "anera", "text": "17% are out of work. What do they lack?"})
		await h.frames(2)
		t.truth(not (rows[0].find_child("Mark", true, false) as Control).visible, "%s: the opening invitation carries no mark" % tag)
	h.finish()
	quit(t.finish())
