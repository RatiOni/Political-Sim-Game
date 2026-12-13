extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

const PAGE := {
	"masthead": "The Vashtera Courier", "dateline": "April 1993",
	"lead": {"key": "situation", "headline": "BANKS SHUT THEIR DOORS", "body": "Queues formed before dawn."},
	"headlines": ["MINISTER RESIGNS", "STRIKE AT THE WORKS", "HARVEST IN"],
	"briefs": ["The Senate sat late.", "Rain in Sela."],
}


func _initialize() -> void:
	_run.call_deferred()


func _texts(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		out += (label as Label).text + "\n"
	return out


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_front_page")
	var app: Node = await h.fresh()

	var button: Button = app.find_child("FrontPageButton", true, false)
	t.truth(button != null, "the dispatches column offers the front page")
	t.truth(button.disabled, "with no paper yet, it is unavailable")

	var page := FrontPage.open(app, PAGE)
	await h.frames(2)
	var text := _texts(page)
	t.truth(text.contains("THE VASHTERA COURIER") or text.to_upper().contains("THE VASHTERA COURIER"), "the nameplate prints the masthead")
	t.truth(text.contains("BANKS SHUT THEIR DOORS") and text.contains("Queues formed before dawn."), "the lead story and its paragraph")
	for headline in PAGE["headlines"]:
		t.truth(text.contains(headline), "secondary headline %s" % headline)
	t.truth(text.contains("Rain in Sela."), "the briefs")
	t.truth(page.find_children("*", "", true, false).any(func(n): return n is CharRule), "columns are ruled with characters")
	t.truth(app._clock_held(), "the clock holds while the paper is open")
	var cont: Button = page.find_child("ContinueButton", true, false)
	t.truth(cont != null, "it can be put down")
	cont.pressed.emit()
	await h.frames(2)
	t.truth(not Overlay.any_open(self), "continue closes it")

	var quoted := PAGE.duplicate(true)
	quoted["lead"]["quote"] = "Marisca chose this."
	quoted["lead"]["speaker"] = "Chairman Valen"
	quoted["lead"]["portrait"] = {"seed": "krasova:Chairman Valen", "gender": "m", "sphere": "krasova"}
	var paper := FrontPage.open(app, quoted)
	await h.frames(2)
	var printed := _texts(paper)
	t.truth(printed.contains("Marisca chose this.") and printed.contains("Chairman Valen"), "the lead carries the quote and its speaker")
	t.truth(paper.find_child("QuoteFace", true, false) != null, "with the speaker's face")
	(paper.find_child("ContinueButton", true, false) as Button).pressed.emit()
	await h.frames(2)
	var plain := FrontPage.open(app, PAGE)
	await h.frames(2)
	t.truth(plain.find_child("QuoteFace", true, false) == null, "a story with no speaker has no quote block")
	(plain.find_child("ContinueButton", true, false) as Button).pressed.emit()
	await h.frames(2)

	# Once a month has turned, the button opens the month's paper.
	app.apply_snapshot(app.snapshot.merged({"front_page": PAGE}, true))
	await h.frames(1)
	t.truth(not button.disabled, "with a paper, the button is live")
	button.pressed.emit()
	await h.frames(2)
	t.truth(get_nodes_in_group(Overlay.GROUP).size() == 1 and get_nodes_in_group(Overlay.GROUP)[0] is FrontPage, "and opens the front page")
	h.finish()
	quit(t.finish())
