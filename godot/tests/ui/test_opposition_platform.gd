extends SceneTree

## In opposition the desk opens on
## "Build your platform": the heading, what a pledge means, the three slots
## and the way to add one, all on screen at 1280x720 before the government
## bill (which often does not exist yet).

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _on_screen(c: Control) -> bool:
	if c == null or not c.is_visible_in_tree():
		return false
	var r := c.get_global_rect()
	var p := c.get_parent()
	while p != null:
		if p is ScrollContainer and not (p as Control).get_global_rect().grow(1.0).encloses(r):
			return false
		p = p.get_parent()
	return Rect2(Vector2.ZERO, Vector2(root.size)).encloses(r)


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_opposition_platform")
	var app: Node = await h.fresh("opposition")
	var game: Node = root.get_node("NativeGame")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(3)
		app.find_child("LegislationButton", true, false).pressed.emit()
		await h.frames(4)
		var panel: Control = app.find_child("OppositionPanel", true, false)
		var body: Node = panel.find_child("Body", true, false)
		var heading: Label = panel.find_child("PlatformHeading", true, false)
		t.equal(body.get_child(0), heading, "%d: the desk opens on the platform" % size.y)
		t.equal(heading.text, "Build your platform", "%d: headed Build your platform" % size.y)
		t.equal(heading.theme_type_variation, &"Headline", "%d: in the headline serif" % size.y)
		var note: Label = panel.find_child("PlatformNote", true, false)
		t.truth(note.theme_type_variation == &"Muted" and note.text.contains("three"), "%d: with a muted line on what a pledge is" % size.y)
		for name in ["PlatformHeading", "PlatformNote", "Pledge1", "Pledge2", "Pledge3", "PledgeChoice", "AddPledgeButton"]:
			t.truth(_on_screen(panel.find_child(name, true, false)), "%d: %s is on screen without scrolling" % [size.y, name])
		t.truth(panel.find_child("BillHeading", true, false).get_index() > panel.find_child("PledgeAdd", true, false).get_index(), "%d: the government bill comes after the platform" % size.y)
		app.find_child("CloseOppositionButton", true, false).pressed.emit()
		await h.frames(2)

	app.find_child("LegislationButton", true, false).pressed.emit()
	await h.frames(3)
	var panel: Control = app.find_child("OppositionPanel", true, false)
	var first: Label = panel.find_child("PledgeName1", true, false)
	t.truth(game.snapshot()["opposition"]["pledges"].is_empty(), "sanity: a new opposition has no pledges")
	t.equal(first.text, "No pledge yet", "an empty place says so")
	t.equal(first.theme_type_variation, &"Muted", "in muted text")
	var size_before: Vector2 = first.size
	var choice: OptionButton = panel.find_child("PledgeChoice", true, false)
	choice.select(0)
	choice.item_selected.emit(0)
	(panel.find_child("AddPledgeButton", true, false) as Button).pressed.emit()
	await h.frames(3)
	var pledge: Dictionary = game.snapshot()["opposition"]["pledges"][0]
	t.truth(first.text.begins_with(String(pledge["name"])), "a pledge fills the first place (%s)" % first.text)
	t.equal(first.theme_type_variation, &"", "in ordinary text")
	t.equal(first.size, size_before, "and the row keeps its size")
	t.equal((panel.find_child("PledgeName2", true, false) as Label).text, "No pledge yet", "the next place is still empty")
	h.finish()
	quit(t.finish())
