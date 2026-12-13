class_name CabinetDesk
extends PanelContainer

## The governing cabinet: one fixed-height row per portfolio, then the
## selected portfolio's incumbent, the shortlist action and up to three
## candidate cards. The desk only shows and asks; the app runs the calls
## (`shortlist_requested`, `appoint_requested`) and feeds the result back
## through `refresh`.

signal shortlist_requested(portfolio: String)
signal appoint_requested(portfolio: String, candidate_id: String)
signal close_requested

const ROW_HEIGHT := 28.0
## Matches the desk rail's ministry alert.
const OVERLOAD := 0.9
const PORTRAIT_SCRIPT := "res://scripts/ui/ascii/dossier_portrait.gd"
const INCUMBENT_PORTRAIT := Vector2(96, 96)
const INCUMBENT_PORTRAIT_COMPACT := Vector2(64, 64)
const CANDIDATE_PORTRAIT := Vector2(48, 48)
## A wrapping label made during a refresh starts 1 px wide and asks for a
## column of one letter per line for a frame, which grew the whole app
## (U6 text-size test); a floor on its width bounds that height.
const WRAP_MIN_WIDTH := {"dossier": 480.0, "candidate": 160.0}
## Fixed columns that line up row to
## row and never change width with a value. [heading, width; 0 = the rest].
const COLUMNS := [["Minister", 0.0], ["Loyalty", 80.0], ["Workload", 152.0], ["Threat", 80.0]]
const COLUMN_GAP := 20

var selected := ""
var _model: Dictionary = {}
var _compact := false
var _party_colours: Dictionary = {}
var _loads: Dictionary = {}
var _rows := VBoxContainer.new()
var _incumbent := VBoxContainer.new()
var _draw := CellButton.new()
var _status := Label.new()
var _candidates := HBoxContainer.new()


func _init() -> void:
	name = "CabinetPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var content := VBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override("separation", 4)
	add_child(content)
	var header := HBoxContainer.new()
	header.name = "Header"
	var heading := Label.new()
	heading.text = "The cabinet"
	heading.theme_type_variation = &"Title"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	var close := CellButton.new()
	close.name = "CloseCabinetButton"
	close.text = "Close"
	close.custom_minimum_size = Vector2(112, 28)
	close.pressed.connect(func() -> void: close_requested.emit())
	header.add_child(close)
	content.add_child(header)
	content.add_child(_column_heads())
	_rows.name = "PortfolioRows"
	content.add_child(_rows)
	content.add_child(HSeparator.new())
	_incumbent.name = "Incumbent"
	content.add_child(_incumbent)
	_draw.name = "DrawShortlistButton"
	_draw.custom_minimum_size = Vector2(260, 32)
	_draw.pressed.connect(func() -> void: shortlist_requested.emit(selected))
	content.add_child(_draw)
	_status.name = "CabinetStatus"
	_status.theme_type_variation = &"Muted"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_status)
	_candidates.name = "Candidates"
	_candidates.add_theme_constant_override("separation", 8)
	content.add_child(_candidates)


## `factions` colours each portrait by the minister's own party; `compact`
## (1280x720) shrinks the incumbent's portrait and drops the candidates'.
func refresh(cabinet: Dictionary, factions: Array = [], compact: bool = false, loads: Dictionary = {}) -> void:
	_model = cabinet
	_loads = loads
	_compact = compact
	var hexes: Array = factions.map(func(f): return String(f.get("color", "")))
	var colours: Array = UiPalette.party_colors(hexes)
	_party_colours.clear()
	for i in factions.size():
		_party_colours[String(factions[i].get("id", ""))] = colours[i]
	var portfolios: Array = cabinet.get("portfolios", [])
	if selected == "" and not portfolios.is_empty():
		selected = String(portfolios[0]["portfolio"])
	_clear(_rows)
	for row in portfolios:
		_rows.add_child(_portfolio_row(row))
	_show_selected()


func select(portfolio: String) -> void:
	selected = portfolio
	refresh(_model)


func set_status(message: String) -> void:
	_status.text = message


func _selected_row() -> Dictionary:
	for row in _model.get("portfolios", []):
		if String(row["portfolio"]) == selected:
			return row
	return {}


