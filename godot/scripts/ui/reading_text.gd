class_name ReadingText
extends RefCounted

## Prose the player reads — the monthly report, situations, the codex, the
## paper — follows the "Reading text" setting. Only prose: controls and
## fixed-size dashboard rows keep their size, so a larger reading size never
## moves the layout.

const GROUP := &"reading_text"


## Registers `label` as prose; it is sized once it is in the tree, where its
## theme (and so its base size) is known. Prose is set in the serif (visual
## polish item 4: the "Prose" style the welcome panel uses) unless the label
## has a style of its own; a list of figures passes `serif = false` and keeps
## the monospace, as figures, labels and controls do.
static func mark(label: Label, serif: bool = true) -> Label:
	label.add_to_group(GROUP)
	if serif and label.theme_type_variation == &"":
		label.theme_type_variation = &"Prose"
	if label.is_inside_tree():
		_size(label, _scale(label.get_tree()))
	else:
		label.tree_entered.connect(func() -> void: _size(label, _scale(label.get_tree())), CONNECT_ONE_SHOT)
	return label


static func apply_all(tree: SceneTree) -> void:
	var scale := _scale(tree)
	for node in tree.get_nodes_in_group(GROUP):
		if node.is_inside_tree():
			_size(node as Label, scale)


## `label` has taken another style, or wants `px` of its own as its base size
## (a desk sets its question larger when there is room): the setting scales that.
static func rebase(label: Label, px: int = 0) -> void:
	label.remove_theme_font_size_override("font_size")
	label.set_meta("reading_base", px if px > 0 else label.get_theme_font_size("font_size"))
	label.set_meta("reading_own", px > 0)
	if label.is_inside_tree():
		_size(label, _scale(label.get_tree()))


static func _scale(tree: SceneTree) -> float:
	var settings := tree.root.get_node_or_null("Settings")
	return float(settings.get_value("display/text_size")) if settings != null else 1.0


static func _size(label: Label, scale: float) -> void:
	if not label.has_meta("reading_base"):
		label.remove_theme_font_size_override("font_size")
		label.set_meta("reading_base", label.get_theme_font_size("font_size"))
	# At 100% the style decides, unless the label has a size of its own.
	if is_equal_approx(scale, 1.0) and not label.get_meta("reading_own", false):
		label.remove_theme_font_size_override("font_size")
	else:
		label.add_theme_font_size_override("font_size", roundi(int(label.get_meta("reading_base")) * scale))
