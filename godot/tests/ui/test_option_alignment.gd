extends SceneTree

## U7 (18 Nov review): option buttons filled their row but centred their words,
## so options of different lengths started at different places, over trade-off
## lines that start at the left edge. Every option button on the Situation and
## Diplomacy desks starts its words at the left, as the cabinet rows do.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, "test_option_alignment")
	var app: Node = await h.fresh("government")
	var game: Node = root.get_node("NativeGame")
	var notes: Array[String] = []
	EventsSim._arrive(game._state, EventsSim.event_by_id("border_incident"), "", notes)
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	app._selected_event_id = "border_incident"
	app._situation_open = true
	app._refresh_situation()
	app._resize_layout()
	await h.frames(4)
	var situation: Array = app.find_child("SituationPanel", true, false).find_children("OptionButton", "Button", true, false)
	t.truth(situation.size() >= 2, "sanity: the situation has options (%d)" % situation.size())
	t.truth(situation.all(func(b: Button) -> bool: return b.alignment == HORIZONTAL_ALIGNMENT_LEFT), "situation options start at the left")

	app._close_all_desks()
	app._open_diplomacy()
	await h.frames(4)
	var section: Node = app.find_child("DiplomacyPanel", true, false).find_children("*", "InitiativesSection", true, false)[0]
	var buttons: Array = section.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.size_flags_horizontal == Control.SIZE_EXPAND_FILL and b.custom_minimum_size.y == 44.0)
	t.truth(buttons.size() >= 2, "sanity: diplomacy has option buttons (%d)" % buttons.size())
	t.truth(buttons.all(func(b: Button) -> bool: return b.alignment == HORIZONTAL_ALIGNMENT_LEFT), "diplomacy options start at the left")
	h.finish()
	quit(t.finish())
