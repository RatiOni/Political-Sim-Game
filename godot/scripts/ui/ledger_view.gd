class_name LedgerView
extends RefCounted

## Draws LedgerText's sections into the budget desk's LEDGER tab: a heading, then a grid
## whose columns line up under it, each cell carrying its row's hover. Number columns keep
## their width and text columns clip to an ellipsis, so a longer name or a figure of another
## size moves nothing. The tab scrolls; the desk does not change size.


static func fill(body: VBoxContainer, sections: Array) -> void:
	for child in body.get_children():
		body.remove_child(child)
		child.queue_free()
	for section: Dictionary in sections:
		var id := String(section["id"])
		var heading := Label.new()
		heading.name = "LedgerHead_%s" % id
		heading.theme_type_variation = &"Section"
		heading.text = String(section["title"])
		body.add_child(heading)
		var columns: Array = section["columns"]
		var grid := GridContainer.new()
		grid.name = "LedgerGrid_%s" % id
		grid.columns = columns.size()
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 2)
		body.add_child(grid)
		if columns.any(func(c: Dictionary) -> bool: return String(c["text"]) != ""):
			for i in columns.size():
				grid.add_child(_cell("Head_%d" % i, String(columns[i]["text"]), columns[i], String(columns[i]["hover"]), true))
		var rows: Array = section["rows"]
		for r in rows.size():
			var cells: Array = rows[r]["cells"]
			for i in cells.size():
				grid.add_child(_cell("Cell_%d_%d" % [r, i], String(cells[i]), columns[i], String(rows[r]["hover"]), false))
		var gap := Control.new()
		gap.name = "LedgerGap_%s" % id
		gap.custom_minimum_size = Vector2(0, 6)
		body.add_child(gap)


static func _cell(node_name: String, text: String, column: Dictionary, hover: String, muted: bool) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	if muted:
		label.theme_type_variation = &"Muted"
	var width := float(column["width"])
	if width > 0.0:
		label.custom_minimum_size.x = width
	else:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if String(column["align"]) == "right":
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.tooltip_text = hover
	label.mouse_filter = Control.MOUSE_FILTER_PASS if hover != "" else Control.MOUSE_FILTER_IGNORE
	return label
