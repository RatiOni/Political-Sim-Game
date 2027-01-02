class_name TerminalFrame
extends RefCounted

## Cuts a panel's title into its top frame line — `─ PROTOCOL ────` — the
## signature of the control-room look. A panel adopts the text of its first
## `Section` label, which is then hidden so the title is not printed twice.


## How much of a subject's colour its frame line and its ground take.
const FRAME_SHADE := 0.62
const GROUND_TINT := 0.045


static func adopt_all(root: Node) -> void:
	for node in root.find_children("*", "PanelContainer", true, false):
		var panel := node as PanelContainer
		if panel.theme_type_variation != &"" or panel.has_meta("framed"):
			continue
		# A panel may name itself (`metadata/frame_text`), else it adopts a
		# leading Section heading. Only a *leading* one: a Section further down
		# is a status line or sub-heading, not the panel's name.
		var heading := _leading_section(panel)
		if heading == null and not panel.has_meta("frame_text"):
			continue
		panel.set_meta("framed", true)
		if heading != null:
			# Hidden, so it is read when the panel draws rather than drawn
			# itself. Frame headings are static names, not live status.
			panel.set_meta("frame_label", heading)
			heading.visible = false
		panel.draw.connect(_draw_title.bind(panel))
		panel.queue_redraw()


## Follow first children down from the panel; the heading must be first.
static func _leading_section(panel: Node) -> Label:
	var node := panel
	while node != null:
		var next: Node = null
		for child in node.get_children():
			if child is Control:
				next = child
				break
		if next is Label:
			var label := next as Label
			return label if label.theme_type_variation == &"Section" else null
		if not next is Container:
			return null
		node = next
	return null


static func _draw_title(panel: PanelContainer) -> void:
	var heading: Label = panel.get_meta("frame_label") if panel.has_meta("frame_label") else null
	var text := String(panel.get_meta("frame_text", "")).to_upper()
	if heading != null:
		text = heading.text.to_upper()
	_draw_subject(panel)
	if text.is_empty():
		return
	var font := panel.get_theme_font("font", "Label")
	var size := panel.get_theme_font_size("font_size", "Label")
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := 14.0
	var role := UiPalette.subject_of(panel)
	var ink := UiPalette.TEXT_DIM
	if role == "":
		panel.draw_rect(Rect2(x - 6, -1, w + 12, 3), UiPalette.WINDOW, true)
	else:
		# A solid tab in the subject's colour over the frame line, its words in dark ink.
		panel.draw_rect(Rect2(x - 6, -font.get_ascent(size) * 0.5 - 2.0, w + 12, font.get_ascent(size) + 4.0), UiPalette.hue(role), true)
		ink = UiPalette.WINDOW
	panel.draw_string(font, Vector2(x, font.get_ascent(size) * 0.5 - 1), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size, ink)


## Gives `panel` a subject: its frame, its ground and the headings in it take
## that colour. Headings made later take it as they join the tree.
static func set_subject(panel: Control, role: String) -> void:
	panel.set_meta("subject", role)
	if panel is PanelContainer and not panel.has_meta("framed"):
		panel.draw.connect(_draw_subject.bind(panel))
	for label in panel.find_children("*", "Label", true, false):
		_capitalise_label(label as Label)
	panel.queue_redraw()


static func _draw_subject(panel: Control) -> void:
	var role := UiPalette.subject_of(panel)
	if role == "":
		return
	var hue := UiPalette.hue(role)
	panel.draw_rect(Rect2(Vector2.ZERO, panel.size), Color(hue, GROUND_TINT), true)
	panel.draw_rect(Rect2(Vector2(0.5, 0.5), panel.size - Vector2.ONE), UiPalette.WINDOW.lerp(hue, FRAME_SHADE), false, 1.0)


## Keeps every button in the cell skin, just before each frame is drawn: after
## all processing, so a restyle never reaches the screen.
static func skin_buttons(root: Node) -> void:
	ButtonSkin.adopt(root)
	var tend := func() -> void:
		for node in root.find_children("*", "BaseButton", true, false):
			if node.has_meta("cell_skin"):
				ButtonSkin.tend(node as Button)
	RenderingServer.frame_pre_draw.connect(tend)
	root.tree_exiting.connect(func() -> void: RenderingServer.frame_pre_draw.disconnect(tend), CONNECT_ONE_SHOT)


static func capitalise(root: Node) -> void:
	for node in root.find_children("*", "Label", true, false):
		_capitalise_label(node as Label)
	var tree := root.get_tree()
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)


static func _on_node_added(node: Node) -> void:
	if node is Label:
		_capitalise_label(node as Label)


## Capitals are for headings only (UI review of 31 Dec 2026):
## a one-line Title or Section label. Everything
## else keeps the case it is written in. Display-only (`Label.uppercase`), so
## the text the code and tests read stays as written; the tree hook reaches
## rows built at runtime.
static func _capitalise_label(label: Label) -> void:
	label.uppercase = UiPalette.is_heading(label)
	if label.theme_type_variation in [&"Title", &"Section"] and not label.has_theme_color_override("font_color"):
		var role := UiPalette.subject_of(label)
		if role != "":
			label.add_theme_color_override("font_color", UiPalette.hue(role))