## The muted header row, in the same widths as the rows below.
func _column_heads() -> Control:
	var line := HBoxContainer.new()
	line.name = "ColumnHeads"
	line.add_theme_constant_override("separation", COLUMN_GAP)
	for column in COLUMNS:
		var head := Label.new()
		head.name = "Head_%s" % column[0]
		head.text = column[0]
		head.theme_type_variation = &"Muted"
		if float(column[1]) > 0.0:
			head.custom_minimum_size.x = float(column[1])
		else:
			head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(head)
	return line


## One line per portfolio, in columns: the minister (a button that selects
## the post), loyalty out of 100, the ministry's load (bounded, so a bar and a
## figure) and how much of a threat the minister is to you.
func _portfolio_row(row: Dictionary) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", COLUMN_GAP)
	var portfolio := String(row["portfolio"])
	var incumbent: Variant = row.get("incumbent")
	line.add_child(_portfolio_button(row))
	var loyalty := _cell("Loyalty", COLUMNS[1][1])
	loyalty.text = _figure(incumbent.get("loyalty", 0.0)) if incumbent is Dictionary else "-"
	if incumbent is Dictionary:
		CauseList.attach_row(loyalty, "Loyalty", incumbent)  # L1: why it stands there
	line.add_child(loyalty)
	var work := HBoxContainer.new()
	work.name = "Workload"
	work.custom_minimum_size = Vector2(COLUMNS[2][1], ROW_HEIGHT)
	work.add_theme_constant_override("separation", 8)
	line.add_child(work)
	var load: Variant = _loads.get(portfolio)
	if load is Dictionary:
		var share := float(load.get("load", 0.0))
		var bar := CellSlider.new()
		bar.name = "LoadBar"
		bar.min_value = 0.0
		bar.max_value = 1.0
		bar.step = 0.01
		bar.set_value_no_signal(clampf(share, 0.0, 1.0))
		bar.editable = false
		bar.focus_mode = Control.FOCUS_NONE
		if "show_readout" in bar:
			bar.set("show_readout", false)
		bar.custom_minimum_size = Vector2(96, ROW_HEIGHT)
		bar.tooltip_text = "%s carries %.0f%% of what it can deliver." % [PortfolioName.of(portfolio), share * 100.0]
		work.add_child(bar)
		var figure := Label.new()
		figure.name = "LoadFigure"
		figure.custom_minimum_size.x = 48
		figure.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		figure.text = "%.0f%%" % (share * 100.0)
		if share > OVERLOAD:
			figure.add_theme_color_override("font_color", UiPalette.BAD if share > 1.0 else UiPalette.WARN)
		work.add_child(figure)
	var threat := _cell("Threat", COLUMNS[3][1])
	if incumbent is Dictionary:
		var level := float(incumbent.get("threat", 0.0))
		threat.text = _threat_word(level)
		if level > 0.5:
			threat.add_theme_color_override("font_color", UiPalette.BAD)
		elif level > 0.3:
			threat.add_theme_color_override("font_color", UiPalette.GOLD)
	else:
		threat.text = "-"
	line.add_child(threat)
	return line


func _cell(cell_name: String, width: float) -> Label:
	var cell := Label.new()
	cell.name = cell_name
	cell.custom_minimum_size = Vector2(width, ROW_HEIGHT)
	cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.clip_text = true
	return cell


func _portfolio_button(row: Dictionary) -> Button:
	var portfolio := String(row["portfolio"])
	var button := CellButton.new()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.name = "Row_%s" % portfolio
	button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var incumbent: Variant = row.get("incumbent")
	var who := String(incumbent["name"]) if incumbent is Dictionary else "vacant"
	button.text = "%s · %s" % [PortfolioName.of(portfolio), who]
	if incumbent is Dictionary:
		button.tooltip_text = "%s, %s. Competence %s, loyalty %s out of 100; threat %s." % [incumbent["name"], String(incumbent.get("trait", "")),
			_figure(incumbent.get("effective_competence", incumbent.get("competence", 0.0))),
			_figure(incumbent.get("loyalty", 0.0)), _threat_word(float(incumbent.get("threat", 0.0)))]
	else:
		button.tooltip_text = "%s is vacant." % PortfolioName.of(portfolio)
	button.set_meta("active", portfolio == selected)
	button.pressed.connect(select.bind(portfolio))
	return button


