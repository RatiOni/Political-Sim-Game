class_name MovePreview
extends Overlay

## A THIS MONTH choice before it is taken: what it is, what it costs and what
## it does, then [ Do it ] or [ Not now ]. Nothing is spent until Do it.

signal confirmed(move_id: String)

const WIDTH := 520.0


static func open(host: Node, move: Dictionary) -> MovePreview:
	var panel := MovePreview.new()
	panel.name = "MovePreview"
	panel.set_title(String(move.get("label", "This month")))
	panel._build(move)
	host.add_child(panel)
	(panel.find_child("DoIt", true, false) as Control).grab_focus.call_deferred()
	return panel


func _build(move: Dictionary) -> void:
	var id := String(move.get("id", ""))
	var cost := CostLabel.text(move)
	# What it is and what it does, coloured like the hovers: good green, bad red.
	# The frame already carries the name; the body says what it does.
	var what := EffectTooltip.make("", String(move.get("body", "")),
		move.get("effect_lines", move.get("effects_preview", [])))
	what.name = "MoveWhat"
	what.custom_minimum_size.x = WIDTH
	body.add_child(what)
	var price := Label.new()
	price.name = "MoveCost"
	price.text = "Costs %s." % cost if cost != "" else "Costs nothing."
	body.add_child(price)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 12)
	var later := CellButton.new()
	later.name = "NotNow"
	later.text = "Not now"
	later.custom_minimum_size = Vector2(140, 32)
	later.pressed.connect(close)
	row.add_child(later)
	var go := CellButton.new()
	go.name = "DoIt"
	go.text = "Do it — %s" % cost if cost != "" else "Do it"
	go.custom_minimum_size = Vector2(200, 32)
	go.pressed.connect(func() -> void:
		confirmed.emit(id)
		close())
	row.add_child(go)
	body.add_child(row)
	CellFit.fit_row.call_deferred(row)
