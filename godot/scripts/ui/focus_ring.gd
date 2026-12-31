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
	var focus := container.get_viewport().gui_get_focus_owner()
	var at := ring.find(focus)
	var next := 0 if forward else ring.size() - 1
	if at >= 0:
		next = at + (1 if forward else -1)
	elif focus != null and container.is_ancestor_of(focus):
		next = _past(ring, focus, forward, last)  # e.g. a button that has just disabled itself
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


## Where Tab goes from a control that is not a stop: the next stop after it in
## the tree, `last` counting as after everything, or the one before.
static func _past(ring: Array[Control], from: Control, forward: bool, last: Control) -> int:
	var i := 0
	while i < ring.size() and ring[i] != last and not ring[i].is_greater_than(from):
		i += 1
	return i if forward else i - 1


static func _takes_focus(c: Control) -> bool:
	return c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() \
		and not (c is BaseButton and (c as BaseButton).disabled)
