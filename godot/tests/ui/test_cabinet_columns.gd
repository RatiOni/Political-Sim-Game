extends SceneTree

## The cabinet in fixed columns,
## Minister, Loyalty, Workload, Threat, under a muted header row. Columns line
## up row to row and do not move when a value changes.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _x_and_width(c: Control) -> Vector2:
	return Vector2(c.global_position.x, c.size.x)


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_cabinet_columns")
	var app: Node = await h.fresh("government")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(3)
		await app._go_to_desk("cabinet")
		await h.frames(4)
		var desk: CabinetDesk = app.find_child("CabinetPanel", true, false)
		var heads: Control = desk.find_child("ColumnHeads", true, false)
		t.equal(heads.get_children().map(func(c: Label) -> String: return c.text), ["Minister", "Loyalty", "Workload", "Threat"], "%d: a muted header names the columns" % size.y)
		t.truth(heads.get_children().all(func(c: Label) -> bool: return c.theme_type_variation == &"Muted"), "%d: in muted text" % size.y)
		var portfolios: Array = app.snapshot["cabinet"]["portfolios"]
		var rows: Array = desk.find_child("PortfolioRows", true, false).get_children()
		t.equal(rows.size(), portfolios.size(), "%d: one row per portfolio" % size.y)
		for i in rows.size():
			var row: Control = rows[i]
			var incumbent: Variant = portfolios[i].get("incumbent")
			var tag := "%d %s" % [size.y, portfolios[i]["portfolio"]]
			var button: Button = row.find_child("Row_*", false, false)
			t.truth(button != null and not CellFit.elided(button), "%s: the minister reads whole (%s)" % [tag, CellFit.full_text(button) if button else ""])
			if incumbent is Dictionary:
				t.truth(button.text.contains(String(incumbent["name"])), "%s: names the minister" % tag)
				t.equal((row.find_child("Loyalty", false, false) as Label).text, CabinetDesk._figure(incumbent.get("loyalty", 0.0)), "%s: loyalty out of 100" % tag)
				t.equal((row.find_child("Threat", false, false) as Label).text, CabinetDesk._threat_word(float(incumbent.get("threat", 0.0)), float(incumbent["threat_threshold"])), "%s: threat in a word" % tag)
			for column in ["Loyalty", "Workload", "Threat"]:
				var cell: Control = row.find_child(column, false, false)
				var head: Control = heads.find_child("Head_%s" % column, false, false)
				t.truth(_x_and_width(cell).is_equal_approx(_x_and_width(head)), "%s: %s lines up under its heading (%s vs %s)" % [tag, column, _x_and_width(cell), _x_and_width(head)])

		# A value changes; nothing moves.
		var before: Array = []
		for row in desk.find_child("PortfolioRows", true, false).get_children():
			for column in ["Loyalty", "Workload", "Threat"]:
				before.append(_x_and_width(row.find_child(column, false, false)))
		var changed: Dictionary = app.snapshot["cabinet"].duplicate(true)
		for p in changed["portfolios"]:
			if p.get("incumbent") is Dictionary:
				p["incumbent"]["loyalty"] = 1.0
				p["incumbent"]["threat"] = 0.9
		var heavy := {}
		for p in changed["portfolios"]:
			heavy[String(p["portfolio"])] = {"load": 1.4}
		desk.refresh(changed, app.snapshot.get("factions", []), app._is_compact(), heavy)
		await h.frames(3)
		var after: Array = []
		for row in desk.find_child("PortfolioRows", true, false).get_children():
			for column in ["Loyalty", "Workload", "Threat"]:
				after.append(_x_and_width(row.find_child(column, false, false)))
		t.equal(after, before, "%d: values change, columns stay put" % size.y)
		var first: Control = desk.find_child("PortfolioRows", true, false).get_child(0)
		t.equal((first.find_child("Threat", false, false) as Label).get_theme_color("font_color"), UiPalette.BAD, "%d: a high threat is in red" % size.y)
		await app._go_to_desk("cabinet")
		await h.frames(2)
	h.finish()
	quit(t.finish())
