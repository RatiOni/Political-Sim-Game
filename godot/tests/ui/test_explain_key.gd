extends SceneTree

## Accessibility (24 Dec): F1 shows the focused control's hover, as written, on
## the dashboard, the Budget desk and over an overlay; F1 again closes it. A
## focused control with nothing to say opens nothing, and nothing changes size.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

var h
var app: Node


func _initialize() -> void:
	_run.call_deferred()


func _press_f1() -> void:
	await _press(KEY_F1)


func _press(code: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = code
	down.physical_keycode = code
	down.pressed = true
	root.push_input(down)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up)
	await h.frames(2)


func _explain() -> Explain:
	var open := get_nodes_in_group(Overlay.GROUP)
	return open[-1] if not open.is_empty() and open[-1] is Explain else null


func _words(overlay: Explain) -> String:
	var text: Array = overlay.body.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	return "\n".join(PackedStringArray(text))


## The lines the pointer would show over `control`, read from its own hover.
func _lines(control: Control) -> Array:
	var spec: Array = control.get_meta("effect_hover", [])
	if not spec.is_empty() and not (spec[2] as Array).is_empty():
		return [spec[0], spec[1]] + (spec[2] as Array).map(func(row: Dictionary) -> String: return EffectTooltip.line_text(row))
	return control.tooltip_text.split("\n")


func _focusable(scope: Node) -> Array:
	return scope.find_children("*", "Control", true, false).filter(
		func(c: Control) -> bool: return c.focus_mode != Control.FOCUS_NONE and c.is_visible_in_tree())


## Every focusable control under `scope` that has a hover, one by one; returns how many.
func _check_hovers(t, scope: Node, where: String) -> int:
	var seen := 0
	for control: Control in _focusable(scope):
		var lines := _lines(control).filter(func(s: String) -> bool: return s.strip_edges() != "")
		if lines.is_empty():
			continue
		control.grab_focus()
		await h.frames(1)
		var size := control.size
		await _press_f1()
		var overlay := _explain()
		t.truth(overlay != null, "%s: F1 explains %s" % [where, control.name])
		if overlay != null:
			var words := _words(overlay)
			t.truth(lines.all(func(s: String) -> bool: return words.contains(s)), "%s: in %s's own words" % [where, control.name])
			await _press_f1()
			await h.frames(10)
			t.truth(_explain() == null, "%s: F1 again closes it" % where)
		t.equal(control.size, size, "%s: %s keeps its size" % [where, control.name])
		seen += 1
	return seen


func _run() -> void:
	var t = T.new()
	h = AppHarness.new(self, "test_explain_key")
	root.size = Vector2i(1280, 720)
	app = await h.fresh("government")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)

	var dashboard := await _check_hovers(t, app, "dashboard")
	t.truth(dashboard >= 3, "the dashboard has hovers to read (%d)" % dashboard)

	# A focused control with no hover opens nothing.
	var quiet: Array = _focusable(app).filter(func(c: Control) -> bool: return Explain.hover_of(c).is_empty() and c.tooltip_text == "" and not c.has_meta("effect_hover"))
	t.truth(not quiet.is_empty(), "sanity: there is a control without a hover")
	if not quiet.is_empty():
		(quiet[0] as Control).grab_focus()
		await h.frames(1)
		await _press_f1()
		t.truth(_explain() == null and not Overlay.any_open(self), "F1 on %s opens nothing" % (quiet[0] as Control).name)

	await app._go_to_desk("budget")
	await h.frames(4)
	var desk: Control = app.find_child("BudgetPanel", true, false)
	var budget := await _check_hovers(t, desk, "budget")
	t.truth(budget >= 1, "the Budget desk has hovers to read (%d)" % budget)
	await app._go_to_desk("budget")
	await h.frames(4)

	# Over another overlay: the explanation closes, the overlay stays.
	var options := OptionsPanel.open(app)
	await h.frames(3)
	var saves: Control = options.find_child("SavesFolderButton", true, false)
	saves.grab_focus()
	await h.frames(1)
	await _press_f1()
	t.truth(_explain() != null and _words(_explain()).contains(saves.tooltip_text), "F1 reads a button in Options")
	await _press_f1()
	await h.frames(10)
	t.truth(_explain() == null and is_instance_valid(options) and options.is_in_group(Overlay.GROUP), "and closing it leaves Options open")
	options.close()
	await h.frames(10)

	# Enter never fires a button left focused behind an overlay; with none open it does.
	var probe := Button.new()
	probe.tooltip_text = "probe"
	var fired: Array = []
	probe.pressed.connect(func() -> void: fired.append(true))
	app.add_child(probe)
	probe.grab_focus()
	await h.frames(1)
	await _press_f1()
	await _press(KEY_ENTER)
	t.truth(_explain() != null and fired.is_empty(), "Enter over the explanation leaves the button behind alone")
	await _press_f1()
	await h.frames(10)
	await _press(KEY_ENTER)
	t.equal(fired.size(), 1, "and with nothing open Enter fires it")
	probe.queue_free()
	h.finish()
	quit(t.finish())
