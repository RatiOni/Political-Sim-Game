extends SceneTree

## Hovering a decision, act, law or background
## power shows its effects, good in green and bad in red.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _inks(panel: Control) -> Array:
	return panel.find_children("Effect*", "Label", true, false).map(func(l: Label) -> Color: return l.get_theme_color("font_color"))


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_effect_hover")
	var app: Node = await h.fresh()

	# The helper on any control.
	var button := Button.new()
	app.add_child(button)
	EffectTooltip.attach(button, "Act", "Why", [{"text": "Growth +0.5 pts", "tone": 1}, {"text": "Unemployment +1 pts", "tone": -1}])
	t.equal(button.tooltip_text, "", "with effects, the plain tooltip gives way to the coloured hover")
	button.mouse_entered.emit()
	var shown := EffectTooltip.shown()
	t.truth(shown != null, "pointing at it opens the hover")
	t.equal(_inks(shown), [UiPalette.GOOD, UiPalette.BAD], "good inks green, bad inks red")
	button.mouse_exited.emit()
	await h.frames(1)
	t.truth(EffectTooltip.shown() == null, "and leaving closes it")
	EffectTooltip.attach(button, "Act", "Why", [])
	t.equal(button.tooltip_text, "Act\nWhy", "without effects it keeps a plain tooltip")
	button.mouse_entered.emit()
	t.truth(EffectTooltip.shown() == null, "and opens no coloured hover")
	button.disabled = true
	EffectTooltip.attach(button, "Act", "Out of capital", [{"text": "Growth +0.5 pts", "tone": 1}])
	t.equal(button.tooltip_text, "Act\nOut of capital", "a disabled button keeps its reason as the plain tooltip")
	button.mouse_entered.emit()
	t.truth(EffectTooltip.shown() == null, "and opens no coloured hover")
	button.queue_free()

	# The real desks carry the engine's rows.
	await app._go_to_desk("legislation")
	await h.frames(3)
	var bill: Control = app.find_child("BillChoice", true, false)
	var spec: Array = bill.get_meta("effect_hover", [])
	t.truth(not spec.is_empty() and not (spec[2] as Array).is_empty(), "the chosen bill hovers its effects")
	var clauses := app.find_children("Clause_*", "", true, false)
	t.truth(clauses.any(func(c: Node) -> bool: return not (c.get_meta("effect_hover", ["", "", []])[2] as Array).is_empty()), "and its clauses hover theirs")

	var background: Dictionary = app.snapshot.get("background_action", {})
	if not background.is_empty() and not (background.get("effects_preview", []) as Array).is_empty():
		t.truth(not (app._background_button.get_meta("effect_hover", ["", "", []])[2] as Array).is_empty(), "the background card hovers its effects")

	h.finish()
	quit(t.finish())
