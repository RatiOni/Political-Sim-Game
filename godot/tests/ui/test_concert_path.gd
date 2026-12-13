extends SceneTree

## The Concert must be reachable from the UI. From a
## fresh start the blocs and the ISF sit above the countries in the dropdown, an
## orientation row opens its target, and the application and the agreement start.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _button(app: Node, terms: String) -> Button:
	return app.find_child("Option_bloc_%s" % terms, true, false)


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_concert_path")
	var app: Node = await h.fresh("government")
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(3)
	app._open_diplomacy()
	await h.frames(3)
	var game: Node = root.get_node("NativeGame")
	var state: GameState = game._state

	var choice: OptionButton = app.find_child("CountryChoice", true, false)
	var names: Array = []
	for i in choice.item_count:
		if choice.is_item_separator(i):
			break
		names.append(choice.get_item_text(i))
	var targets: Array = app.snapshot["initiatives"]["targets"]
	t.equal(names, targets.map(func(r: Dictionary) -> String: return str(r["name"]).to_upper()), "the blocs and the ISF sit above the countries, in the read model's order")
	t.equal(names.size(), 4, "four of them")
	t.truth(choice.get_item_count() > names.size() + 1 and not choice.is_item_separator(names.size() + 1), "and the countries follow")
	t.truth(str(choice.get_item_metadata(choice.selected)) not in ["isf", "concert", "meridian", "union"], "a fresh desk still opens on a country")

	# The orientation row opens the Concert with its next step ready.
	var row: Button = app.find_child("OpenTarget_concert", true, false)
	t.truth(row != null and not row.disabled, "the Concert's orientation row is clickable")
	(app.find_child("OpenTarget_concert", true, false) as Button).pressed.emit()
	await h.frames(2)
	t.equal(str(choice.get_item_metadata(choice.selected)), "concert", "clicking it selects the Concert")
	# A fresh Ardenia has applied already: the agreement is next, refused with its reason.
	t.truth(_button(app, "concert_application") == null, "an application already made is not offered again")
	var agree := _button(app, "concert_agreement")
	t.truth(agree != null and agree.disabled, "the agreement waits on its conditions")
	t.truth(agree.text.contains("of capacity") and agree.text.contains("month"), "it shows its price and its time (%s)" % agree.text)
	t.truth(String(agree.tooltip_text).contains("budget discipline") or String(agree.tooltip_text).contains("Apply"), "a refused step's hover gives the reason (%s)" % agree.tooltip_text)
	t.truth(_button(app, "meridian_partnership") == null, "the Meridian's steps stay under the Meridian")

	# Without the application, it is the step held ready and it starts.
	state.foreign.reached.erase("concert_application")
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	(app.find_child("OpenTarget_concert", true, false) as Button).pressed.emit()
	await h.frames(2)
	var apply := _button(app, "concert_application")
	t.truth(apply != null and not apply.disabled, "the application can be started")
	t.truth(apply.has_focus(), "and is the step held ready")
	apply.pressed.emit()
	await h.frames(2)
	t.truth(state.foreign.initiatives.any(func(r: Dictionary) -> bool: return String(r["terms"]) == "concert_application"), "pressing it starts the application")
	t.equal(str(choice.get_item_metadata(choice.selected)), "concert", "and the desk stays on the Concert")

	# Applied, with the conditions met, the agreement starts.
	state.foreign.initiatives.clear()
	state.foreign.reached["concert_application"] = state.turn
	state.foreign.western_qualifying_months = OrientationActions.QUALIFYING_MONTHS_FOR_AGREEMENT
	var law := Law.new()
	law.id = OrientationSim.BANK_ACT
	state.enacted_laws.append(law)
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(2)
	agree = _button(app, "concert_agreement")
	t.truth(agree != null and not agree.disabled, "with them met the agreement can be started")
	var hover: Array = agree.get_meta("effect_hover", ["", "", []])[2]
	t.truth(hover.any(func(r: Dictionary) -> bool: return String(r["text"]).begins_with("Takes")), "the hover says how long it takes")
	t.truth(hover.size() >= 3, "and what it does (%d rows)" % hover.size())
	agree.pressed.emit()
	await h.frames(2)
	t.truth(state.foreign.initiatives.any(func(r: Dictionary) -> bool: return String(r["terms"]) == "concert_agreement"), "and pressing it starts it")

	# The ISF row opens the Fund with its one option.
	(app.find_child("OpenTarget_isf", true, false) as Button).pressed.emit()
	await h.frames(2)
	t.equal(str(choice.get_item_metadata(choice.selected)), "isf", "the Fund's row opens the Fund")
	t.equal(app.find_child("InitiativeOptions", true, false).find_children("Option_*", "Button", true, false).size(), 1, "with its one option")
	h.finish()
	quit(t.finish())
