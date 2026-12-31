class_name Explain
extends Overlay

## F1: the focused control's hover, for a player who uses the keyboard
## (accessibility tier, 24 Dec). The same text and effect rows as the pointer's
## hover, in the overlay the codex uses; F1 again or Esc closes it. A control
## with nothing to say opens nothing.


static func toggle(host: Control) -> void:
	var open := host.get_tree().get_nodes_in_group(Overlay.GROUP)
	if not open.is_empty() and open[-1] is Explain:
		(open[-1] as Explain).close()
		return
	var spec := hover_of(host.get_viewport().gui_get_focus_owner())
	if spec.is_empty():
		return
	var panel := Explain.new()
	panel.set_title("Explain")
	var box := EffectTooltip.make(String(spec[0]), String(spec[1]), spec[2])
	for label in box.find_children("*", "Label", true, false):
		label.set_meta("keep_case", true)
	panel.body.add_child(box)
	host.add_child(panel)


## What the pointer would show over `control`, as [title, body, rows]; [] for
## nothing. Like the engine's tooltips, an empty control passes to its parent
## unless it stops the mouse.
static func hover_of(control: Control) -> Array:
	var node := control
	while node != null:
		var spec: Array = node.get_meta("effect_hover", [])
		if not spec.is_empty() and (str(spec[0]) != "" or str(spec[1]) != "" or not (spec[2] as Array).is_empty()):
			return spec
		var plain := node.get_tooltip(node.size * 0.5)
		if plain != "":
			return ["", plain, []]
		if node.mouse_filter == Control.MOUSE_FILTER_STOP:
			break
		node = node.get_parent() as Control
	return []
