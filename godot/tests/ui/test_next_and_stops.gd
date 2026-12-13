extends SceneTree

## The Next button runs the clock to the next known beat and stops there; a
## major beat (`stop`) pauses a running clock; a minor situation does not,
## unless the every-situation setting is on. The header never changes size.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _agenda(app: Node, in_days: int) -> void:
	var snap: Dictionary = app.snapshot.duplicate(true)
	var today := int(snap["date"]["day_index"])
	snap["agenda"] = {"next": {"label": "Poll", "date_text": "15 Mar", "day_index": today + in_days},
		"upcoming": [{"label": "Poll", "date_text": "15 Mar"}, {"label": "Books close", "date_text": "1 Apr"}], "moves_taken": []}
	app.apply_snapshot(snap)


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_next_and_stops")
	var app: Node = await h.fresh()
	await h.frames(2)
	var button: Button = app.find_child("NextButton", true, false)
	t.truth(button != null and button.is_visible_in_tree(), "a Next button sits in the header")
	t.equal(bool(Settings.DEFAULTS["gameplay/pause_on_situation"]), false, "stopping for every situation is off by default")

	# Next runs to the next beat and stops paused there.
	_agenda(app, 3)
	await h.frames(1)
	# Wide it reads "Next · 15 Mar"; at 720 it is too narrow for that and reads "To 15 Mar".
	var saved_size: Vector2i = root.size
	for size in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		root.size = size
		app._resize_layout()
		await h.frames(2)
		var want := "To 15 Mar" if app._is_compact() else "Next · 15 Mar"
		t.equal(button.text, want, "%d: the button names what is next" % size.y)
		t.truth(not CellFit.elided(button), "%d: and its date is whole (%s)" % [size.y, CellFit.full_text(button)])
	root.size = saved_size
	app._resize_layout()
	await h.frames(2)
	t.truth(button.tooltip_text.contains("Next: Poll, 15 Mar") and button.tooltip_text.contains("1 Apr  Books close"), "its hover names the beat and lists the ones ahead")
	var target := int(app.snapshot["agenda"]["next"]["day_index"])
	app._paused = true
	app._on_next_pressed()
	t.truth(not app._paused, "Next starts the clock")
	for i in range(400):
		app._process(0.06)
		if app._paused:
			break
	t.truth(app._paused, "Next leaves the clock paused")
	t.equal(int(app.snapshot["date"]["day_index"]), target, "on the next beat's day")

	# Pressed again while running, Next stops.
	_agenda(app, 5)
	app._on_next_pressed()
	app._on_next_pressed()
	t.truth(app._paused and app._next_target == -1, "pressed again, Next stops the clock")

	# Something else paused the clock mid-run: one press of Next starts it again.
	_agenda(app, 5)
	app._paused = true
	app._on_next_pressed()
	app._paused = true
	app._on_next_pressed()
	t.truth(not app._paused and app._next_target >= 0, "after another stop, one press of Next runs again")

	# A stop result pauses a running clock; a minor situation and a quiet day do not.
	app._paused = false
	app._apply_day_result({"ok": true, "stop": true, "situation_arrived": false, "month_rolled": false})
	t.truth(app._paused, "a major beat stops the clock")
	app._paused = false
	app._apply_day_result({"ok": true, "stop": false, "situation_arrived": true, "month_rolled": false})
	t.truth(not app._paused, "a minor situation does not stop it by default")
	app._apply_day_result({"ok": true, "stop": false, "situation_arrived": false, "month_rolled": false})
	t.truth(not app._paused, "nor does a quiet day")
	var settings: Node = root.get_node("Settings")
	settings.set_value("gameplay/pause_on_situation", true)
	app._apply_day_result({"ok": true, "stop": false, "situation_arrived": true, "month_rolled": false})
	t.truth(app._paused, "with the every-situation setting on, any situation stops it")
	settings.set_value("gameplay/pause_on_situation", false)
	app._paused = true

	# The pips always show the chosen speed, running or not.
	app._set_speed(3)
	app._paused = true
	app._refresh_controls()
	var pip3: Button = app.find_child("Speed3", true, false)
	var pip1: Button = app.find_child("Speed1", true, false)
	t.truth(ButtonSkin.ink(pip3) == UiPalette.GOLD and ButtonSkin.ink(pip1) != UiPalette.GOLD, "a paused clock still shows speed 3 is chosen")
	t.truth(not pip3.button_pressed, "without lighting the pip as if running")

	# A clock held by something else says so, and the button still tracks the player's own pause.
	var clock: Node = app._clock
	clock.show_state("1 Mar 1993", false, 3, true, "Held: Cyrus is waiting")
	t.truth(clock._play.text.contains("Pause") and clock._date.text.contains("Held: Cyrus is waiting"), "a held clock names the hold and its button still pauses")
	clock.show_state("1 Mar 1993", false, 3, true)
	t.truth(not clock._date.text.contains("Held"), "and an unheld one does not")

	# A modal overlay hides the guide card; closing it brings the card back.
	var card: CanvasLayer = app._guide.card
	if card != null:
		var blocker := Control.new()
		blocker.add_to_group(Overlay.GROUP)
		app.add_child(blocker)
		card._process(0.0)
		t.truth(not card.visible, "an open overlay hides the guide card")
		blocker.queue_free()
		await h.frames(1)
		card._process(0.0)
		t.truth(card.visible, "and it returns when the overlay closes")
	else:
		t.truth(false, "the guide card is reachable for the overlay check")

	# The header does not change size whatever the label says.
	var header: Control = app.find_child("Header", true, false)
	var size_before: Vector2 = header.size
	button.text = "Next: Vote on the Agricultural Land Reform and Cooperatives Bill · 14 Mar"
	await h.frames(2)
	t.equal(header.size, size_before, "a long Next label does not resize the header")
	h.finish()
	quit(t.finish())
