class_name ButtonSkin
extends RefCounted

## Draws every remaining stock Button as a character-cell button, `[ LABEL ]`,
## the way CellButton does, without touching the scenes that build them. The
## button keeps its text, size and signals; only its painting changes. Its
## stock styleboxes become empty ones with the same content margins, so the
## size layout gave it does not move.

const STATES := ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]
const FONT_COLOURS := ["font_color", "font_hover_color", "font_pressed_color",
	"font_focus_color", "font_disabled_color", "font_hover_pressed_color"]
## Icons whose meaning moves into the label as a glyph prefix.
const ICON_GLYPHS := {"play": "▶", "pause": "❚❚"}


static func adopt(root: Node) -> void:
	for node in root.find_children("*", "Button", true, false):
		skin(node as Button)
	var tree := root.get_tree()
	if tree == null:
		return
	var later := func(node: Node) -> void:
		if node is Button and root.is_ancestor_of(node):
			skin(node as Button)
	tree.node_added.connect(later)
	root.tree_exiting.connect(func() -> void:
		if tree.node_added.is_connected(later):
			tree.node_added.disconnect(later), CONNECT_ONE_SHOT)


static func skippable(button: Button) -> bool:
	return (button is CellButton or button is OptionButton or button is MenuButton
		or button is CheckBox or button is CheckButton
		or button.has_meta("cell_skin") or button.has_meta("no_skin"))


static func skin(button: Button) -> void:
	if button == null or skippable(button):
		return
	button.set_meta("cell_skin", true)
	_reclaim(button)
	take_icon(button)
	button.draw.connect(_paint.bind(button))
	_watch_row(button.get_parent())
	for sig in [button.toggled, button.mouse_entered, button.mouse_exited,
			button.focus_entered, button.focus_exited]:
		sig.connect(func(_a = null) -> void: button.queue_redraw())
	button.queue_redraw()


## Bracket spacing is a per-row decision: if any skinned button in a
## container needs "[TEXT]" to fit, the whole row uses it. Decided when the
## container lays out, not per frame.
static func _watch_row(parent: Node) -> void:
	if not parent is Control or parent.has_meta("skin_row"):
		return
	parent.set_meta("skin_row", true)
	var decide := func() -> void: decide_row(parent)
	if parent is Container:
		(parent as Container).sort_children.connect(decide, CONNECT_DEFERRED)
	(parent as Control).resized.connect(decide, CONNECT_DEFERRED)
	decide.call_deferred()


