extends SceneTree

## QA plan item 6 (18 Nov review): the dashboard's party list. At 1280x720 and
## 1920x1080, with the dashboard unscrolled, the assembly verdict and the
## first party row sit whole above the panel's fold, and every party name reads
## whole (no trim). The rest of the list may scroll (appendix-ui item 13).

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_party_list_720")
	var app: Node = await h.fresh("government")
	var factions: Array = app.snapshot.get("factions", [])
	t.truth(factions.size() >= 2, "sanity: the assembly has parties (%d)" % factions.size())
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._close_all_desks()
		app._resize_layout()
		await h.frames(4)
		var strip: SeatStrip = app._seat_strip()
		var scroll: ScrollContainer = app.find_child("NationalPanel", true, false).find_child("Scroll", true, false)
		scroll.scroll_vertical = 0
		await h.frames(2)
		var line := float(strip._font_size + 7)
		var first_row_bottom := strip.global_position.y + strip.verdict_bottom() + line
		t.truth(first_row_bottom <= scroll.get_global_rect().end.y, "%d: the first party row is whole above the fold (%.0f <= %.0f)" % [size.y, first_row_bottom, scroll.get_global_rect().end.y])
		t.truth(strip.custom_minimum_size.y >= strip.verdict_bottom() + line * factions.size(), "%d: the strip holds every party row" % size.y)
		# A leader's face beside each
		# party at 1920x1080, none at 1280x720, where the 17-character budget needs the room.
		var wide: bool = size.y > 720
		t.equal(strip.show_faces, wide, "%d: faces show only in the tall window" % size.y)
		for i in strip._rows.size():
			var face := strip.face_rect(i)
			if wide:
				t.truth(strip.face_texture(i) != null and strip.row_rect(i).encloses(face) and face.end.x <= strip.name_x(), "%d row %d: a face inside its row, before the name" % [size.y, i])
			else:
				t.truth(face.size == Vector2.ZERO and strip.name_x() == float(SeatStrip.SEAT + 6), "%d row %d: no face, the name keeps its room" % [size.y, i])
		var name_w := strip.name_width("000")
		for row: Dictionary in strip._rows:
			var name := strip.shown_name(row, name_w)
			t.equal(strip._fit(name, name_w), name, "%d: %s reads whole (%s)" % [size.y, row["name"], name])
			if size.y == 720:
				t.truth(TextBudget.fits(name, TextBudget.PARTY_NAME), "720: %s is inside the %d-character budget" % [name, TextBudget.PARTY_NAME])
		var budget_name := "W".repeat(TextBudget.PARTY_NAME)
		t.equal(strip._fit(budget_name, name_w), budget_name, "%d: a %d-character name reads whole" % [size.y, TextBudget.PARTY_NAME])
		var conservatives: Array = strip._rows.filter(func(r: Dictionary) -> bool: return String(r["name"]) == "National Conservatives")
		if not conservatives.is_empty():
			# Ruled with the faces: beside a face at 1080 the name has 20 characters, so the
			# 22-character name takes its short form there too.
			var expect := "CONSERVATIVES"
			t.equal(strip.shown_name(conservatives[0], name_w), expect, "%d: the short name only where the full one would be cut" % size.y)
	h.finish()
	quit(t.finish())
