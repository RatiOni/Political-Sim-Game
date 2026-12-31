extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _rects(app: Node) -> Array:
	var out: Array = []
	for n in ["Header", "NationalPanel", "MonthlyReport"]:
		out.append((app.find_child(n, true, false) as Control).get_global_rect())
	return out


## Every table has its headings, nothing is cut or past the desk's edge, and
## the game's own world map hangs beside them.
func _content(t, desk: WorldDesk, tag: String) -> void:
	for pair in [["PowerHeads", ["Power", "World share", "Since start", "Hold on Ardenia"]], ["LeaderHeads", ["Leader", "Country", "Stance", "Wants", "Trust in you"]], ["MoveHeads", ["Latest moves"]]]:
		var heads: Array = desk.find_child(pair[0], true, false).get_children()
		t.equal(heads.map(func(l: Label) -> String: return l.text), pair[1], "%s: %s" % [tag, pair[0]])
		t.truth(heads.all(func(l: Label) -> bool: return l.theme_type_variation == &"Muted"), "%s: in muted text" % tag)
	var edge := desk.get_global_rect()
	for l: Label in desk.find_children("*", "Label", true, false):
		if not l.is_visible_in_tree():
			continue
		t.truth(l.get_global_rect().end.x <= edge.end.x, "%s: '%s' is inside the desk" % [tag, l.text])
		if l.autowrap_mode == TextServer.AUTOWRAP_OFF:
			var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
			t.truth(w <= l.size.x + 0.5, "%s: '%s' reads whole (%.0f of %.0f)" % [tag, l.text, w, l.size.x])
	for pair in [["LeaderHeads", "LeaderRows"], ["PowerHeads", "SphereRows"]]:
		var row: Control = desk.find_child(pair[1], true, false).get_child(0)
		var last_head: Control = desk.find_child(pair[0], true, false).get_child(-1)
		var cells: Array = row.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.name != "Followers")
		t.equal((cells[-1] as Control).global_position.x, last_head.global_position.x, "%s: %s line up under their headings" % [tag, pair[1]])
	var map: WorldMap = desk.find_child("SphereMap", true, false)
	t.truth(map != null and map.is_visible_in_tree() and edge.encloses(map.get_global_rect()), "%s: the world map shows" % tag)
	t.truth(map != null and map.size.x >= 280.0 and map.size.y >= 110.0, "%s: at a size to read (%s)" % [tag, map.size if map != null else Vector2.ZERO])


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_world_desk")
	var app: Node = await h.fresh()
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(4)
	var header: Control = app.find_child("Header", true, false)
	t.truth(header.get_combined_minimum_size().x <= header.size.x, "the header still fits at 1920 (%.0f of %.0f)" % [header.get_combined_minimum_size().x, header.size.x])

	var desk: WorldDesk = app.find_child("WorldPanel", true, false)
	t.truth(not desk.visible, "the World page starts closed")
	t.truth(desk.find_child("SphereMap", true, false) == null, "and its map is not loaded until it is wanted")
	var before := _rects(app)
	await app._go_to_desk("world")
	await h.frames(4)
	t.truth(desk.visible, "the nav entry opens it")
	t.equal(app._open_desk_name(), "world", "and the app knows which desk is open")
	t.equal(_rects(app), before, "opening it moves nothing else")
	_content(t, desk, "1080")
	var line: Label = desk.find_child("PlayerLine", true, false)
	var map: WorldMap = desk.find_child("SphereMap", true, false)
	t.equal(map._spheres, app.snapshot["spheres"]["countries"], "the map is coloured by the same spheres")
	map.select_country("krasova")
	t.equal(line.text, "Krasova is a power of its own.", "a country picked on it says whose it is")
	map.select_country("valcourt")
	t.equal(line.text, "Valcourt is part of The Concert.", "a member of a bloc too")
	map.select_country("ardenia")
	t.truth(line.text.begins_with("Ardenia is contested"), "and Ardenia again")
	var followers: Array = desk.find_children("Followers", "Label", true, false)
	t.truth(followers.any(func(l: Label) -> bool: return l.is_visible_in_tree()), "each power's followers are printed")
	t.truth(followers.all(func(l: Label) -> bool: return l.is_visible_in_tree() == (l.text != "")), "and a power without any has no empty line")
	var tables: ScrollContainer = desk.find_child("WorldScroll", true, false)
	t.truth(tables.get_v_scroll_bar().max_value <= tables.size.y, "both tables show whole at 1080")

	var rows := desk.find_child("SphereRows", true, false)
	t.equal(rows.get_child_count(), SphereSim.POWERS.size(), "one row per power")
	var bar: WorldDesk.SphereBar = desk.find_child("SphereBar", true, false)
	t.equal(bar.segments.size(), SphereSim.POWERS.size() + 1, "the bar has every segment")
	var regional: WorldDesk.SphereBar = desk.find_child("RegionalBar", true, false)
	t.equal(regional.segments.size(), SphereSim.POWERS.size() + 1, "the regional bar has every segment")
	var bar_height := regional.get_combined_minimum_size().y
	var unseeded: Dictionary = app.snapshot["spheres"].duplicate(true)
	unseeded["regional_balance"] = []
	desk.refresh(unseeded)
	t.equal(regional.segments, [], "an unseeded region draws nothing")
	t.equal(regional.get_combined_minimum_size().y, bar_height, "and keeps its height")
	desk.refresh(app.snapshot["spheres"])
	t.truth(String((desk.find_child("PlayerLine", true, false) as Label).text).contains("contested"), "Ardenia's position is stated")

	var first := rows.get_child(0)
	var model: Dictionary = app.snapshot["spheres"].duplicate(true)
	desk.refresh(model)
	t.truth(rows.get_child(0) == first, "an unchanged day rebuilds nothing")
	model["powers"][0]["share"] = 0.99
	desk.refresh(model)
	t.truth(rows.get_child(0) != first, "a changed month does")

	await app._go_to_desk("world")
	await h.frames(2)
	t.truth(not desk.visible, "the same entry closes it")
	t.equal(_rects(app), before, "and closing it moves nothing either")

	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(4)
	t.truth(app.get_combined_minimum_size().x <= 1280.0, "the dashboard still fits 1280 wide")
	t.truth(app.get_combined_minimum_size().y <= 720.0, "and 720 high")
	await app._go_to_desk("world")
	await h.frames(4)
	t.truth(app.get_combined_minimum_size().y <= 720.0, "with the World page open too")
	t.truth(app.get_combined_minimum_size().x <= 1280.0, "and 1280 wide (%.0f)" % app.get_combined_minimum_size().x)
	_content(t, desk, "720")
	t.truth(desk.find_children("Followers", "Label", true, false).all(func(l: Label) -> bool: return not l.is_visible_in_tree()), "the followers leave the smaller desk")
	var first_power: Control = desk.find_child("SphereRows", true, false).get_child(0)
	t.truth(first_power.find_children("*", "Label", true, false).any(func(l: Label) -> bool: return l.name != "Followers" and l.tooltip_text.contains("Aligned: ")), "for the power's hover")
	# A move that asks for an answer has all three in view without scrolling.
	var options := [{"id": "praise", "label": "Praise"}, {"id": "criticise", "label": "Criticise"}, {"id": "quiet", "label": "Stay quiet"}]
	t.truth((desk.find_child("NoMoves", true, false) as Label).is_visible_in_tree(), "a quiet start says so")
	desk.refresh_people(app.snapshot["leaders"], [{"id": "m1", "date_text": "6 Mar", "text": "Krasova puts tariffs on Marisca. Chairman Valen: \"Marisca has been warned.\"", "options": options}])
	await h.frames(3)
	t.truth(not (desk.find_child("NoMoves", true, false) as Label).visible, "until there is a move")
	var view: Rect2 = (desk.find_child("MovesScroll", true, false) as Control).get_global_rect()
	var answers: Array = desk.find_child("MoveRows", true, false).find_children("*", "BaseButton", true, false)
	t.truth(answers.size() == 3 and answers.all(func(b: Control) -> bool: return view.encloses(b.get_global_rect())), "the newest move's answers are all in view at 720")

	var contested := {"status": "contested", "sphere": "concert", "rival": "krasova", "shares": []}
	var aligned := {"status": "aligned", "sphere": "krasova", "rival": "", "shares": []}
	t.truth(WorldDesk.player_line(contested).contains("contested"), "the line says contested when it is")
	t.truth(WorldDesk.player_line(aligned).contains("Krasova") and not WorldDesk.player_line(aligned).contains("contested"), "and names the power when aligned")
	h.finish()
	quit(t.finish())