func _show_selected() -> void:
	var row := _selected_row()
	_clear(_incumbent)
	_clear(_candidates)
	if row.is_empty():
		return
	var incumbent: Variant = row.get("incumbent")
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	if incumbent is Dictionary:
		var portrait := _portrait(incumbent, INCUMBENT_PORTRAIT_COMPACT if _compact else INCUMBENT_PORTRAIT, String(row["portfolio"]))
		if portrait != null:
			line.add_child(portrait)
	var dossier := Label.new()
	dossier.name = "IncumbentDossier"
	dossier.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dossier.custom_minimum_size.x = WRAP_MIN_WIDTH["dossier"]
	dossier.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# The incumbent has the full width, so two lines; candidates share it.
	dossier.text = _stamp(incumbent, String(row["portfolio"])) + "\n" + _dossier(incumbent).replace("\n", " · ").replace(" · Competence", "\nCompetence") if incumbent is Dictionary else "%s has no minister." % PortfolioName.of(row["portfolio"])
	if incumbent is Dictionary:
		CauseList.attach_row(dossier, "Loyalty", incumbent)  # L1: the same list, from the dossier
	line.add_child(dossier)
	_incumbent.add_child(line)
	# Once the three currencies land the row prices itself in ministry load.
	_draw.text = CostLabel.with("Draw shortlist", row if row.has("currency") else {"cost": float(row.get("shortlist_cost", 15))})
	_draw.disabled = not bool(row.get("issue_eligible", false))
	_status.text = String(row.get("issue_reason", ""))
	for candidate in row.get("candidates", []):
		_candidates.add_child(_candidate_card(candidate, row))


func _candidate_card(candidate: Dictionary, row: Dictionary) -> Control:
	var card := VBoxContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not _compact:
		var portrait := _portrait(candidate, CANDIDATE_PORTRAIT, String(row["portfolio"]))
		if portrait != null:
			card.add_child(portrait)
	var text := Label.new()
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = WRAP_MIN_WIDTH["candidate"]
	text.text = _dossier(candidate)
	card.add_child(text)
	var appoint := CellButton.new()
	appoint.name = "AppointButton"
	appoint.text = "Appoint"
	appoint.custom_minimum_size = Vector2(0, 28)
	appoint.set_meta("candidate_id", String(candidate["id"]))
	appoint.disabled = not bool(row.get("appoint_eligible", false))
	appoint.tooltip_text = String(row.get("appoint_reason", ""))
	appoint.pressed.connect(func() -> void: appoint_requested.emit(String(row["portfolio"]), String(candidate["id"])))
	card.add_child(appoint)
	return card


func _dossier(minister: Dictionary) -> String:
	return "%s\n%s\n%s\nCompetence: %s out of 100. Loyalty: %s out of 100.\nAmbition: %s out of 100. Threat to you: %s." % [
		minister.get("name", ""), minister.get("faction_name", ""), String(minister.get("trait", "")).capitalize(),
		_figure(minister.get("effective_competence", minister.get("competence", 0.0))),
		_figure(minister.get("loyalty", 0.0)), _figure(minister.get("ambition", 0.0)),
		_threat_word(float(minister.get("threat", 0.0)))]


static func _figure(value: Variant) -> String:
	return "%.0f" % (float(value) * 100.0)


static func _threat_word(threat: float) -> String:
	if threat > 0.5:
		return "high"
	if threat > 0.3:
		return "rising"
	return "low"


func _portrait(person: Dictionary, size: Vector2, portfolio: String) -> Control:
	if not ResourceLoader.exists(PORTRAIT_SCRIPT):
		return null
	var portrait: Control = load(PORTRAIT_SCRIPT).new()
	portrait.custom_minimum_size = size
	portrait.call("set_person", String(person.get("id", "")),
		_party_colours.get(String(person.get("faction_id", "")), UiPalette.TEXT_DIM), _stamp(person, portfolio),
		String(person.get("gender", "")))
	return portrait


## The file line, printed in the dossier: the portrait itself takes no hover.
static func _stamp(person: Dictionary, portfolio: String) -> String:
	return "FILE %s · MIN. %s" % [String(person.get("id", "")).right(4).to_upper(), PortfolioName.of(portfolio).to_upper()]


static func _clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
