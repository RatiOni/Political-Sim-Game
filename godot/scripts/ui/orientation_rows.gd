class_name OrientationRows
extends RefCounted

## Diplomacy's ORIENTATION table: one row per power, in words, with the
## numbers and what each figure means on hover.

const FIGURES := [
	["dependence", "We depend", "Dependence", "The share of the country's debt and exports that runs through this power.", -1],
	["commitment", "Commitment", "Commitment", "How tightly agreements and treaties already tie Ardenia to this power.", 0],
	["leverage", "Leverage", "Leverage", "The pressure this power can really apply, which is the country's dependence on it, eased by good relations.", -1],
]


## `degree` turns a 0-1 share into the player's word for it.
static func fill(grid: GridContainer, powers: Array, degree: Callable, open: Callable = Callable()) -> void:
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	grid.columns = FIGURES.size() + 1
	grid.add_theme_constant_override("h_separation", 16)
	_cell(grid, "Power", true)
	for figure in FIGURES:
		_cell(grid, figure[1], true)
	for p in powers:
		_power_cell(grid, p, open)
		for figure in FIGURES:
			var share := float(p.get(figure[0], 0.0))
			var cell := _cell(grid, String(degree.call(share)), false)
			cell.name = "Power_%s_%s" % [str(p.get("id", "")), figure[0]]
			var tone: int = int(figure[4]) if share >= 0.3 else 0
			EffectTooltip.attach(cell, "%s: %s" % [str(p.get("name", "")), figure[2]], figure[3],
				[{"text": "%s %.0f%%" % [figure[2], share * 100.0], "tone": tone}])


static func _power_cell(grid: GridContainer, p: Dictionary, open: Callable) -> void:
	var id := str(p.get("id", ""))
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	if FlagView.has_flag(id):
		var flag := FlagView.new()
		flag.cell = 1.0
		flag.country_id = id
		row.add_child(flag)
	# A flat button: clicking the row opens that target on the desk below.
	var label := Button.new()
	label.name = "OpenTarget_%s" % id
	label.flat = true
	label.alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.text = id.to_upper()
	label.tooltip_text = "%s. Open it to see what you can start." % str(p.get("name", ""))
	label.disabled = not open.is_valid()
	if open.is_valid():
		label.pressed.connect(open.bind(id))
	row.add_child(label)
	grid.add_child(row)
	# A power's name is read whole, never "[ KRA…]".
	CellFit.fit(label)


static func _cell(grid: GridContainer, text: String, heading: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if heading:
		label.theme_type_variation = &"Muted"
	grid.add_child(label)
	return label
