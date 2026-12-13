extends SceneTree

## A tabled bill waits 7-14 days for its vote.
## The wait must not read as a failure: no refusal, no failure sound.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_vote_wait")
	var app: Node = await h.fresh()
	var game: Node = root.get_node("NativeGame")
	game._state.player.political_capital = 90.0
	app.apply_snapshot(game.snapshot())
	app._open_legislation()
	await h.frames(3)
	var panel: Control = app.find_child("LegislationPanel", true, false)
	var vote: Button = panel.find_child("VoteBillButton", true, false)
	t.equal(vote.text, "Call vote", "with nothing tabled the button keeps its name")

	(panel.find_child("ProposeBillButton", true, false) as Button).pressed.emit()
	await h.frames(3)
	var model: Dictionary = game.snapshot()["legislation"]
	t.truth(model["pending"] is Dictionary, "the bill is tabled")
	var date := String(model["pending"].get("vote_date_text", ""))
	t.truth(date != "", "the snapshot dates the vote")
	t.equal(vote.text, "VOTE ON %s" % date.to_upper(), "the button names the day")
	t.truth(vote.disabled, "and cannot be pressed during the wait")
	var status: Label = panel.find_child("LegislationStatus", true, false)
	vote.pressed.emit()
	await h.frames(2)
	t.truth(not status.text.contains("refused"), "nothing reads as a refusal (%s)" % status.text)
	var projection := String((panel.find_child("BillProjection", true, false) as Label).text)
	var preview: Dictionary = model["pending_preview"]
	t.truth(projection.contains("%s for" % preview["votes_for"]), "the expected count shows (%s)" % projection)

	game.withdraw_law() if game.has_method("withdraw_law") else app._withdraw_bill()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	t.equal(vote.text, "Call vote", "and the name returns once the bill is gone")

	# Item 2: both pairs of keys step the clock, and stop at the ends.
	app._set_speed(3)
	for pair in [[KEY_KP_ADD, 4], [KEY_KP_SUBTRACT, 3], [KEY_EQUAL, 4], [KEY_MINUS, 3]]:
		var key := InputEventKey.new()
		key.keycode = pair[0]
		key.pressed = true
		app._unhandled_key_input(key)
		t.equal(app._speed, pair[1], "key %d sets speed %d" % pair)
	for i in 8:
		app._step_speed(1)
	t.equal(app._speed, 5, "speed stops at the top")

	h.finish()
	quit(t.finish())