static func decide_row(parent: Node) -> void:
	var row: Array[Button] = []
	var tight := false
	for child in parent.get_children():
		if child is Button and child.has_meta("cell_skin"):
			var button := child as Button
			row.append(button)
			if button.visible and not is_pip(button):
				var font := button.get_theme_font("font", "Label")
				var px := button.get_theme_font_size("font_size", "Label")
				var w := font.get_string_size(label_text(button), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
				tight = tight or w > _avail(button)
	for button in row:
		if button.get_meta("skin_tight", false) != tight:
			button.set_meta("skin_tight", tight)
			button.queue_redraw()


static func _avail(button: Button) -> float:
	return button.size.x - (16.0 if button.alignment == HORIZONTAL_ALIGNMENT_LEFT else 8.0)


## Buttons over the map art get a backing so they read against it.
static func over_art(button: Button) -> bool:
	var node: Node = button
	while node != null:
		if node is ArdeniaMap or node.has_meta("over_art"):
			return true
		node = node.get_parent()
	return false


## Empty styleboxes (same content margins) and transparent stock text. The
## app lights the open desk's nav entry by overriding its colours and normal
## stylebox, and later removes them; that lighting is read as meta "active"
## and the skin put back, so neither the stock text nor the underline returns.
static func _reclaim(button: Button) -> void:
	if button.has_theme_color_override("font_color"):
		var colour := button.get_theme_color("font_color")
		if colour != Color.TRANSPARENT:
			button.set_meta("skin_lit", colour == UiPalette.GOLD)
	else:
		button.set_meta("skin_lit", false)
	for state in STATES:
		var old := button.get_theme_stylebox(state)
		if old is StyleBoxEmpty and button.has_theme_stylebox_override(state):
			continue
		var box := StyleBoxEmpty.new()
		if old != null:
			for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				box.set_content_margin(side, old.get_margin(side))
		button.add_theme_stylebox_override(state, box)
	for key in FONT_COLOURS:
		if button.get_theme_color(key) != Color.TRANSPARENT:
			button.add_theme_color_override(key, Color.TRANSPARENT)


## Move an icon's meaning into the label. Called again before each frame, so
## an icon set later (the map's day/night toggle) is taken too.
static func take_icon(button: Button) -> void:
	if button.icon == null:
		return
	button.set_meta("skin_icon", button.icon)
	var path := button.icon.resource_path.get_file().to_lower()
	for key in ICON_GLYPHS:
		if key in path:
			button.set_meta("skin_glyph", ICON_GLYPHS[key])
	button.icon = null
	button.queue_redraw()


## Called before each frame for skinned buttons: repaint when state the
## signals do not announce (set_pressed_no_signal, text, disabled) changed.
static func tend(button: Button) -> void:
	take_icon(button)
	_reclaim(button)
	var sig := [button.button_pressed, button.disabled, button.get_meta("active", false),
		button.get_meta("skin_lit", false),
		button.text, button.get_meta("skin_glyph", ""), button.theme_type_variation,
		is_main(button)]
	if sig != button.get_meta("skin_sig", []):
		button.set_meta("skin_sig", sig)
		button.queue_redraw()


## A desk's main action: the one button drawn filled (so
## "[TABLE]" differs from "[WITHDRAW]" by more than colour). Among the enabled,
## visible PrimaryButtons inside the same panel it is the first in tree
## order, so a panel never shows two. Header and map buttons are never
## filled: they are not a desk.
static func is_main(button: Button) -> bool:
	if not _main_candidate(button) or over_art(button):
		return false
	# A subtree scan per primary button per frame (about 14 buttons); cache per panel if the idle bench shows it.
	var scope := main_scope(button)
	if scope == null:
		return false
	for node in scope.find_children("*", "Button", true, false):
		if _main_candidate(node as Button):
			return node == button
	return false


static func _main_candidate(button: Button) -> bool:
	return (button.theme_type_variation == &"PrimaryButton" and not button.disabled
		and button.is_visible_in_tree())


## The outermost panel a button sits in below a scene's own root (the app and
## the menu are panels too): a desk, a dashboard box, the menu plate. Null for
## a button in no such panel (the header).
static func main_scope(button: Button) -> Node:
	var scope: Node = null
	var node := button.get_parent()
	while node != null:
		if node is PanelContainer and node.get_parent() is Control:
			scope = node
		node = node.get_parent()
	return scope


## Where you are: the open desk's entry, the chosen speed.
static func is_here(button: Button) -> bool:
	var on: bool = button.button_pressed or button.get_meta("active", false) or button.get_meta("skin_lit", false)
	return on and not button.disabled and (is_pip(button) or button.theme_type_variation == &"NavButton")


## The mark for where you are: a tint and an underline, so it reads by shape as
## well as colour and never outshouts the one solid block, the main action.
static func paint_here(on: CanvasItem, size: Vector2, hue := UiPalette.GOLD) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, size), UiPalette.hue("PRIMARY") if hue == UiPalette.GOLD else UiPalette.WINDOW.lerp(hue, 0.25), true)
	on.draw_rect(Rect2(0.0, size.y - 3.0, size.x, 3.0), hue, true)


## A desk's menu entry wears its subject's colour, open or not.
static func subject_ink(button: Button, plain: Color) -> Color:
	return UiPalette.hue(String(button.get_meta("subject"))) if button.has_meta("subject") else plain


static func is_pip(button: Button) -> bool:
	return button.text.length() == 1 and button.text.is_valid_int()


static func ink(button: Button) -> Color:
	var on: bool = (button.button_pressed or button.get_meta("active", false)
		or button.get_meta("skin_lit", false))
	if button.disabled:
		return UiPalette.TEXT_DIM if over_art(button) else UiPalette.TEXT_FAINT
	if is_pip(button):
		return UiPalette.GOLD if on else UiPalette.TEXT_DIM
	var lit := button.is_hovered() or button.has_focus()
	match button.theme_type_variation:
		&"NavButton":
			return subject_ink(button, UiPalette.GOLD if on else UiPalette.TEXT)
		&"PrimaryButton":
			if is_main(button):
				return UiPalette.WINDOW  # dark ink on the amber block
			# A primary that is not its panel's main action is plain ink, amber only
			# while it wants the player (meta "wants": Play while the clock is stopped).
			if button.get_meta("wants", false):
				return UiPalette.WARN
			return UiPalette.GOLD if lit else UiPalette.TEXT
		&"DangerButton":
			return UiPalette.BAD if button.is_hovered() or button.is_pressed() else UiPalette.TEXT
		&"QuietButton":
			return UiPalette.GOLD if button.is_hovered() else UiPalette.TEXT_DIM
	return UiPalette.GOLD if lit else UiPalette.TEXT


