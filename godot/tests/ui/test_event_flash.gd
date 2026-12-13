extends SceneTree

## The election card's words stay sharp:
## only the dark card goes through the glyph converter, every word sits above
## it, and the wall of capitals clears once the headline is found.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var host := Control.new()
	root.add_child(host)
	var details: Array[String] = ["Party  40.0% first"]
	var card := EventFlash.show_on(host, "ELECTION", details)
	await process_frame
	var kids := card.get_children()
	var convert_at := kids.find(card._ascii)
	var reveal_at := kids.find(card.get_children().filter(func(n: Node) -> bool: return n is TitleReveal)[0])
	t.truth(convert_at >= 0, "the card still has its converter")
	t.truth(reveal_at > convert_at, "the headline is drawn above the converter")
	t.truth(kids.find(card._text) > convert_at, "the result is drawn above the converter")
	t.equal(kids[reveal_at].wall_rest, 0.0, "the wall of capitals clears on the card")
	t.equal(TitleReveal.new().wall_rest, 0.10, "the title screen keeps its faint wall")
	quit(t.finish())
