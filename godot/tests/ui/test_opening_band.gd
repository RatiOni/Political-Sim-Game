extends SceneTree

## On the first day the bottom band
## shows the opening lines (catalogs/opening.json) in its own boxes,
## each band only while it has nothing real, and only in the first month.
## The report rows hold the opening lines whole at 1280x720 and 1920x1080.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const OPENING := {
	"report": {"changed": "A new government takes office.", "because": "The Reckoning left no party a majority.", "look_at_region": "vetrenka"},
	"wire": ["The Vetrenka ceasefire has held through the winter.", "Vasca's loyalists are still at large in the Anera highlands."],
	"world": ["Krasova backs the authorities beyond the Vetrenka line."]}


func _initialize() -> void:
	_run.call_deferred()


func _snap(turn: int, digest: Array = [], dispatches: Array = [], world: Array = []) -> Dictionary:
	return {"date": {"turn": turn}, "digest": digest, "dispatches": dispatches,
		"tiers": {"world": world.map(func(s: String) -> Dictionary: return {"title": s})},
		"regions": [{"id": "vetrenka", "name": "Vetrenka"}, {"id": "anera", "name": "Anera"}]}


func _whole(label: Control) -> bool:
	var font := label.get_theme_font("font")
	var text := String(label.get("text"))
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x <= label.size.x + 0.5


func _run() -> void:
	var t = T.new()
	var empty_lead := {"changed": "", "because": "", "region_id": "", "region_name": "", "rest": []}
	# The report: the opening fills it on the first day, never after.
	var first := OpeningBand.lead(empty_lead, _snap(0), OPENING)
	t.equal([first["changed"], first["because"], first["region_id"], first["region_name"]],
		[OPENING["report"]["changed"], OPENING["report"]["because"], "vetrenka", "Vetrenka"], "the first day's report rows are the opening")
	t.equal(OpeningBand.lead(empty_lead, _snap(1), OPENING), empty_lead, "a later month never shows the opening")
	var real := {"changed": "Growth rose.", "because": "Exports.", "region_id": "anera", "region_name": "Anera", "rest": []}
	t.equal(OpeningBand.lead(real, _snap(0, ["Growth rose because of exports."]), OPENING), real, "a real report wins on the first day too")
	t.equal(OpeningBand.lead(empty_lead, _snap(0), {}), empty_lead, "without the catalogue nothing is invented")
	# The wire and the WORLD strip, each on its own.
	t.equal(OpeningBand.wire(_snap(0), OPENING), OPENING["wire"], "the first day's wire is the opening dispatches")
	t.equal(OpeningBand.wire(_snap(0, [], ["Real news."]), OPENING), ["Real news."], "the first real dispatch replaces them")
	t.equal(OpeningBand.wire(_snap(2), OPENING), [], "and a quiet later month stays quiet")
	t.equal(OpeningBand.world(_snap(0), OPENING), OPENING["world"], "the first day's WORLD strip is the opening")
	t.equal(OpeningBand.world(_snap(0, [], [], ["Hanlin votes."]), OPENING), ["Hanlin votes."], "the first world item replaces it")
	t.equal(OpeningBand.world(_snap(3), OPENING), [], "a later quiet month keeps the strip quiet")
	var mixed := _snap(3)
	mixed["tiers"]["world"] = [{"title": "Public approval", "source": "touch"}, {"title": "Hanlin votes.", "source": "world"}]
	t.equal(OpeningBand.world_titles(mixed), ["Hanlin votes."], "a touch too small to touch you is not world news")
	mixed["tiers"]["world"] = [{"title": "Public approval", "source": "touch"}]
	t.equal(OpeningBand.world(mixed, OPENING), [], "and alone it leaves the strip quiet")

	# The opening's rows fit their boxes at both sizes.
	var h = AppHarness.new(self, "test_opening_band")
	var app: Node = await h.fresh("government")
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(3)
		var box: Node = app.find_child("MonthlyReport", true, false).find_child("Lead", true, false)
		var changed: Label = box.find_child("Changed").find_child("Value")
		var because: Label = box.find_child("Because").find_child("Value")
		var heights := [changed.size.y, because.size.y]
		changed.text = OPENING["report"]["changed"]
		because.text = OPENING["report"]["because"]
		await h.frames(2)
		t.truth(_whole(changed) and _whole(because), "%d: the opening's report rows read whole (%.0f px)" % [size.y, because.size.x])
		t.equal([changed.size.y, because.size.y], heights, "%d: and nothing changes size" % size.y)
	h.finish()
	quit(t.finish())