## The one solid block on a desk, in amber: this is what it wants from you.
static func paint_main(button: Button) -> void:
	if is_main(button):
		button.draw_rect(Rect2(Vector2.ZERO, button.size), UiPalette.WARN.lightened(0.25) if button.is_hovered() else UiPalette.WARN, true)


## On the solid block the ring is dark and set inside the edge: a light one is lost on amber.
static func paint_ring(button: Button) -> void:
	if is_main(button):
		button.draw_rect(Rect2(Vector2(4, 4), button.size - Vector2(8, 8)), ring(button), false, 2.0)
	else:
		button.draw_rect(Rect2(Vector2.ZERO, button.size), ring(button), false, 1.0)


## The keyboard focus ring's colour.
static func ring(button: Button) -> Color:
	return UiPalette.WINDOW if is_main(button) else UiPalette.GOLD


static func inner_text(button: Button) -> String:
	var text := button.text
	var glyph := String(button.get_meta("skin_glyph", ""))
	if glyph != "" and not text.begins_with(glyph):
		text = glyph if text.is_empty() else "%s %s" % [glyph, text]
	return "−" if text == "-" else text


static func label_text(button: Button) -> String:
	var inner := inner_text(button)
	if is_pip(button) or button.has_meta("answer"):
		return inner
	# A single glyph (zoom, day/night) sits tight in its brackets.
	return ("[%s]" if inner.length() <= 2 else "[ %s ]") % inner


## Same fallback as CellButton.fitted_text: brackets kept, ending in "…]".
static func fitted_text(inner: String, font: Font, px: int, avail: float) -> String:
	while inner.length() > 0:
		inner = inner.substr(0, inner.length() - 1).strip_edges()
		var s := "[ %s…]" % inner
		if font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= avail:
			return s
	return "[…]"


## An answer to a decision (meta "answer", its size in pixels) is set in the
## headline face without brackets: its own framed card says it can be pressed.
static func face(button: Button) -> Font:
	return button.get_theme_font("font", &"Headline" if button.has_meta("answer") else &"Label")


static func face_px(button: Button) -> int:
	return int(button.get_meta("answer")) if button.has_meta("answer") else button.get_theme_font_size("font_size", "Label")


static func _paint(button: Button) -> void:
	var font := face(button)
	var px := face_px(button)
	var size := button.size
	if over_art(button):
		var back := UiPalette.WINDOW
		back.a = 0.85
		button.draw_rect(Rect2(Vector2.ZERO, size), back, true)
		button.draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), UiPalette.EDGE, false, 1.0)
	if is_here(button):
		paint_here(button, size, subject_ink(button, UiPalette.GOLD))
	paint_main(button)
	if button.has_focus():
		paint_ring(button)
	# A button with nothing to say (an unused row slot) draws nothing, not "[]".
	if inner_text(button).strip_edges().is_empty():
		return
	var s := label_text(button)
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var left := button.alignment == HORIZONTAL_ALIGNMENT_LEFT
	var avail := _avail(button)
	if not is_pip(button) and not button.has_meta("answer") and (w > avail or button.get_meta("skin_tight", false)):
		# Tight brackets before an ellipsis: the stock button was sized for the
		# bare word, and "[SAVE]" still says it whole.
		s = "[%s]" % inner_text(button)
		w = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if w > avail:
		s = fitted_text(inner_text(button), font, px, avail)
		w = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var x := 0.0 if button.has_meta("answer") else 12.0 if left else maxf(4.0, (size.x - w) * 0.5)
	var y := (size.y + font.get_ascent(px) - font.get_descent(px)) * 0.5
	draw_words(button, font, Vector2(x, y), s, size.x - x - 4.0, px, ink(button))


## A button's words: what it does in its ink, and what it costs, after the dash,
## dim behind it. Lit, disabled and filled buttons keep one ink throughout.
static func draw_words(on: CanvasItem, font: Font, at: Vector2, words: String, width: float, px: int, colour: Color) -> void:
	var cost := maxi(words.find(" — "), words.find("   · ")) if colour == UiPalette.TEXT else -1
	if cost <= 0:
		on.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, width, px, colour)
		return
	var step := font.get_string_size(words.left(cost), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	on.draw_string(font, at, words.left(cost), HORIZONTAL_ALIGNMENT_LEFT, width, px, colour)
	on.draw_string(font, at + Vector2(step, 0.0), words.substr(cost), HORIZONTAL_ALIGNMENT_LEFT, width - step, px, UiPalette.TEXT_DIM)
