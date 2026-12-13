class_name FocusRing
extends RefCounted

## Tab order inside one container (U21 focus order): its visible, enabled,
## focusable controls in tree order (top to bottom), with `last` moved to the
## end, so a desk's Close button is its last stop wherever it is drawn.


static func stops(container: Node, last: Control = null) -> Array[Control]:
	var out: Array[Control] = []
	for node in container.find_children("*", "Control", true, false):
		var c := node as Control
		if c != last and _takes_focus(c):
			out.append(c)
	if last != null and _takes_focus(last):
		out.append(last)
	return out


## Moves the focus one stop forward or back. Past either end it wraps when
## `wrap`, and otherwise returns null and leaves the focus where it was.
static func step(container: Node, forward: bool, wrap: bool, last: Control = null) -> Control:
	var ring := stops(container, last)
	if ring.is_empty():
		return null
	var at := ring.find(container.get_viewport().gui_get_focus_owner())
	var next := (0 if forward else ring.size() - 1) if at < 0 else at + (1 if forward else -1)
	if next < 0 or next >= ring.size():
		if not wrap:
			return null
		next = posmod(next, ring.size())
	ring[next].grab_focus()
	return ring[next]


## The first button inside `container` named Close…Button, or null.
static func close_button(container: Node) -> Control:
	for node in container.find_children("Close*Button", "BaseButton", true, false):
		return node as Control
	return null


static func _takes_focus(c: Control) -> bool:
	return c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() \
		and not (c is BaseButton and (c as BaseButton).disabled)
