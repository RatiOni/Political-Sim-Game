extends PanelContainer

const DomesticDeskScript = preload("res://scripts/ui/domestic_politics_desk.gd")
const StageDirectorScript = preload("res://scripts/ui/stage/stage_director.gd")

const SAVE_SLOT := "slot_1"
const SPEED_DELAYS := [1.5, 1.0, 0.65, 0.4, 0.2]
const NEXT_DAY_DELAY := 0.05
const REGION_TERMS := "Pressure is how close a region is to trouble.\nUnemployment is the share of workers without a job.\nState reach is how much of the state's work actually arrives there."
const ANSWER_LINE_CHARS := 90  # the card holds about 100; the rest is what wrapping wastes
const SITUATION_FACE_COMPACT := Vector2(64, 64)  # 72 cut the last answer's frame at 720
const SITUATION_FACE := Vector2(144, 144)
const SITUATION_TITLE_COMPACT := 22
const NEXT_WIDTH := 110.0
## Wide, the button holds "[Next · 15 Mar]" whole; the width is set by the window, never the date.
const NEXT_WIDTH_WIDE := 168.0
const COMPACT_MAX_WIDTH := 1500
const COMPACT_MAX_HEIGHT := 850
const DATE_WIDTH_COMPACT := 120
const DATE_WIDTH_WIDE := 146  # 4 px to the political-capital readout, for its name in full
const NATIONAL_WIDTH_WIDE := 288
## The state panel has one lead in each group: the two meters, and the balance
## the money comes to. What only feeds them steps back.
const VITAL_RANKS := {"stability": StatBar.Rank.LEAD, "approval": StatBar.Rank.LEAD, "balance": StatBar.Rank.LEAD,
	"debt": StatBar.Rank.QUIET, "revenue": StatBar.Rank.QUIET, "expenditure": StatBar.Rank.QUIET}
const NATIONAL_WIDTH_COMPACT := 236
const PROGRAMME_STATUS_CHARS := 120  # three lines at the brief's 312 px

## What each vital sign means, in the player's terms, on hover.
const VITAL_TERMS := {
	"stability": "This is how secure your government is. Coalition and cabinet loyalty, your majority, public approval, the economy and unrest set the level it moves towards.",
	"approval": "This is the public's rating of your government. The economy, party loyalty, household mood and public services set a level, and approval drifts towards it each month.",
	"capital": "You spend it to act, whether that's tabling a budget or a bill, launching a programme or lobbying a party. It refills each month.",
	"growth": "How fast the economy is growing, per year.",
	"unemployment": "The share of the workforce without work.",
	"inflation": "How fast prices are rising, per year.",
	"debt": "Public debt as a share of the economy. Every deficit adds to it.",
	"revenue": "What the state collects in a year.",
	"expenditure": "What the state spends in a year.",
	"balance": "Revenue minus spending. A negative balance is a deficit, and adds to the debt.",
}


var _wire := WireLog.new()
var _stage := StageDirectorScript.new()
var _map_modes := MapModeBar.new()
var _front_page_button: Button
var _front_page_row: Node
var snapshot: Dictionary = {}
var selected_region_id := "vashtera"
var _decision_index := -1
var _game: Node
var _politics_overlay: Overlay
var _politics_desk
var _sfx: Node
var _pc_readout := CurrencyReadout.new()
var _clock := ClockDisplay.new()
var _date_text := ""
var _notice := StatusNotice.new()
## The slot autosave writes; "" turns it off (tests do this).
var autosave_slot := SaveStore.AUTOSAVE_SLOT
## The lapse block's lines, for the longest default (five effects): measured by
## test_lapse_block, which prints the tallest default at each size.
const LAPSE_LINES := 4
const LAPSE_LINES_COMPACT := 4
## Slots that failed to load this session: never autosaved over (U1).
var _failed_slots := {}
var _saved_hash := 0
var _fatal := false
var _starting := false
var _paused := true
var _speed := 1
var _clock_elapsed := 0.0
var _next_target := -1
var _next_button := Button.new()
var _selected_program_id := ""
var _selected_program_option: Dictionary = {}
## In a region the state does not hold, the brief's dropdown offers the
## security and recovery actions instead of programmes (the review, item i).
const HELD_PROGRAMME_LINE := "Programmes: none can start here."
var _security_kind := ""
var _security_row: Dictionary = {}
var _vital_rows: Dictionary = {}
var _seats: SeatStrip
var _trend_current: Dictionary = {}
var _trend_previous: Dictionary = {}
var _trend_date := ""

## U2: the one open desk, "" when none. Opening a desk closes the rest; the
## old per-desk flags remain as properties over it so callers and tests keep
## their names.
var _desk := ""
var _budget_open: bool:
	get: return _desk == "budget"
	set(open): _set_desk("budget", open)
var _legislation_open: bool:
	get: return _desk == "legislation"
	set(open): _set_desk("legislation", open)
var _opposition_open: bool:
	get: return _desk == "opposition"
	set(open): _set_desk("opposition", open)
var _situation_open: bool:
	get: return _desk == "situation"
	set(open): _set_desk("situation", open)
var _diplomacy_open: bool:
	get: return _desk == "diplomacy"
	set(open): _set_desk("diplomacy", open)
var _records_open: bool:
	get: return _desk == "records"
	set(open): _set_desk("records", open)
var _world_open: bool:
	get: return _desk == "world"
	set(open): _set_desk("world", open)
var _cabinet_open: bool:
	get: return _desk == "cabinet"
	set(open): _set_desk("cabinet", open)
var _region_panel_open: bool:
	get: return _desk == "region"
	set(open): _set_desk("region", open)
var _world_desk := WorldDesk.new()
var _initiatives := InitiativesSection.new()
var _cabinet := CabinetDesk.new()
var _extras := LegislationExtras.new()
var _trail_list := TrailList.new()
## L5: the Record desk shows Commitments (the trail and the charts) or Plan and course.
var _records_view := OptionButton.new()
var _plan_course := PlanCourseView.new()
const RECORDS_VIEWS := ["Commitments", "Plan and course"]
var _opposition_confidence := ConfidenceRow.new()
var _escalation := EscalationSection.new()
var _background_button := CellButton.new()
var _background_label := Label.new()
## The guided first year: it hears the dashboard through this one signal.
signal ui_event(kind: String, arg: String)
## Every sound cue the app asks for, whether or not a sound is behind it yet.
signal sfx_cued(cue: String)
var _guide := Guide.new()
var _last_desk := ""
var _ticker := WorldTicker.new()
var _decisions: Array = []
## The map panel shows Ardenia or the world; the world has its own views and
## brief. Both maps take the same slot, so switching never reflows the page.
var _scope := "ardenia"
var _world_map := WorldMap.new()
## Ardenia | World, two buttons with the active one lit.
var _scope_toggle := HBoxContainer.new()
var _world_views := OptionButton.new()
var _country_brief := CountryBrief.new()
## Layout C's right column: NEEDS YOU over TOUCHES YOU. A region clicked on
## the map takes the column with its brief until Back or Escape.
var _needs := NeedsPanel.new()
var _touches := TouchesPanel.new()
var _this_month := ThisMonthPanel.new()
var _tier_column := VBoxContainer.new()
var _region_focus := false
var _world_country := ""
var _big_figures := BigFigures.new()
var _nav_row := HBoxContainer.new()
var _nav_compact := false
var _nav_height := 44.0
const NAV_BUTTONS := ["BudgetButton", "LegislationButton", "DiplomacyButton", "WorldButton", "RecordsButton"]
var _selected_clauses: Array:
	get: return _legislation.selected_clauses
	set(ids): _legislation.selected_clauses = ids
var _charts: Dictionary = {}
var _region_view: RegionView
var _security_section: SecuritySection
var _elections_seen := -1
## The laws in force at the last snapshot that listed them, by id; the first
## list after a start or a load only sets this baseline.
var _laws_seen: Dictionary = {}
var _laws_baselined := false
## A quiet vote (Options > Messages) passes its law without the sting.
var _quiet_vote := false
## Turn of the last term report shown; -1 until the first snapshot sets the
## baseline, so loading a save never replays an old verdict.
var _term_seen := -1
var _month_seen := -1
var _paper_waits := false  # the month paper is held while a moment is on screen
var _epilogue_shown := false
var _budget: BudgetDeskController
var _budget_level_draft: float:
	get: return _budget.level_draft
	set(value): _budget.level_draft = value
var save_slot := SAVE_SLOT
## True once this campaign has saved into or loaded from `save_slot`; until
## then the slot may hold another campaign, so quick save must not use it.
var _slot_is_ours := false
var _leaving := false
var _pending_snapshot: Dictionary = {}
var _snapshot_flush_queued := false
var _decisions_key := 0
var _region_key := 0
var _selected_country_id := ""
var _selected_event_id := ""
var _known_situations := {}
var _legislation: LegislationDeskController
var _selected_bill_id: String:
	get: return _legislation.selected_bill_id
	set(id): _legislation.selected_bill_id = id
var _bill_preview: Dictionary:
	get: return _legislation.preview
	set(shown): _legislation.preview = shown

func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	TerminalFrame.adopt_all(self)
	TerminalFrame.capitalise(self)
	ButtonRoles.apply(self)
	# The map's day/night toggle keeps its pixel sun and moon: skinned, the
	# moon glyph read as "[C]".
	%ArdeniaMap.dusk_button.set_meta("no_skin", true)
	TerminalFrame.skin_buttons(self)
	Motion.ease_buttons(self)
	_notice.name = "StatusNotice"
	add_child(_notice)
	# The wire band is a framed panel: its title is cut into the frame.
	var footer: Label = find_child("Footer")
	var wire_band := PanelContainer.new()
	wire_band.name = "WireBand"
	wire_band.set_meta("frame_text", "News")
	footer.add_sibling(wire_band)
	footer.get_parent().remove_child(footer)
	wire_band.add_child(_ticker)
	var line_h := footer.get_combined_minimum_size().y
	_ticker.adopt(footer)
	_ticker.opened.connect(_open_wire)
	# The 24 px click target must not make the band taller: take the extra
	# out of the band's own top and bottom margins.
	var band_box := wire_band.get_theme_stylebox("panel").duplicate() as StyleBox
	var trim := (_ticker.custom_minimum_size.y - line_h) / 2.0
	band_box.content_margin_top = maxf(0.0, band_box.get_margin(SIDE_TOP) - trim)
	band_box.content_margin_bottom = maxf(0.0, band_box.get_margin(SIDE_BOTTOM) - trim)
	wire_band.add_theme_stylebox_override("panel", band_box)
	TerminalFrame.adopt_all(wire_band.get_parent())
	_notice.bind(find_child("PreviewStatus"), footer)
	_notice.line_taken.connect(_ticker.hold)
	%MonthlyReport.find_child("ReportText").add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	%DateLabel.add_theme_color_override("font_color", UiPalette.TEXT)  # a date is information, not a highlight
	_clock.name = "ClockDisplay"
	add_child(_clock)
	var pips: Array[Button] = []
	for index in range(5):
		pips.append(find_child("Speed%d" % (index + 1)) as Button)
	_clock.bind(%PlayButton, %DateLabel, pips)
	_next_button.name = "NextButton"
	_next_button.custom_minimum_size = Vector2(NEXT_WIDTH, 44)
	_next_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_next_button.clip_text = true
	_next_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_next_button.pressed.connect(_on_next_pressed)
	%SpeedControls.add_sibling(_next_button)
	var wire_text: Label = %MonthlyReport.find_child("DispatchText")
	wire_text.visible = false
	wire_text.get_parent().add_child(_wire)
	_wire.arrived.connect(func() -> void: Arrive.glow(%MonthlyReport.find_child("DispatchColumn").find_child("Heading")))
	%ArdeniaMap.region_selected.connect(_select_region)
	_guide.app = self
	add_child(_guide)
	add_child(_stage)
	_stage.setup(self)
	ui_event.connect(_guide.on_ui_event)
	var codex_button := CellButton.new()
	codex_button.custom_minimum_size = Vector2(98, 28)
	codex_button.name = "CodexButton"
	codex_button.text = "Codex"
	codex_button.tooltip_text = "The history, places and people of Ardenia (%s)" % Keys.label("codex")
	codex_button.pressed.connect(_open_codex)
	var find_button := CellButton.new()
	find_button.custom_minimum_size = Vector2(90, 28)
	find_button.name = "FindButton"
	find_button.text = "Find"
	find_button.tooltip_text = "Find a law, party, minister, commitment, country, region or codex entry (%s)" % Keys.label("find")
	find_button.pressed.connect(_open_find)
	# Commitments head the Record desk, above the charts (_refresh_records places them).
	var records_body: Node = %RecordsPanel.find_child("RecordsBody")
	records_body.add_child(_trail_list)
	records_body.move_child(_trail_list, 0)
	_records_view.name = "RecordsView"
	_records_view.custom_minimum_size = Vector2(240, 28)
	for view: String in RECORDS_VIEWS:
		_records_view.add_item(view)
	_records_view.item_selected.connect(func(_index: int) -> void:
		_sfx_cue("selection")
		_show_records_view())
	# In the header: the commitments stay the body's first item.
	var records_header: Node = %RecordsPanel.find_child("Header")
	records_header.add_child(_records_view)
	records_header.move_child(_records_view, records_header.get_child_count() - 2)
	records_body.add_child(_plan_course)
	records_body.move_child(_plan_course, 1)
	_plan_course.visible = false
	_trail_list.lever_requested.connect(_on_trail_lever)
	_front_page_button = FrontPage.attach_button(
		%MonthlyReport.find_child("DispatchColumn").find_child("Heading"), _open_front_page)
	_front_page_button.add_sibling(codex_button)
	_front_page_button.add_sibling(find_button)
	_map_modes.mode_chosen.connect(_set_map_mode)
	_build_header_hierarchy()
	_build_world_scope()
	_colour_subjects()
	ReadingText.mark(%MonthlyReport.find_child("ReportText"))
	var look_at: Button = %MonthlyReport.find_child("Lead").find_child("LookAt").find_child("Value")
	# A link the height of a line: no box margins (the skin keeps empty boxes).
	for state in ButtonSkin.STATES:
		look_at.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	look_at.pressed.connect(_look_at_report_region)
	ReadingText.mark(%SituationPanel.find_child("SituationDescription"))
	# U6: desk prose inside each desk's scroll follows the reading size too.
	ReadingText.mark(%DiplomacyPanel.find_child("CountryDetail"))
	ReadingText.mark(%DiplomacyPanel.find_child("CountryStanding"), false)  # figures: monospace
	find_child("MapHeader").add_child(_map_modes)
	%ArdeniaMap.tooltip_text = "Click or use arrow keys"
	_set_map_mode(_map_modes.mode)
	%PlayButton.pressed.connect(_toggle_pause)
	for index in range(5):
		find_child("Speed%d" % (index + 1)).pressed.connect(_set_speed.bind(index + 1))
	%RegionBrief.find_child("RegionAction").pressed.connect(_start_selected_program)
	%RegionBrief.find_child("ProgramChoice").item_selected.connect(_on_program_choice_selected)
	%BudgetButton.pressed.connect(_go_to_desk.bind("budget"))
	%BudgetPanel.find_child("CloseBudgetButton").pressed.connect(_request_close_desk)
	_budget = BudgetDeskController.new(self, %BudgetPanel)
	_budget.build()
	%LegislationButton.pressed.connect(_go_to_desk.bind("legislation"))
	%LegislationPanel.find_child("CloseLegislationButton").pressed.connect(_close_legislation)
	%RecordsPanel.add_sibling(_cabinet)
	_cabinet.visible = false
	_cabinet.close_requested.connect(func() -> void: _go_to_desk("cabinet"))
	_cabinet.shortlist_requested.connect(_issue_shortlist)
	_cabinet.appoint_requested.connect(_appoint_minister)
	_cabinet.task_requested.connect(_set_minister_task)
	_cabinet.task_window_requested.connect(_open_minister_task)
	var cabinet_button := CellButton.new()
	cabinet_button.name = "CabinetButton"
	cabinet_button.text = "Cabinet"
	cabinet_button.custom_minimum_size = Vector2(112, 28)
	cabinet_button.tooltip_text = "Appoint and reshuffle ministers (%s)" % Keys.label("cabinet")
	cabinet_button.pressed.connect(_go_to_desk.bind("cabinet"))
	_legislation = LegislationDeskController.new(self, %LegislationPanel, _extras)
	_legislation.build()
	# "On the books" lists enacted laws with their repeal; the old line would say it twice.
	%LegislationPanel.find_child("ActiveLaws").visible = false
	%OppositionPanel.find_child("Body").add_child(_opposition_confidence)
	# The leader's own ability, from their background, beside the decisions.
	_background_button.name = "BackgroundAction"
	_background_button.custom_minimum_size = Vector2(220, 44)
	_background_button.visible = false
	_background_button.pressed.connect(_use_background_action)
	_background_label.name = "BackgroundActionName"
	_background_label.visible = false
	_background_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_background_label.custom_minimum_size.y = 40
	_background_label.clip_text = true
	_background_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	find_child("NationalPanel").find_child("Content").add_child(_background_label)
	find_child("NationalPanel").find_child("Content").add_child(_background_button)
	var diplomacy_body: Node = %DiplomacyPanel.find_child("DiplomacyBody")
	diplomacy_body.add_child(_escalation)
	diplomacy_body.move_child(_escalation, 0)
	_escalation.response_chosen.connect(func(id: String) -> void: _escalation_result(_game.respond_to_incident(id)))
	_escalation.ending_chosen.connect(func(id: String) -> void: _escalation_result(_game.end_clash(id)))
	diplomacy_body.add_child(_initiatives)
	diplomacy_body.move_child(_initiatives, 1)
	_initiatives.start_requested.connect(_start_initiative)
	_initiatives.cancel_requested.connect(_cancel_initiative)
	_opposition_confidence.requested.connect(_call_confidence_vote)
	_extras.repeal_requested.connect(_repeal_law)
	_extras.confidence_requested.connect(_call_confidence_vote)
	_extras.trail_requested.connect(_open_records_at)
	var reforms_button := CellButton.new()
	reforms_button.name = "ReformsButton"
	reforms_button.text = "Reforms"
	reforms_button.custom_minimum_size = Vector2(112, 28)
	reforms_button.tooltip_text = "What the government is for (%s)" % Keys.label("reforms")
	reforms_button.pressed.connect(_open_reforms)
	var legislation_header: Node = %LegislationPanel.find_child("Header")
	legislation_header.add_child(reforms_button)
	legislation_header.move_child(reforms_button, legislation_header.get_child_count() - 2)
	# In opposition the journal is the programme the party would govern by.
	var programme_button := reforms_button.duplicate() as CellButton
	programme_button.name = "ProgrammeButton"
	programme_button.pressed.connect(_open_reforms)
	var opposition_header: Node = %OppositionPanel.find_child("Header")
	opposition_header.add_child(programme_button)
	opposition_header.move_child(programme_button, opposition_header.get_child_count() - 2)
	# Cabinet and Politics open from inside the desk.
	for header in [legislation_header, opposition_header]:
		var politics_button := CellButton.new()
		politics_button.name = "PoliticsButton"
		politics_button.text = "Politics"
		politics_button.custom_minimum_size = Vector2(100, 28)
		politics_button.pressed.connect(_open_politics)
		header.add_child(politics_button)
		header.move_child(politics_button, header.get_child_count() - 2)
	legislation_header.add_child(cabinet_button)
	legislation_header.move_child(cabinet_button, legislation_header.get_child_count() - 2)
	%SituationPanel.find_child("CloseSituationButton").pressed.connect(_close_situation)
	var situation_face := DossierPortrait.new()
	situation_face.name = "SituationFace"
	situation_face.custom_minimum_size = SITUATION_FACE
	situation_face.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	situation_face.visible = false
	var situation_body: Control = %SituationPanel.find_child("Asker")
	situation_body.add_child(situation_face)
	situation_body.move_child(situation_face, 0)
	# Fixed under the answers, outside the scroll: what happens if you do nothing
	# (the event audit: at 720 the default response fell below the fold).
	# Item 2: each effect in its own colour (EffectText); the block keeps its fixed lines.
	var lapse := EffectText.new()
	lapse.name = "SituationDefault"
	lapse.set_meta("keep_case", true)
	# Every effect of the default, in a block of fixed height;
	# _fit_decision_desks sizes it for the longest default.
	lapse.mouse_filter = Control.MOUSE_FILTER_STOP
	lapse.add_theme_color_override("default_color", UiPalette.WARN)
	var answers: Control = %SituationPanel.find_child("SituationScroll")
	answers.get_parent().add_child(lapse)
	answers.get_parent().move_child(lapse, answers.get_index() + 1)
	%DiplomacyButton.pressed.connect(_go_to_desk.bind("diplomacy"))
	%RecordsButton.pressed.connect(_go_to_desk.bind("records"))
	%WorldButton.pressed.connect(_go_to_desk.bind("world"))
	%RecordsPanel.add_sibling(_world_desk)
	_world_desk.visible = false
	_world_desk.close_requested.connect(func() -> void: _go_to_desk("world"))
	_world_desk.public_line_chosen.connect(_say_public_line)
	%RecordsPanel.find_child("CloseRecordsButton").pressed.connect(_close_records)
	%RegionPanel.find_child("CloseRegionButton").pressed.connect(_close_region_panel)
	%RegionBrief.find_child("OpenDossierButton").pressed.connect(_open_region_panel)
	%DiplomacyPanel.find_child("CloseDiplomacyButton").pressed.connect(_close_diplomacy)
	%DiplomacyPanel.find_child("CountryChoice").item_selected.connect(_on_country_selected)
	%OppositionPanel.requested.connect(_on_opposition_request)
	%OppositionPanel.close_requested.connect(_close_opposition)
	# Sound lives in Options and the pause menu; the header carries the pool the player spends instead.
	_pc_readout.name = "PoliticalCapitalReadout"
	_pc_readout.key = "PC"
	# Stacked, so the two pools take one column's width.
	var pools := VBoxContainer.new()
	pools.name = "Pools"
	pools.add_theme_constant_override("separation", 0)
	pools.alignment = BoxContainer.ALIGNMENT_CENTER
	for readout in [_pc_readout]:
		pools.add_child(readout)
	find_child("Header").add_child(pools)
	find_child("Header").move_child(pools, find_child("SaveButton").get_index())
	get_window().size_changed.connect(_resize_layout)
	var settings := get_node_or_null("/root/Settings")
	if settings != null:
		settings.changed.connect(func(key: String) -> void:
			_resize_layout()
			# The News levels redraw the two quiet lists at once.
			if key.begins_with("news/") and not snapshot.is_empty():
				_show_tiers()
				_wire_band_news())
	_resize_layout()
	# Desks, panels and the map switch fade in instead of cutting.
	# Hooked after the first layout, so the dashboard itself does not fade.
	for shown: Control in [find_child("MapPanel"), %RegionBrief, _tier_column, _country_brief,
			%BudgetPanel, %LegislationPanel, %SituationPanel, %DiplomacyPanel, %OppositionPanel,
			%RecordsPanel, _world_desk, _cabinet, %RegionPanel, %ArdeniaMap, _world_map]:
		Motion.fade_on_show(shown)
	_sfx = get_node_or_null("/root/UiSfx")
	if _game == null:
		_game = get_node_or_null("/root/NativeGame")
	if _game == null:
		_on_fatal_error("NativeGame autoload is missing — cannot start a campaign.")
		return
	_guide.game = _game
	if not _game.is_connected("state_changed", _on_state_changed):
		_game.connect("state_changed", _on_state_changed)
	if not _game.is_connected("fatal_error", _on_fatal_error):
		_game.connect("fatal_error", _on_fatal_error)
	find_child("SaveButton").pressed.connect(_open_save_dialog.bind("save"))
	find_child("LoadButton").pressed.connect(_open_save_dialog.bind("load"))
	find_child("SaveButton").tooltip_text = "Choose a slot to save into (quick save: %s)" % Keys.label("save")
	find_child("LoadButton").tooltip_text = "Choose a save to load (%s)" % Keys.label("load")
	if GameFlow.start_mode == "continue":
		if GameFlow.continue_slot != "":
			save_slot = GameFlow.continue_slot
		_starting = true
		_do_load()
	else:
		_do_new_campaign()

func _process(delta: float) -> void:
	_snap_to_window()
	if _formation_desk_due() and not Overlay.any_open(get_tree()) and not is_instance_valid(_politics_desk):
		_open_politics()
	if _paper_waits and not Overlay.any_open(get_tree()):
		_show_waiting_paper.call_deferred()
	if _paused or _fatal or snapshot.is_empty() or _clock_held():
		return
	_clock_elapsed += delta
	var delay: float = NEXT_DAY_DELAY if _next_target >= 0 else SPEED_DELAYS[_speed - 1]
	if _clock_elapsed >= delay:
		_clock_elapsed = 0.0
		_apply_day_result(_game.advance_day())


## One day's result: a major beat (`stop`) or reaching Next's target pauses
## the clock. Every-situation stops are the setting, in _notice_new_situations.
func _apply_day_result(result: Dictionary) -> void:
	_flush_day(result)
	var why: Array = result.get("why", [])
	var halts := bool(result.get("stop", false))
	if result.get("ok", false):
		# Options > Messages: a kind set to stop the clock stops it, and so does a
		# stop that no kind explains. A refused day (a government to form) keeps `stop`.
		halts = why.any(func(kind: String) -> bool: return _message(kind) == "pause") \
			or (halts and why.all(func(kind: String) -> bool: return kind == "world"))
	# The day's news goes out before the autosave, so a save that fails still has
	# the last word.
	var said := _announce_day(result.get("vote", {}), why, halts)
	if not result.get("ok", false):
		_notice.say("Could not advance: %s" % result.get("error", "unknown error"), true)
	elif bool(result.get("month_rolled", false)):
		_sfx_cue("month_rollover")
		_autosave(said)
	if halts or (bool(result.get("situation_arrived", false)) and _setting("gameplay/pause_on_situation", false)):
		_paused = true
		_next_target = -1
	if _next_target >= 0 and int(snapshot.get("date", {}).get("day_index", 0)) >= _next_target:
		_paused = true
		_next_target = -1
	_refresh_controls()


## A day's snapshot goes out with the law sting muted if its vote is quiet.
func _flush_day(result: Dictionary) -> void:
	_quiet_vote = result.get("vote", {}).get("ok", false) and _message("vote") == "quiet"
	_flush_snapshot()
	_quiet_vote = false


## The clock holds a bill's vote on its day; hear it as if it were called by
## hand. Every kind set to show is named too, after the vote's result if there
## is one. True when the notice says it.
func _announce_day(vote: Dictionary, why: Array, halts: bool) -> bool:
	var waiting: Array = []
	if not halts:
		for row: Array in NewsLevels.KINDS:
			if row[2] != "" and why.has(row[0]) and _message(row[0]) == "show":
				waiting.append(row)
	var also := " ".join(waiting.map(func(row: Array) -> String: return row[2]))
	if vote.get("ok", false):
		var aloud := _message("vote") != "quiet"
		_legislation.announce_vote(vote, aloud, "" if also == "" else ". " + also)
		if aloud:
			return true
	if also == "":
		return false
	_notice.say(also, false, waiting[0][3])
	return true


## Options > Messages: "pause", "show" or "quiet" for one advance_day `why` tag.
## A tag with no choice of its own stops the clock.
func _message(kind: String) -> String:
	if kind == "world":
		return String(_setting("news/world", "shown"))
	var choice: Variant = _setting("messages/%s" % kind, "pause")
	return "pause" if choice == null else String(choice)


## Runs the clock fast to the next known beat and stops there; pressed again, stops.
func _on_next_pressed() -> void:
	if _fatal or snapshot.is_empty():
		return
	if not _paused and _next_target >= 0:
		_paused = true
		_next_target = -1
	else:
		_next_target = int(snapshot.get("agenda", {}).get("next", {}).get("day_index", -1))
		_paused = _next_target < 0
		_clock_elapsed = 0.0
	_sfx_cue("clock_tick")
	_refresh_controls()


func _refresh_next_button(ready: bool) -> void:
	var agenda: Dictionary = snapshot.get("agenda", {})
	var next: Dictionary = agenda.get("next", {})
	_next_button.disabled = not ready or next.is_empty()
	# At 720 the button is too narrow for "Next · 1 Apr" and cut the date, the
	# one thing it must say; there it reads "To 1 Apr" (review of 8294f68).
	var lead := "To" if _is_compact() else "Next ·"
	var text := "%s %s" % [lead, String(next.get("date_text", ""))] if not next.is_empty() else "Next"
	if _next_button.text != text:  # a quiet day repaints nothing
		_next_button.text = text
	var lines := PackedStringArray()
	if not next.is_empty():
		lines.append("Next: %s, %s" % [String(next.get("label", "")), String(next.get("date_text", ""))])
	for beat in agenda.get("upcoming", []):
		lines.append("%s  %s" % [String(beat.get("date_text", "")), String(beat.get("label", ""))])
	lines.append("Key: %s" % Keys.label("next_beat"))
	var hover := "\n".join(lines)
	if _next_button.tooltip_text != hover:
		_next_button.tooltip_text = hover


## The one test for a small layout, on the size the layout actually gets:
## the window divided by the interface scale.
func _is_compact() -> bool:
	var view := Vector2(get_window().size) / maxf(get_window().content_scale_factor, 0.01)
	return view.x < COMPACT_MAX_WIDTH or view.y < COMPACT_MAX_HEIGHT


func _resize_layout() -> void:
	get_window().content_scale_size = get_window().size
	var compact := _is_compact()
	find_child("OfficeLabel").visible = not compact
	_next_button.custom_minimum_size.x = NEXT_WIDTH if compact else NEXT_WIDTH_WIDE
	# The notice stays at every size (it is how a save says it worked); when
	# compact it reserves nothing and takes whatever width the header has left.
	# Wide, the leader's name gets room the status line gives up (it is
	# repeated in full on the ticker line); compact, the name is hidden.
	(find_child("PreviewStatus") as Control).custom_minimum_size.x = 0 if compact else 40
	(find_child("Identity") as Control).custom_minimum_size.x = 0 if compact else 108
	# ...which leaves the header 7 px over 1280, so Save and Load narrow a little.
	for button_name in ["SaveButton", "LoadButton"]:
		(find_child(button_name) as Control).custom_minimum_size.x = 64 if compact else 72
	%DateLabel.custom_minimum_size.x = DATE_WIDTH_COMPACT if compact else DATE_WIDTH_WIDE
	var national := find_child("NationalPanel") as Control
	national.visible = true
	national.custom_minimum_size.x = NATIONAL_WIDTH_COMPACT if compact else NATIONAL_WIDTH_WIDE
	find_child("MapPanel").visible = not _desk_open()
	%RegionBrief.visible = not _desk_open() and _scope == "ardenia" and _region_focus
	_tier_column.visible = not _desk_open() and _scope == "ardenia" and not _region_focus
	_country_brief.visible = not _desk_open() and _scope == "world"
	%BudgetPanel.visible = _budget_open
	%LegislationPanel.visible = _legislation_open
	%SituationPanel.visible = _situation_open
	%DiplomacyPanel.visible = _diplomacy_open
	%OppositionPanel.visible = _opposition_open
	%RecordsPanel.visible = _records_open
	_world_desk.visible = _world_open
	_cabinet.visible = _cabinet_open
	%RegionPanel.visible = _region_panel_open
	find_child("MapHint").visible = false
	_map_modes.visible = not _desk_open() and _scope == "ardenia"
	_place_nav(compact)
	_world_views.visible = not _desk_open() and _scope == "world"
	for readout in [_pc_readout]:
		readout.set_compact(compact)
	# At 1280 the speed pips give up a few pixels each so the pools fit.
	for index in range(5):
		(find_child("Speed%d" % (index + 1)) as Control).custom_minimum_size.x = 28
	_guide.card.set_compact(compact)
	# The three boxes fill the column to the map's foot.
	for panel in [_needs, _this_month, _touches]:
		panel.set_wide(not compact)
	# Party leaders' faces in the party list only where the names keep their room (item 6).
	_seat_strip().show_faces = not compact
	# NEEDS rows carry a headline over two lines of lapse text.
	# At 720 NEEDS YOU keeps its four rows (its minimum) and THIS MONTH takes
	# the rest it can, so its choices read on two lines instead of being cut
	# ("GO TO ANERA BEFORE IT SPREA…", review of 8294f68). TOUCHES YOU keeps
	# one line a row there, whole on hover. Fixed by window size, never the month.
	_needs.size_flags_stretch_ratio = 1.0 if compact else 6.0
	_rank_dashboard(compact)
	_budget.rank_figures()
	_this_month.size_flags_stretch_ratio = 5.0 if compact else float(_this_month.shown_rows())
	# The briefs copy the column's minimum, which follows the window.
	_match_column_height.call_deferred()
	_guide.card.dock(%MonthlyReport, _guide_dock())
	_guide.card.keep_clear = [%BudgetPanel.find_child("ActionBar")]
	# The guide hears desks open and close, whichever route did it.
	var open_desk := _open_desk_name()
	if open_desk != _last_desk:
		if _last_desk != "":
			ui_event.emit("desk_closed", _last_desk)
		if open_desk != "":
			ui_event.emit("desk_opened", open_desk)
		_last_desk = open_desk
	_map_modes.set_compact(compact)
	# By window size only: opening a desk must not resize the dashboard.
	%MonthlyReport.custom_minimum_size.y = 96 if compact else 196
	# At 720 the dossier's picture and body give up height so the page fits without scrolling.
	_fit_region_picture(compact)
	%RegionPanel.find_child("RegionScroll").custom_minimum_size.y = 84 if compact else 176
	%LegislationPanel.find_child("BillScroll").custom_minimum_size.y = 100 if compact else 120
	_fit_desk_headers()
	_fit_decision_desks(compact)
	# At 1280x720 the budget desk overflowed the window: the chart gives up
	# its room so the lines, the actual decision, get it.
	# The fiscal header repeats the summary line; at 720 the rows need its height.
	# The intro line is the heading's hover: the spending chart needs its room.
	for name in ["SpendingChart", "IncomeChart", "FiscalHeader"]:
		%BudgetPanel.find_child(name).set_deferred("visible", not compact)
	# Envelope rows are tight at every size: at 1920 the spending chart takes the room.
	var rows: Container = %BudgetPanel.find_child("BudgetRows")
	rows.add_theme_constant_override("separation", 2)
	for row in rows.get_children():
		for child in row.get_children():
			if child is CellSlider:
				(child as Control).custom_minimum_size.y = 24 if compact else 26
	# ...and the summary keeps to one line, which pays for the destinations'
	# own row at this size.
	for name in ["BudgetSummary"]:
		var line: Label = %BudgetPanel.find_child(name)
		var mode := TextServer.AUTOWRAP_OFF if compact else TextServer.AUTOWRAP_WORD_SMART
		if line.autowrap_mode != mode:
			line.set_deferred("autowrap_mode", mode)
			line.set_deferred("clip_text", compact)
			line.set_deferred("text_overrun_behavior", TextServer.OVERRUN_TRIM_ELLIPSIS if compact else TextServer.OVERRUN_NO_TRIMMING)
	# The scroll gives up its floor (84 -> 24) to pay for the programme's parties
	# line (54 and its gap), so the full layout still fits the 850 px it starts
	# at; above that the scroll takes all the spare room, as before.
	%RegionBrief.find_child("Details").custom_minimum_size.y = 48 if compact else 16
	_fit_parties_box()
	for name in ["Rule", "PressureHeading", "PressureValue", "Details"]:
		%RegionBrief.find_child(name).visible = not compact
	find_child("Layout").add_theme_constant_override("separation", 12 if compact else 16)
	# At 720 the column's fold fell mid-way through the first party row (review 14 Nov).
	_vitals_box().add_theme_constant_override("separation", 2 if compact else 6)
	# The header carries eleven controls. At 1280 they fit only if the gaps
	# close up — hiding a destination instead would make it unreachable on
	# exactly the machines most likely to be running at that size.
	# 6 wide too: "World affairs" (the review, item a) is longer than
	# "World", and with Next beside the pips the header fills 1920. The
	# brackets around each control keep them apart.
	find_child("Header").add_theme_constant_override("separation", 6)
	# The side margins give up 12 px each too, so the whole header clears 1280;
	# 18 wide (was 24) pays the rest of "World affairs".
	for side in ["margin_left", "margin_right"]:
		find_child("Margin").add_theme_constant_override(side, 12 if compact else 18)
	%MonthlyReport.find_child("DispatchColumn").visible = not compact
	# At 720 the report is its three lines; the rest is on their hover.
	%MonthlyReport.find_child("Report").find_child("Scroll").visible = not compact
	if not snapshot.is_empty():
		_refresh_controls()
	_refresh_rooms()
	if not snapshot.is_empty():
		if _budget_open:
			_budget.refresh(snapshot)
		elif _legislation_open:
			_refresh_legislation()
		elif _situation_open:
			_refresh_situation()
		elif _diplomacy_open:
			_refresh_diplomacy()
		elif _opposition_open:
			_refresh_opposition()
		elif _records_open:
			_refresh_records()
		elif _world_open:
			_refresh_world_desk()
		elif _cabinet_open:
			_refresh_cabinet()
		elif _region_panel_open:
			_refresh_region_panel()
		else:
			_refresh_region()

## Each desk opens on its own room (`scripts/ui/desk/`): mounted at the top
## of the panel once, then fed the snapshot whenever the layout refreshes.
const ROOMS := {
	"BudgetPanel": "treasury", "LegislationPanel": "parliament", "DiplomacyPanel": "foreign",
	"RecordsPanel": "records", "WorldPanel": "world", "CabinetPanel": "cabinet", "OppositionPanel": "opposition", "SituationPanel": "situation",
}
var _rooms: Dictionary = {}

## The bed under the current screen: the open desk's room or the selected
## region's street sized to its town; on the two maps only the music plays
##. Desks win
## over the dossier because opening one leaves `_region_panel_open` set.
func _update_ambience() -> void:
	var ambience := get_node_or_null("/root/Ambience")
	if ambience == null:
		return
	var scene := ""
	if _budget_open:
		scene = "treasury"
	elif _legislation_open:
		scene = "parliament"
	elif _diplomacy_open:
		scene = "foreign"
	elif _situation_open:
		scene = "situation"
	elif _opposition_open:
		scene = "opposition"
	elif _records_open:
		scene = "records"
	elif _world_open:
		scene = "foreign"
	elif _cabinet_open:
		scene = "cabinet"  # its own bed (Audio e83f5d03)
	elif _region_panel_open:
		var d := RegionCity.data_from(_selected_region_row())
		var harbour := RegionCity.is_harbour(String(d["id"]))
		ambience.set_scene(ambience.scene_for_region(float(d["population"]), harbour), float(d["trouble"]))
		return
	ambience.set_scene(scene)

func _refresh_rooms() -> void:
	_update_ambience()
	var compact := _is_compact()
	for panel_name in ROOMS:
		var panel := find_child(panel_name) as Control
		if panel == null or not panel.visible:
			continue
		var path := "res://scripts/ui/desk/room_%s.gd" % ROOMS[panel_name]
		if not ResourceLoader.exists(path):
			continue
		if panel_name == "SituationPanel":
			path = SituationLook.room(_situation_row())
		var room := load(path) as GDScript
		if not _rooms.has(panel_name) or not is_instance_valid(_rooms[panel_name]):
			var view := DeskView.new()
			view.name = "Room"
			view.painter = room.paint
			# The room fills the desk, as in a control-room console: the desk's
			# own controls move into a column on the left, the room takes the
			# rest of the panel at full height.
			var content := panel.get_child(0) as Control
			var split := HBoxContainer.new()
			split.name = "Split"
			split.add_theme_constant_override("separation", 16)
			var owners := {}
			for node in [content] + content.find_children("*", "", true, false):
				owners[node] = node.owner
			panel.remove_child(content)
			panel.add_child(split)
			split.add_child(content)
			# Re-parenting clears ownership; the desk's lookups need it back.
			split.owner = panel
			for node in owners:
				node.owner = owners[node] if owners[node] != null else panel
			content.size_flags_horizontal = Control.SIZE_FILL
			view.custom_minimum_size = Vector2(0, 0)
			view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			view.size_flags_vertical = Control.SIZE_EXPAND_FILL
			split.add_child(view)
			_rooms[panel_name] = view
		var view: DeskView = _rooms[panel_name]
		view.painter = room.paint
		var column := view.get_parent().get_child(0) as Control
		# The words come first: three fifths to the desk's controls, the rest to
		# its room (UI review: a bill's own line was cut beside a large picture).
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# At 720 the room gives up space to the decision: a third, not half.
		column.size_flags_stretch_ratio = 2.0 if compact else 1.6
		view.size_flags_stretch_ratio = 1.0
		column.custom_minimum_size.x = 420 if compact else 480
		# On a small window the budget sliders need the whole width.
		view.visible = not (compact and panel_name == "BudgetPanel")
		if not snapshot.is_empty():
			view.data = room.data_from(snapshot)

func apply_snapshot(value: Dictionary) -> void:
	# Shallow: the engine already copied everything it read from state, and no
	# screen writes into a section (test_snapshot_untouched holds that). The
	# deep copy was a visible hitch on every full day (smoothness, 24 Dec).
	snapshot = value.duplicate()
	_refresh_rooms()
	_date_text = str(snapshot.get("date", {}).get("text", ""))
	var player: Dictionary = snapshot.get("player", {})
	# The header column is narrow beside eleven controls: the name always
	# fits, the full office rides in the tooltip.
	var office: Label = find_child("OfficeLabel")
	office.text = str(player.get("name", "—"))
	office.tooltip_text = "%s / %s" % [player.get("title", "Office of government"), player.get("name", "—")]
	find_child("StabilityLabel").text = str(snapshot.get("headline", {}).get("stability", "—"))
	var economy: Dictionary = snapshot.get("economy", {})
	_refresh_vitals(player, economy, snapshot.get("headline", {}))
	_refresh_currencies(player)
	_big_figures.show_snapshot(snapshot)
	_seat_strip().set_factions(snapshot.get("factions", []))
	_guide.on_snapshot(snapshot)
	_world_map.apply_snapshot(snapshot, _world_country)
	if _scope == "world" and _world_country != "":
		_show_country(_world_country)
	# The rail's rows: the engine's decisions plus the guide's agenda, held
	# here — snapshot data is read-only (ordinary days share its objects).
	var decisions: Array = snapshot.get("decisions", []) + _guide.agenda_rows(snapshot)
	_decisions = decisions
	# Rebuild the rail only when it changed: the clock pushes a snapshot every
	# day, and rebuilding identical rows reads as the dashboard twitching.
	var decisions_key := [decisions, snapshot.get("tiers", {}), snapshot.get("this_month", []), snapshot.get("this_month_reason", ""),
		snapshot.get("agenda", {}).get("moves_taken", [])].hash()
	if decisions_key != _decisions_key:
		_decisions_key = decisions_key
		_decision_index = -1
		_show_tiers()
	_refresh_background_action()
	var report: Label = %MonthlyReport.find_child("ReportText")
	var lead := ReportLead.lead(snapshot.get("digest", []), snapshot.get("regions", []), ReportLead.closing_levels(snapshot.get("front_page", {})))
	# Item 9: on the first day the band shows the opening, not empty frames.
	var opening := OpeningBand.words()
	_show_report_lead(OpeningBand.lead(lead, snapshot, opening))
	var report_text := _lines(lead["rest"], "Your first monthly report comes at the end of the month, so start the clock to get there.")
	if report.text != report_text and not snapshot.get("digest", []).is_empty():
		Arrive.glow(%MonthlyReport.find_child("Report").find_child("Heading"))
	Arrive.set_text(report, report_text)
	var wire := OpeningBand.wire(snapshot, opening)
	%MonthlyReport.find_child("DispatchText").text = _lines(wire, "No dispatches this period.")
	_wire.show_rows(wire, "No dispatches this period.")
	_wire_band_news()
	_front_page_button.disabled = snapshot.get("front_page", {}).is_empty()
	%ArdeniaMap.apply_snapshot(snapshot.get("regions", []), selected_region_id, snapshot.get("factions", []))

	var region_key := [_selected_region_row(), selected_region_id].hash()
	if region_key != _region_key:
		_region_key = region_key
		_refresh_region()
	if _budget_open:
		_budget.refresh(snapshot)
	elif _legislation_open:
		_refresh_legislation()
	elif _situation_open:
		_refresh_situation()
	elif _diplomacy_open:
		_refresh_diplomacy()
	elif _opposition_open:
		_refresh_opposition()
	elif _records_open:
		_refresh_records()
	elif _world_open:
		_refresh_world_desk()
	elif _cabinet_open:
		_refresh_cabinet()
	elif _region_panel_open:
		_refresh_region_panel()
	_notice_new_situations()
	_stage.on_snapshot(snapshot)
	_notice_election()
	_notice_laws()
	_notice_campaign_ending()
	_notice_month_end()
	_refresh_controls()


## NEEDS YOU: the guide's agenda first (it is the player's own to-do list),
## then the engine's decisions and deadlines, soonest first.
func _show_tiers() -> void:
	var tiers: Dictionary = snapshot.get("tiers", {})
	var rows: Array = []
	for row in _guide.agenda_rows(snapshot):
		rows.append(_need_row(row, String(row.get("title", "")), String(row.get("tag", "")), String(row.get("due_text", ""))))
	for item in tiers.get("needs", []):
		rows.append({"title": item.get("title", ""), "detail": item.get("tag_name", ""), "due_text": _due_text(item), "days_left": _days_left(item), "route": item.get("route", {}), "lapse_text": String(item.get("lapse_text", "")), "lapse_lines": item.get("lapse_cost", []),
			# The kind's mark (visual polish item 5). The asker's face is not passed: beside
			# a face the detail line holds 28 characters, under its published 30, at both sizes.
			"tag_name": String(item.get("tag_name", "")), "lead": _need_lead(String(item.get("route", {}).get("event_id", "")))})
	var more := int(tiers.get("needs_more", 0)) + maxi(0, rows.size() - NeedsPanel.ROWS)
	_needs.show_items(rows.slice(0, NeedsPanel.ROWS), more, snapshot.get("invitation", {}) if rows.is_empty() else {},
		{"choices": _dates_ahead().map(func(b: Dictionary) -> Array: return ["%s  %s" % [b["date_text"], b["label"]], ""])})
	var touches_level := String(_setting("news/touches", "all"))
	_touches.empty_text = NewsLevels.EMPTY.get(touches_level, TouchesPanel.EMPTY_TEXT)
	# Filtered before the five-row cap, so a big change or a commitment is not cut
	# by the small ones above it.
	_touches.show_items(NewsLevels.touches(tiers.get("touches_all", tiers.get("touches", [])), touches_level).slice(0, Relevance.TOUCHES_ROWS))
	_this_month.show_items(snapshot.get("this_month", []), String(snapshot.get("this_month_reason", "")),
		snapshot.get("agenda", {}).get("moves_taken", []))


## The dates a quiet month waits for: what is planned, and the close of the books
## the clock runs to, in order.
func _dates_ahead() -> Array:
	var agenda: Dictionary = snapshot.get("agenda", {})
	var dates: Array = (agenda.get("upcoming", []) as Array).duplicate()
	var next: Dictionary = agenda.get("next", {})
	if not next.is_empty() and not dates.any(func(b: Dictionary) -> bool: return b.get("day_index") == next.get("day_index")):
		dates.push_front(next)
	return dates


## What a waiting decision asks and its choices with their price, for NEEDS YOU.
func _need_lead(event_id: String) -> Dictionary:
	for row: Dictionary in snapshot.get("situations", []):
		if String(row.get("event_id", "")) == event_id:
			return {"text": String(row.get("description", "")), "choices": (row.get("options", []) as Array).map(func(o: Dictionary) -> Array:
				return [String(o.get("label", "")), ThisMonthPanel.cost_text(o)])}
	return {}


## "5 days left" once the engine counts in days; the old detail until then.
## Only a situation (a decision) counts down in days; other alert rows (a
## ministry overload, a confidence vote, the budget) keep their own wording.
static func _days_left(item: Dictionary) -> int:
	return int(item.get("days_left", -1)) if bool(item.get("decision", false)) else -1


static func _due_text(item: Dictionary) -> String:
	var days := _days_left(item)
	if days < 0:
		return String(item.get("detail", ""))
	return "1 day left" if days == 1 else "%d days left" % days


func _need_row(row: Dictionary, title: String, detail: String, due: String) -> Dictionary:
	var route := {}
	for key in ["event_id", "desk", "region_id"]:
		if String(row.get(key, "")) != "":
			route[key] = String(row[key])
	return {"title": title, "detail": detail, "due_text": due, "route": route, "tag_name": String(row.get("tag", ""))}


func _follow_route(route: Dictionary) -> void:
	if not await _may_leave_desk():
		return
	if String(route.get("event_id", "")) != "":
		_open_situation(String(route["event_id"]))
	if String(route.get("region_id", "")) != "":
		%ArdeniaMap.select_region(String(route["region_id"]))
	if route.has("trail_id"):
		_open_records_at(int(route["trail_id"]))
		return
	var desk := String(route.get("desk", ""))
	if desk != "" and _open_desk_name() != desk:
		_go_to_desk(desk)


## `+N more`: every decision in one list, each the way to what it names.
func _open_decision_list() -> void:
	if Overlay.any_open(get_tree()):
		return
	_sfx_cue("navigation")
	var overlay := Overlay.new()
	overlay.name = "DecisionList"
	overlay.set_title("Decisions")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(520, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	overlay.body.add_child(scroll)
	var items := VBoxContainer.new()
	items.name = "DecisionItems"
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(items)
	for index in _decisions.size():
		var decision: Dictionary = _decisions[index]
		var row := CellButton.new()
		row.custom_minimum_size = Vector2(0, 28)
		row.clip_text = true
		row.text = "%s / %s — %s" % [str(decision.get("tag", "REVIEW")).to_upper(), decision.get("title", "Decision"), decision.get("due_text", "")]
		row.tooltip_text = row.text
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# A finished first-year item reads struck through until the year ends.
		row.set_meta("struck", String(decision.get("due_text", "")) == "done" and String(decision.get("tag", "")) == "First year")
		row.pressed.connect(func() -> void:
			overlay.close()
			_go_to_decision(index))
		items.add_child(row)
	add_child(overlay)


func _build_tier_column() -> void:
	_tier_column.name = "TierColumn"
	_tier_column.add_theme_constant_override("separation", 4)
	_tier_column.size_flags_horizontal = %RegionBrief.size_flags_horizontal
	_tier_column.custom_minimum_size = Vector2(%RegionBrief.custom_minimum_size.x, 0)
	_tier_column.add_child(_needs)
	_tier_column.add_child(_this_month)
	_tier_column.add_child(_touches)
	_needs.route_requested.connect(_follow_route)
	_touches.route_requested.connect(_follow_route)
	# A click previews; only the preview's Do it spends.
	_this_month.move_requested.connect(_preview_monthly_move)
	_needs.more_requested.connect(_open_decision_list)
	%RegionBrief.add_sibling(_tier_column)
	# One height for every state of the right column, so swapping between
	# tiers, a region and a country never moves the map.
	_match_column_height.call_deferred()
	var back := CellButton.new()
	back.name = "BriefBack"
	back.text = "Back"
	back.custom_minimum_size = Vector2(72, 24)
	back.pressed.connect(_leave_region_focus)
	var content: Node = %RegionBrief.get_child(0)
	content.add_child(back)
	content.move_child(back, 0)


## Measured once the theme has applied; earlier the fonts are not final.
func _match_column_height() -> void:
	var column_height := _tier_column.get_combined_minimum_size().y
	%RegionBrief.custom_minimum_size.y = column_height
	_country_brief.custom_minimum_size.y = column_height


func _leave_region_focus() -> void:
	if not _region_focus:
		return
	_region_focus = false
	_resize_layout()


## The month's turn: stop the clock and/or open the paper, if the player
## asked for either. The first snapshot only sets the baseline.
## The report's three lines: what changed most, why, and a link to the region
## to look at (the UI review, item j). Rows keep their height when empty.
func _show_report_lead(lead: Dictionary) -> void:
	var box: Node = %MonthlyReport.find_child("Lead")
	for key in ["changed", "because"]:
		var value: Label = box.find_child("Changed" if key == "changed" else "Because").find_child("Value")
		value.text = String(lead[key]) if String(lead[key]) != "" else "-"
		# The whole report on hover: at 720 the three lines are all there is room for.
		value.tooltip_text = "\n".join(snapshot.get("digest", [])) if not snapshot.get("digest", []).is_empty() else value.text
	var link: Button = box.find_child("LookAt").find_child("Value")
	link.text = String(lead["region_name"]) if String(lead["region_id"]) != "" else "-"
	link.disabled = String(lead["region_id"]) == ""
	link.set_meta("region_id", String(lead["region_id"]))
	# A programme finished this month: the report looks at the project itself
	# (review of 4e608c6), ahead of the lead's region.
	var project := report_programme_link(snapshot.get("regions", []), int(snapshot.get("date", {}).get("turn", -1)))
	link.set_meta("program_id", String(project.get("program_id", "")))
	if not project.is_empty():
		link.text = "%s, %s" % [project["name"], project["region_name"]]
		link.disabled = false
		link.set_meta("region_id", String(project["region_id"]))
		link.set_meta("trail_id", 0)
		return
	# No region to look at: the month's first changed commitment instead (S2-7).
	var trail: Dictionary = report_trail_link(snapshot.get("trail", {})) if String(lead["region_id"]) == "" else {}
	link.set_meta("trail_id", int(trail.get("id", 0)))
	if not trail.is_empty():
		link.text = String(trail["title"])
		link.disabled = false


## The first programme finished in `turn`, as {region_id, region_name,
## program_id, name}, or {}.
static func report_programme_link(regions: Array, turn: int) -> Dictionary:
	for row: Dictionary in regions:
		for done in row.get("programmes_done", []):
			if done is Dictionary and int(done.get("month", -1)) == turn:
				var id := String(done.get("program_id", ""))
				var definition: Dictionary = RegionsSim._program_definitions().get(id, {})
				return {"region_id": String(row.get("id", "")), "region_name": String(row.get("name", "")),
					"program_id": id, "name": String(definition.get("short_name", definition.get("name", id.capitalize())))}
	return {}


## The first commitment that changed standing this month, as its trail row, or {}.
static func report_trail_link(trail: Dictionary) -> Dictionary:
	for id in trail.get("changed", []):
		for row: Dictionary in trail.get("open", []) + trail.get("settled", []):
			if int(row.get("id", 0)) == int(id):
				return row
	return {}


func _look_at_report_region() -> void:
	var link: Button = %MonthlyReport.find_child("Lead").find_child("LookAt").find_child("Value")
	var id := String(link.get_meta("region_id", ""))
	if id == "":
		if int(link.get_meta("trail_id", 0)) > 0:
			_open_records_at(int(link.get_meta("trail_id")))
		return
	if _scope != "ardenia":
		_set_scope("ardenia")
	_select_region(id)
	%ArdeniaMap.select_region(id)
	var program := String(link.get_meta("program_id", ""))
	if program != "":
		var point: Vector2 = %ArdeniaMap.programme_point(id, program)
		if point.x >= 0.0:
			%ArdeniaMap.show_point(point)


func _notice_month_end() -> void:
	var turn := int(snapshot.get("date", {}).get("turn", 0))
	var seen := _month_seen
	_month_seen = turn
	if seen < 0 or turn <= seen:
		return
	if _setting("gameplay/pause_on_month", false):
		_paused = true
	if _setting("gameplay/paper_each_month", false):
		if _stage.busy():
			_paper_waits = true  # it comes after the moment
		else:
			_open_front_page()


func _setting(key: String, fallback: Variant) -> Variant:
	var settings := get_node_or_null("/root/Settings")
	return settings.get_value(key) if settings != null else fallback


## A term's verdict, once, when an election closes it; the 2005 epilogue
## until it is acknowledged. Either waits while another overlay is open.
func _notice_campaign_ending() -> void:
	var report: Variant = snapshot.get("latest_term_report")
	var turn := int(report.get("turn", 0)) if report is Dictionary else 0
	if _term_seen < 0:
		_term_seen = turn
	var epilogue: Variant = snapshot.get("epilogue")
	if _epilogue_shown and epilogue == null:
		_epilogue_shown = false
	if not (snapshot.get("domestic", {}).get("formation", {}) as Dictionary).is_empty():
		return
	if Overlay.any_open(get_tree()):
		return
	if turn > _term_seen:
		_term_seen = turn
		TermReport.open(self, report).closed.connect(func(): _notice_campaign_ending.call_deferred())
	elif epilogue is Dictionary and not bool(snapshot.get("epilogue_seen", false)) and not _epilogue_shown:
		_epilogue_shown = true
		_sfx_cue("campaign_end")
		EpilogueScreen.open(self, epilogue).closed.connect(func() -> void:
			if _game != null:
				_game.acknowledge_epilogue())


## A law coming into force, on either side of the chamber (the engine's
## enacted_law_ids): the cue plays once for each law that was not in force at
## the last snapshot. A repeal plays nothing, and a law repealed and passed
## again plays again.
func _notice_laws() -> void:
	if not snapshot.has("enacted_law_ids"):
		return
	var now := {}
	for id in snapshot["enacted_law_ids"]:
		now[String(id)] = true
	var seen := _laws_seen
	var news := _laws_baselined
	_laws_seen = now
	_laws_baselined = true
	if not news:
		return
	for id: String in now:
		if not seen.has(id) and not _quiet_vote:
			_sfx_cue("law_passed")


## A new result sounds the election; election night (stage/features) shows the
## count. The first snapshot only sets the baseline: loading a save must not
## replay an old count.
func _notice_election() -> void:
	var elections: Array = snapshot.get("history", {}).get("elections", [])
	var seen := _elections_seen
	_elections_seen = elections.size()
	if seen >= 0 and elections.size() > seen:
		_sfx_cue("election_result")

## A cue with no sound behind it (law_passed, election_result and campaign_end
## until real ones are chosen) is silent and logs nothing.
func _sfx_cue(cue: String) -> void:
	sfx_cued.emit(cue)
	if _sfx != null and _sfx.has_method(cue):
		_sfx.call(cue)


func _sfx_result(result: Dictionary, resolve_vote: bool = false) -> void:
	if not bool(result.get("ok", false)):
		_sfx_cue("deny")
		return
	if resolve_vote and not bool(result.get("passed", false)):
		_sfx_cue("deny")
	else:
		_sfx_cue("confirm")

func _percent(row: Dictionary, key: String) -> String:
	return "%.1f%%" % (float(row[key]) * 100.0) if row.has(key) else "—"


## Thousands separators, no decimals. The snapshot carries raw floats
## (12070.3321872016) and a treasury figure printed to 13 decimal places is
## noise, not information.
func _money(value: Variant) -> String:
	var whole := int(round(float(value)))
	var sign_text := "-" if whole < 0 else ""
	var digits := str(absi(whole))
	var out := ""
	for i in digits.length():
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits[i]
	return sign_text + out


## Trend is sampled per turn, never per repaint — otherwise an idle redraw
## compares a value with itself and every glyph reads "steady".
func _trend_for(key: String, value: float, date_text: String) -> int:
	if date_text != _trend_date:
		_trend_previous = _trend_current.duplicate()
		_trend_date = date_text
		_trend_current.clear()
	_trend_current[key] = value
	if not _trend_previous.has(key):
		return 0
	var delta: float = value - float(_trend_previous[key])
	if absf(delta) < 0.0005:
		return 0
	return 1 if delta > 0.0 else -1


func _vitals_box() -> VBoxContainer:
	return find_child("Vitals") as VBoxContainer


func _seat_strip() -> SeatStrip:
	var box := find_child("Assembly") as VBoxContainer
	if _seats == null or not is_instance_valid(_seats):
		_seats = SeatStrip.new()
		_seats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(_seats)
	return _seats


## Rows are built once and then only updated, so the panel never reflows
## as figures change (the dashboard's standing rule).
func _vital_row(key: String) -> StatBar:
	if _vital_rows.has(key) and is_instance_valid(_vital_rows[key]):
		return _vital_rows[key]
	var row := StatBar.new()
	row.rank = VITAL_RANKS.get(key, StatBar.Rank.PLAIN)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.tooltip_text = VITAL_TERMS.get(key, "")
	_vitals_box().add_child(row)
	_vital_rows[key] = row
	_rank_vital(row, _is_compact())
	return row


## A lead figure is larger wide; at 720 every row keeps the height it had, and
## the quiet ones give up two pixels for the word above them.
func _rank_vital(row: StatBar, compact: bool) -> void:
	row.lead_px = 18 if compact else 24
	row.row_h = (20.0 if row.rank == StatBar.Rank.QUIET else 22.0) if compact else (32.0 if row.rank == StatBar.Rank.LEAD else 22.0)
	row.custom_minimum_size.y = row.row_h
	row.queue_redraw()


## Where a reading stops being ordinary and where it is alarming (unemployment as in the region dossier).
const RISK := {"unemployment": [0.10, 0.20], "inflation": [0.05, 0.09], "debt": [0.60, 0.90]}


func _vital_rule() -> void:
	var rule := HSeparator.new()
	_vitals_box().add_child(rule)


func _refresh_vitals(player: Dictionary, economy: Dictionary, headline: Dictionary) -> void:
	var date_text := str(snapshot.get("date", {}).get("text", ""))
	var first_build := _vital_rows.is_empty()

	# Bounded, higher-is-better readings get a meter. Everything else gets a
	# figure and a trend glyph — a bar for debt or inflation would imply a
	# full bar is good (dashboard conventions).
	var stability := float(headline.get("value", 0.0))
	find_child("StabilityLabel").add_theme_color_override("font_color", UiPalette.good_scale(stability))
	_vital_row("stability").set_meter("Stability", stability,
		"%.0f%%" % (stability * 100.0), UiPalette.good_scale(stability))

	var approval := float(player.get("approval", 0.0))
	_vital_row("approval").set_meter("Approval", approval,
		"%.1f%%" % (approval * 100.0), UiPalette.good_scale(approval))
	var breakdowns: Dictionary = snapshot.get("breakdowns", {})
	_vital_row("stability").tooltip_text = BreakdownText.tooltip(VITAL_TERMS["stability"], stability, breakdowns.get("stability", {}))
	_vital_row("approval").tooltip_text = BreakdownText.tooltip(VITAL_TERMS["approval"], approval, breakdowns.get("approval", {}))

	if first_build:
		_vital_rule()

	# Political capital is in the header's pools; the column does not repeat it.

	var growth := float(economy.get("growth", 0.0))
	_vital_row("growth").set_figure("Growth", _percent(economy, "growth"),
		_trend_for("growth", growth, date_text))
	_vital_row("growth").figure_color = UiPalette.GOOD if growth >= 0.0 else UiPalette.BAD

	for metric in [["Unemployment", "unemployment"], ["Inflation", "inflation"], ["Debt / GDP", "debt"]]:
		var amount := float(economy.get(metric[1], 0.0))
		_vital_row(metric[1]).set_figure(metric[0], _percent(economy, metric[1]),
			_trend_for(metric[1], amount, date_text), true)
		_vital_row(metric[1]).figure_color = UiPalette.risk_scale(amount, RISK[metric[1]][0], RISK[metric[1]][1])

	if first_build:
		_vital_rule()

	var revenue := float(economy.get("revenue", 0.0))
	var expenditure := float(economy.get("expenditure", 0.0))
	_vital_row("revenue").set_figure("Revenue", "%s M" % _money(revenue),
		_trend_for("revenue", revenue, date_text))
	_vital_row("expenditure").set_figure("Expenditure", "%s M" % _money(expenditure),
		_trend_for("expenditure", expenditure, date_text), true)
	for key in ["revenue", "expenditure"]:
		_vital_row(key).figure_color = UiPalette.hue("COIN")
	var balance := revenue - expenditure
	var balance_row := _vital_row("balance")
	balance_row.set_figure("Balance", "%s%s M" % ["+" if balance >= 0.0 else "", _money(balance)],
		_trend_for("balance", balance, date_text))
	balance_row.figure_color = UiPalette.GOOD if balance >= 0.0 else UiPalette.BAD  # as the Budget desk colours it

## Figures are a list (one line each, clipped); a refusal reason is
## prose (wrapping, its own case).
func _set_programme_status(text: String, is_list: bool) -> void:
	var label: Label = %RegionBrief.find_child("ProgrammeStatus")
	# A long refusal reason must not grow the brief (the soak caught it in
	# month 10). Cap the text, not the label: max_lines_visible on this
	# wrapping label hangs the layout pass (test_desk_layout).
	if text.length() > PROGRAMME_STATUS_CHARS:
		text = text.left(PROGRAMME_STATUS_CHARS - 1) + "…"
	if label.text != text:
		label.text = text
	# Only on a change, and deferred: each of these re-lays the brief out from
	# inside the layout pass that refreshes this label, which hung the frame.
	if (label.autowrap_mode == TextServer.AUTOWRAP_OFF) != is_list:
		label.set_deferred("autowrap_mode", TextServer.AUTOWRAP_OFF if is_list else TextServer.AUTOWRAP_WORD_SMART)
		label.set_deferred("clip_text", is_list)
		label.set_deferred("text_overrun_behavior", TextServer.OVERRUN_TRIM_ELLIPSIS if is_list else TextServer.OVERRUN_NO_TRIMMING)


## The parties the programme in view helps (Awaiting 9a), under its status, in a
## box three lines tall that clips anything longer, so the brief never changes
## size; the whole sentence is its hover.
func _set_parties_line(sentence: String) -> void:
	var box: Control = %RegionBrief.find_child("PartiesBox")
	box.find_child("ProgrammeParties").text = sentence
	box.tooltip_text = "" if sentence.is_empty() else sentence + "\nThe programme's hover shows how far each one moves."
	_fit_parties_box()


## At 720 the brief has no room for it beside a refusal's reason (up to five
## lines), which takes its place: the box is there only while it has a line.
## Above 850 it is always there, and the Details scroll gives up its floor for it.
func _fit_parties_box() -> void:
	var box: Control = %RegionBrief.find_child("PartiesBox")
	box.custom_minimum_size.y = 54.0 if not _is_compact() or box.find_child("ProgrammeParties").text != "" else 0.0


func _parties_sentence(program_id: String, region: Dictionary) -> String:
	return ProgrammeParties.sentence(ProgrammeParties.of(program_id, region, snapshot.get("factions", [])))


## What a pressure figure means, on the same bands as its colour.
static func pressure_word(pressure: float) -> String:
	return "critical" if pressure >= 0.6 else ("tense" if pressure >= 0.3 else "calm")


## The figures' one line while a programme runs at 720: the name and the monthly
## cost need the other two, so the pressure word and reach wait for the dossier.
static func compact_running_status(region: Dictionary) -> String:
	return "Pressure %.0f%% · Jobless %.1f%%" % [float(region.get("pressure", 0.0)) * 100.0, float(region.get("unemployment", 0.0)) * 100.0]


func _compact_region_status(region: Dictionary) -> String:
	return "Pressure %.0f%%, %s\nJobless %.1f%% · Reach %.0f%%" % [
		float(region.get("pressure", 0.0)) * 100.0, pressure_word(float(region.get("pressure", 0.0))),
		float(region.get("unemployment", 0.0)) * 100.0,
		float(region.get("state_reach", 0.0)) * 100.0,
	]

func _lines(rows: Array, empty_text: String) -> String:
	var lines: Array[String] = []
	for row in rows:
		lines.append(str(row))
	return "\n\n".join(lines) if not lines.is_empty() else empty_text


## Every desk closes through here before another opens, so two can never be
## open at once (the record used to stay open under the budget).
func _close_all_desks() -> void:
	_desk = ""


func _open_desk_name() -> String:
	return "legislation" if _desk == "opposition" else _desk


## A budget draft that has not been tabled is the one thing a desk change can
## throw away, so leaving it asks.
func _may_leave_desk() -> bool:
	if not (_budget_open and _budget.has_draft()):
		return true
	var prompt := ConfirmPrompt.ask(self, "Discard the spending level draft?",
		"You've moved the spending level but haven't tabled it, and leaving the desk throws the change away.",
		[["discard", "Discard draft"], ["stay", "Keep editing"]])
	var choice: String = await prompt.chosen
	return choice == "discard"


## Header destinations switch desks directly; the open desk's own button
## closes it.
func _go_to_desk(desk: String) -> void:
	var already := _open_desk_name() == desk
	if not await _may_leave_desk():
		return
	if already:
		_sfx_cue("navigation")
		_close_all_desks()
		_budget.reset_draft()
		_resize_layout()
		return
	match desk:
		"budget":
			_open_budget()
		"legislation":
			_open_legislation()
		"diplomacy":
			_open_diplomacy()
		"records":
			_open_records()
		"world":
			_open_world()
		"cabinet":
			_open_cabinet()


## A commitment's lever (TrailObstacles) or a Find result: the desk opened on
## its target. "region" is no desk: it opens that region's dossier on the map
## (S2-5); "cabinet" selects the portfolio, "legislation" the law and
## "diplomacy" the country.
func _on_trail_lever(desk: String, target: String) -> void:
	if desk == "region":
		if target == "" or not await _may_leave_desk():
			return
		if _scope != "ardenia":
			_set_scope("ardenia")
		_select_region(target)
		%ArdeniaMap.select_region(target)
		_open_region_panel()
		return
	if _open_desk_name() != desk:
		await _go_to_desk(desk)
	if target == "" or _open_desk_name() != desk:
		return
	match desk:
		"cabinet":
			_cabinet.select(target)
		"diplomacy":
			_selected_country_id = target
			_refresh_diplomacy()
		"legislation":
			if _legislation_open:  # out of office this desk is the opposition's
				_legislation.show_law(target)


func _request_close_desk() -> void:
	if await _may_leave_desk():
		_close_open_desk()


func _open_budget() -> void:
	if snapshot.is_empty() or _fatal:
		return
	_sfx_cue("navigation")
	_close_all_desks()
	_budget_open = true
	_budget.reset_draft()
	_resize_layout()


## U2 kept this name for its callers (scripts/tests/vertical_slice_test.gd).
func _reset_budget_draft() -> void:
	_budget.reset_draft()


func _close_budget() -> void:
	_sfx_cue("navigation")
	_budget_open = false
	_resize_layout()


func _open_legislation() -> void:
	if snapshot.is_empty() or _fatal:
		return
	if not _in_government():
		_open_opposition()
		return
	_sfx_cue("navigation")
	_close_all_desks()
	_legislation_open = true
	_bill_preview.clear()
	# A fresh visit starts with no stale message (review 18 Nov, U3).
	_set_legislation_status("")
	_resize_layout()


func _open_diplomacy() -> void:
	if snapshot.is_empty() or _fatal:
		return
	_sfx_cue("navigation")
	_close_all_desks()
	_diplomacy_open = true
	_set_diplomacy_status("")
	_resize_layout()


func _close_diplomacy() -> void:
	_sfx_cue("navigation")
	_diplomacy_open = false
	_resize_layout()


# --- the record (history charts) ----------------------------------------

func _open_world() -> void:
	if snapshot.is_empty() or _fatal:
		return
	_sfx_cue("navigation")
	_close_all_desks()
	_world_open = true
	_refresh_world_desk()
	_resize_layout()


func _open_records() -> void:
	if snapshot.is_empty() or _fatal:
		return
	_sfx_cue("navigation")
	_close_all_desks()
	_records_open = true
	# Each visit opens on Commitments; the view keeps no state of its own.
	_records_view.select(0)
	_show_records_view()
	_refresh_records()
	_resize_layout()


func _open_cabinet() -> void:
	if snapshot.is_empty() or _fatal:
		return
	_sfx_cue("navigation")
	_close_all_desks()
	_cabinet_open = true
	_refresh_cabinet()
	_resize_layout()


func _issue_shortlist(portfolio: String) -> void:
	_cabinet_result(_game.issue_cabinet_shortlist(portfolio))


func _appoint_minister(portfolio: String, candidate_id: String, favour_wing_id: String) -> void:
	_cabinet_result(_game.appoint_minister(portfolio, candidate_id, favour_wing_id))


var _task_window: MinisterTaskBox


## A minister's standing task: the engine answers, the desk shows its word beside the task.
func _set_minister_task(portfolio: String, task_id: String, target: String) -> void:
	var result: Dictionary = _game.set_minister_task(portfolio, task_id, target)
	_flush_snapshot()
	if result.has("snapshot"):
		apply_snapshot(result["snapshot"])
	_refresh_cabinet()
	_sfx_result(result)
	var word := String(result.get("message", "")) if result.get("ok", false) else String(result.get("error", ""))
	word = word if word != "" else "The task is ended."
	_cabinet.set_task_status(word)
	if _task_window != null and is_instance_valid(_task_window) and _task_window.is_inside_tree():
		_task_window.show_post(_cabinet.post(portfolio))
		_task_window.set_status(word)


## Where the desk has no room for the task under the file, the same box in a window.
func _open_minister_task(portfolio: String) -> void:
	if Overlay.any_open(get_tree()):
		return
	_sfx_cue("navigation")
	_task_window = MinisterTaskBox.open_window(self, _cabinet.post(portfolio), _cabinet.task_targets())
	_task_window.task_requested.connect(_set_minister_task)


## What a minister's task can be aimed at, by the engine's kinds.
func _task_targets() -> Dictionary:
	return {
		"region": (snapshot.get("regions", []) as Array).map(func(r: Dictionary) -> Array: return [String(r.get("id", "")), String(r.get("name", ""))]),
		"ministry": (snapshot.get("cabinet", {}).get("portfolios", []) as Array).map(func(p: Dictionary) -> Array: return [String(p.get("portfolio", "")), PortfolioName.of(p.get("portfolio", ""))]),
		"country": (snapshot.get("diplomacy", []) as Array).map(func(c: Dictionary) -> Array: return [String(c.get("id", "")), String(c.get("name", ""))])}


func _refresh_cabinet() -> void:
	_cabinet.set_task_targets(_task_targets())
	_cabinet.refresh(snapshot.get("cabinet", {}), snapshot.get("factions", []), _is_compact(), _ministry_loads(), snapshot.get("domestic", {}).get("counterparts", []))


func _cabinet_result(result: Dictionary) -> void:
	_flush_snapshot()
	if result.has("snapshot"):
		apply_snapshot(result["snapshot"])
	_refresh_cabinet()
	_sfx_result(result)
	if not result.get("ok", false):
		_cabinet.set_status(String(result.get("error", "")))
		_notice.say("Refused: %s" % result.get("error", "unknown error"), true)
	else:
		_notice.say(String(result.get("message", "Done")))


## The Record desk opened on one commitment (the law desk's "Commitment" link).
func _open_records_at(trail_id: int) -> void:
	_open_records()
	_trail_list.open(trail_id)


func _close_records() -> void:
	_sfx_cue("navigation")
	_records_open = false
	_resize_layout()


## Charts are built once and then re-fed, so opening the panel does not
## rebuild the scene tree every time.
func _chart(key: String, title: String, height: int) -> PixelChart:
	if _charts.has(key) and is_instance_valid(_charts[key]):
		return _charts[key]
	var body := %RecordsPanel.find_child("RecordsBody")
	# The first chart has the body's width; the rest sit two abreast under it.
	if not _charts.is_empty():
		var grid := body.get_node_or_null("ChartGrid") as GridContainer
		if grid == null:
			grid = GridContainer.new()
			grid.name = "ChartGrid"
			grid.add_theme_constant_override("h_separation", 16)
			grid.add_theme_constant_override("v_separation", 14)
			body.add_child(grid)
		body = grid
	var cell := VBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(cell)
	body = cell
	var heading := Label.new()
	heading.text = title
	heading.clip_text = true
	heading.theme_type_variation = &"Section"
	if _charts.has("standing"):
		heading.add_theme_color_override("font_color", UiPalette.TEXT_DIM)
	body.add_child(heading)
	var chart := PixelChart.new()
	chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chart.custom_minimum_size.y = height
	body.add_child(chart)
	_charts[key] = chart
	return chart


## Commitments shows everything the body held before L5; Plan and course
## shows only its own view.
func _show_records_view() -> void:
	var plan := _records_view.selected == 1
	for child in %RecordsPanel.find_child("RecordsBody").get_children():
		if child != _records_view:
			(child as Control).visible = (child == _plan_course) == plan
	if plan:
		_plan_course.refresh(snapshot)


func _refresh_records() -> void:
	_plan_course.refresh(snapshot)
	_trail_list.refresh(snapshot.get("trail", {}), _is_compact())
	var history: Dictionary = snapshot.get("history", {})
	var economy: Array = history.get("economy", [])
	var budgets: Array = history.get("budgets", [])
	var elections: Array = history.get("elections", [])

	%RecordsPanel.find_child("Intro").text = record_lead(economy)
	# How the government stands leads the Record, so its chart is first and tallest.
	var approval: Array = []
	var stability: Array = []
	var months: Array = []
	for row in economy:
		approval.append(float(row.get("approval", 0.0)) * 100.0)
		stability.append(float(row.get("stability", 0.0)) * 100.0)
		months.append("%s" % row.get("year", ""))
	_chart("standing", "APPROVAL AND STABILITY  /  PER MONTH", 220).plot_lines([
		{"name": "Approval", "color": UiPalette.GOLD, "points": approval},
		{"name": "Stability", "color": UiPalette.GOOD, "points": stability},
	], months, "%.0f%%")

	# Growth and inflation share an axis: both are rates, and reading them
	# against each other is the point.
	var growth: Array = []
	var inflation: Array = []
	for row in economy:
		growth.append(float(row.get("growth", 0.0)) * 100.0)
		inflation.append(float(row.get("inflation", 0.0)) * 100.0)
	_chart("growth", "GROWTH AND INFLATION  /  PER MONTH", 150).plot_lines([
		{"name": "Growth", "color": UiPalette.GOOD, "points": growth},
		{"name": "Inflation", "color": UiPalette.WARN, "points": inflation},
	], months, "%.1f%%")

	var unemployment: Array = []
	var debt: Array = []
	for row in economy:
		unemployment.append(float(row.get("unemployment", 0.0)) * 100.0)
		debt.append(float(row.get("debt", 0.0)) * 100.0)
	_chart("burden", "UNEMPLOYMENT AND DEBT  /  PER MONTH", 150).plot_lines([
		{"name": "Unemployment", "color": UiPalette.PARTY[1], "points": unemployment},
		{"name": "Debt / GDP", "color": UiPalette.BAD, "points": debt},
	], months, "%.0f%%")

	# Budgets: the balance per year, so a run of deficits is one picture.
	var balances: Array = []
	var years: Array = []
	for row in budgets:
		balances.append(float(row.get("balance", 0.0)))
		years.append(str(row.get("year", "")))
	_chart("budget", "BUDGET BALANCE  /  PER YEAR  (M)", 150).plot_bars(balances, years, "%.0f")

	_refresh_election_charts(elections)
	var body: Node = %RecordsPanel.find_child("RecordsBody")
	(body.get_node("ChartGrid") as GridContainer).columns = 1 if _is_compact() else 2
	# Commitments head the desk once there are any; an empty list waits below the charts.
	var trail: Dictionary = snapshot.get("trail", {})
	var none: bool = trail.get("open", []).is_empty() and trail.get("settled", []).is_empty()
	body.move_child(_trail_list, -1 if none else 0)


## The Record in a sentence: where approval stands and how far it has come since
## the first month on file.
static func record_lead(economy: Array) -> String:
	if economy.size() < 2:
		return "The record starts with your first month."
	var first: Dictionary = economy[0]
	var now := float((economy[-1] as Dictionary).get("approval", 0.0)) * 100.0
	var moved := now - float(first.get("approval", 0.0)) * 100.0
	var since := "%s %d" % [Press.MONTHS[clampi(int(first.get("month", 1)), 1, 12) - 1], int(first.get("year", 0))]
	if absf(moved) < 0.05:
		return "Approval is %.1f%%, where it was in %s." % [now, since]
	return "Approval is %.1f%%, %s %.1f points since %s." % [now, "up" if moved > 0.0 else "down", absf(moved), since]


func _refresh_election_charts(elections: Array) -> void:
	var turnout: Array = []
	var labels: Array = []
	for row in elections:
		turnout.append(float(row.get("turnout", 0.0)) * 100.0)
		labels.append(str(row.get("year", "")))
	_chart("turnout", "TURNOUT  /  PER ELECTION", 130).plot_lines([
		{"name": "Turnout", "color": UiPalette.GOLD, "points": turnout},
	], labels, "%.0f%%")

	# One line per party that has ever stood, in its assembly colour, so the
	# chart and the chamber agree.
	var names := {}
	var hexes := {}
	for faction in snapshot.get("factions", []):
		names[String(faction.get("id", ""))] = String(faction.get("name", ""))
		hexes[String(faction.get("id", ""))] = String(faction.get("color", ""))
	var ordered: Array = []
	for faction in snapshot.get("factions", []):
		ordered.append(String(faction.get("color", "")))
	var colors := UiPalette.party_colors(ordered)
	var index := 0
	var series: Array = []
	for faction in snapshot.get("factions", []):
		var id := String(faction.get("id", ""))
		var points: Array = []
		for row in elections:
			var shares: Dictionary = row.get("vote_share", {})
			points.append(float(shares.get(id, 0.0)) * 100.0)
		if not points.is_empty():
			series.append({"name": names.get(id, id), "color": colors[index], "points": points})
		index += 1
	_chart("shares", "VOTE SHARE  /  PER ELECTION", 150).plot_lines(series, labels, "%.0f%%")


# --- the region dossier -------------------------------------------------

func _open_region_panel() -> void:
	if snapshot.is_empty() or _fatal or selected_region_id.is_empty():
		return
	_sfx_cue("navigation")
	_close_all_desks()
	_region_panel_open = true
	_refresh_region_panel()
	_resize_layout()


func _close_region_panel() -> void:
	_sfx_cue("navigation")
	_region_panel_open = false
	_resize_layout()


func _selected_region_row() -> Dictionary:
	for row in snapshot.get("regions", []):
		if String(row.get("id", "")) == selected_region_id:
			return row
	return {}


## The dossier's town picture: full height wide, a strip at 720 so the page fits.
func _fit_region_picture(compact: bool) -> void:
	var picture: Control = %RegionPanel.find_child("Picture")
	# 368 high (and the scroll 176): at 400 and 190 the dossier ran past the page at 1080 and pushed the screen up.
	picture.custom_minimum_size.y = 152 if compact else 368
	if _region_view != null and is_instance_valid(_region_view):
		_region_view.custom_minimum_size.y = 152 if compact else 300


func _refresh_region_panel() -> void:
	var region := _selected_region_row()
	if region.is_empty():
		return
	var panel := %RegionPanel
	panel.find_child("Heading").text = String(region.get("name", "Region")).to_upper()

	if _region_view == null or not is_instance_valid(_region_view):
		_region_view = RegionView.new()
		_region_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_region_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel.find_child("Picture").add_child(_region_view)
		_fit_region_picture(_is_compact())
	_region_view.show_region(region)

	var pressure := float(region.get("pressure", 0.0))
	var unemployment := float(region.get("unemployment", 0.0))
	var reach := float(region.get("state_reach", 0.0))
	var development := float(region.get("development", 0.0))
	panel.find_child("Standing").text = _region_standing(region)
	panel.find_child("Caption").text = RegionCity.caption(region)

	var body := panel.find_child("RegionBody")
	for child in body.get_children():
		body.remove_child(child)
		if child != _security_section:
			child.queue_free()
	var rows := [
		["Development", "%.0f%%" % (development * 100.0), development, UiPalette.good_scale(development)],
		["State reach", "%.0f%%" % (reach * 100.0), reach, UiPalette.good_scale(reach)],
		["Pressure (%s)" % pressure_word(pressure), "%.0f%%" % (pressure * 100.0), pressure, UiPalette.risk_scale(pressure, 0.3, 0.6)],
		["Unemployment", "%.1f%%" % (unemployment * 100.0), unemployment, UiPalette.risk_scale(unemployment, 0.1, 0.2)],
	]
	for row in rows:
		var bar := StatBar.new()
		# One table: the bars start at one edge and each figure stands beside its bar.
		bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		bar.custom_minimum_size.x = 380
		bar.label_column = 190
		bar.figure_beside = true
		body.add_child(bar)
		bar.set_meter(row[0], row[2], row[1], row[3])

	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.theme_type_variation = &"Muted"
	var program: Variant = region.get("active_program")
	if program is Dictionary:
		note.text = "%s — month %d of %d, %.0f M a month." % [
			program.get("name", "Programme"), int(program.get("months_active", 0)) + 1,
			int(program.get("duration", 0)), float(program.get("monthly_cost", 0.0))]
		var helps := _parties_sentence(String(program.get("program_id", "")), region)
		if not helps.is_empty():
			note.text += "\n" + helps
	else:
		note.text = "No programme running here."
	body.add_child(note)
	# What the player did here, dated (commitment trail slice 2a).
	for line in RegionHistory.lines(snapshot, region):
		var past := Label.new()
		past.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		past.theme_type_variation = &"Muted"
		past.text = line
		body.add_child(past)
	if String(region.get("id", "")) == "vetrenka":
		if not is_instance_valid(_security_section):
			_security_section = SecuritySection.new()
			_security_section.action_requested.connect(_on_security_action)
		body.add_child(_security_section)
		_security_section.apply_snapshot(snapshot.get("security", {}))
	elif is_instance_valid(_security_section):
		_security_section.queue_free()
		_security_section = null


func _on_security_action(kind: String, args: Dictionary) -> void:
	var result: Dictionary = _game.security_action(kind, args)
	_flush_snapshot()
	_notice.say(String(result.get("message", result.get("error", ""))), not result.get("ok", false))


## One line on how the place is doing, in plain words.
func _region_standing(region: Dictionary) -> String:
	if String(region.get("control", "full")) == "separatist":
		return "Outside the government's administration."
	var pressure := float(region.get("pressure", 0.0))
	var development := float(region.get("development", 0.0))
	if bool(region.get("civil_war", false)):
		return "In open conflict."
	if pressure > 0.6:
		return "Close to losing patience."
	if pressure > 0.35:
		return "Restless, and watching."
	if development > 0.65:
		return "Prosperous and quiet."
	return "Getting by."


func _on_country_selected(index: int) -> void:
	var choice: OptionButton = %DiplomacyPanel.find_child("CountryChoice")
	_selected_country_id = str(choice.get_item_metadata(index))
	_sfx_cue("selection")
	_refresh_diplomacy()


static func _first_country_index(choice: OptionButton) -> int:
	for i in choice.item_count:
		if i > 0 and choice.is_item_separator(i - 1):
			return i
	return 0


## An orientation row opens its target with the next step ready.
func _open_target(id: String) -> void:
	_selected_country_id = id
	_refresh_diplomacy()
	_initiatives.focus_next_step()


func _refresh_diplomacy() -> void:
	_escalation.show_model(snapshot.get("escalation", {}))
	_place_escalation()
	_refresh_orientation()
	var rows: Array = snapshot.get("diplomacy", [])
	var panel = %DiplomacyPanel
	var choice: OptionButton = panel.find_child("CountryChoice")
	choice.clear()
	var selected: Dictionary = {}
	var target: Dictionary = {}
	for row in snapshot.get("initiatives", {}).get("targets", []):
		choice.add_icon_item(FlagView.texture(str(row.get("id", ""))), str(row.get("name", "")))
		choice.set_item_metadata(choice.item_count - 1, str(row.get("id", "")))
		if str(row.get("id", "")) == _selected_country_id:
			target = row
			choice.select(choice.item_count - 1)
	if choice.item_count > 0:
		choice.add_separator()
	for row in rows:
		choice.add_icon_item(FlagView.texture(str(row.get("id", ""))), "%s — %s" % [row.get("name", ""), row.get("status", "")])
		choice.set_item_metadata(choice.item_count - 1, str(row.get("id", "")))
		if str(row.get("id", "")) == _selected_country_id:
			selected = row
			choice.select(choice.item_count - 1)
	if selected.is_empty() and target.is_empty() and not rows.is_empty():
		selected = rows[0]
		_selected_country_id = str(selected.get("id", ""))
		choice.select(_first_country_index(choice))
	var held: Array = (snapshot.get("foreign", {}).get("steps", []) as Array).filter(func(s: Dictionary) -> bool: return bool(s.get("held", false)))
	_initiatives.refresh(snapshot.get("initiatives", {}), _selected_country_id, held)
	if not target.is_empty():
		_flag_beside(panel.find_child("CountryStanding"), "CountryFlag", str(target.get("id", "")), 5.0)
		panel.find_child("CountryStanding").text = str(target.get("name", "")).to_upper()
		panel.find_child("CountryDetail").text = ""
		return
	if selected.is_empty():
		panel.find_child("CountryStanding").text = "No foreign relations are known."
		panel.find_child("CountryDetail").text = ""
		return
	_flag_beside(panel.find_child("CountryStanding"), "CountryFlag", str(selected.get("id", "")), 5.0)
	panel.find_child("CountryStanding").text = "%s / %s (%+.2f)" % [
		str(selected.get("name", "")).to_upper(), selected.get("status", ""), float(selected.get("score", 0.0))]
	var lines: Array[String] = []
	lines.append("Government: %s" % str(selected.get("regime", "")).replace("_", " "))
	lines.append("Trade: %.0f M a year%s" % [float(selected.get("trade", 0.0)), " — under your sanctions" if selected.get("sanctioned", false) else ""])
	if selected.get("in_civil_war", false):
		lines.append("At war with itself.")
	var treaty_names: Array[String] = []
	for tr in selected.get("treaties", []):
		treaty_names.append("%s (%s)" % [tr.get("name", ""), OptionPreview.months(int(tr.get("months", 0)))])
	lines.append("Treaties: %s" % (", ".join(treaty_names) if not treaty_names.is_empty() else "none"))
	panel.find_child("CountryDetail").text = "\n".join(lines)


func _start_initiative(kind: String, country_id: String, terms: String) -> void:
	if _game == null:
		return
	var result: Dictionary = _game.start_initiative(kind, country_id, terms)
	_flush_snapshot()
	_sfx_result(result)
	# The desk's status line is off screen when the world map's brief asked.
	_notice.say(String(result.get("message", result.get("error", ""))), not result.get("ok", false))
	if not result.get("ok", false):
		_set_diplomacy_status("REFUSED / %s" % result.get("error", "Unknown error"))
		return
	ui_event.emit("diplomacy_acted", "")
	_set_diplomacy_status(str(result.get("message", "")))


func _cancel_initiative(initiative_id: String) -> void:
	if _game == null:
		return
	var result: Dictionary = _game.cancel_initiative(initiative_id)
	_flush_snapshot()
	_sfx_result(result)
	_set_diplomacy_status(str(result.get("message", result.get("error", ""))))


## A flag shown just above `anchor`, created on first use and reused after.
func _flag_beside(anchor: Control, flag_name: String, id: String, cell: float) -> void:
	var flag: FlagView = anchor.get_parent().get_node_or_null(flag_name)
	if flag == null:
		flag = FlagView.new()
		flag.name = flag_name
		anchor.get_parent().add_child(flag)
		anchor.get_parent().move_child(flag, anchor.get_index())
	flag.cell = cell
	flag.country_id = id
	flag.visible = FlagView.has_flag(id)


func _set_diplomacy_status(text: String) -> void:
	%DiplomacyPanel.find_child("DiplomacyStatus").text = text


## A 0-1 model share in the player's words.
static func _degree(share: float) -> String:
	if share < 0.05:
		return "none"
	if share < 0.3:
		return "low"
	return "moderate" if share < 0.6 else "high"


func _refresh_orientation() -> void:
	var foreign: Dictionary = snapshot.get("foreign", {})
	var panel = %DiplomacyPanel
	OrientationRows.fill(panel.find_child("OrientationPowers"), foreign.get("powers", []), _degree, _open_target)
	panel.find_child("OrientationReviews").text = _isf_line(foreign.get("isf", {}), foreign)


static func _deadline_words(row: Dictionary) -> String:
	if row.has("days_left"):
		var days := int(row["days_left"])
		if days <= 0:
			return "decide today or it is decided for you"
		return "decide within %d day%s" % [days, "" if days == 1 else "s"]
	var months := int(row.get("months_left", 0))
	if months <= 0:
		return "decide this month or it is decided for you"
	return "decide within %d month%s" % [months, "" if months == 1 else "s"]


static func _isf_line(isf: Dictionary, foreign: Dictionary) -> String:
	if isf.is_empty():
		return ""
	return "The ISF has held %d of %d reviews: %d passed, %d failed.%s Next it wants a deficit under %.1f%% and inflation under %.1f%%%s.\nThe Concert wants budget discipline: %d of %d months so far." % [
		int(isf.get("reviews_held", 0)), int(isf.get("reviews_total", 0)),
		int(isf.get("passed", 0)), int(isf.get("failed", 0)),
		" Its programme is suspended." if isf.get("suspended", false) else "",
		float(isf.get("deficit_target", 0.0)) * 100.0, float(isf.get("inflation_target", 0.0)) * 100.0,
		", with an independent central bank" if isf.get("bank_required", false) else "",
		int(foreign.get("western_qualifying_months", 0)), int(foreign.get("qualifying_months_needed", 0))]


func _desk_open() -> bool:
	return _desk != ""


func _set_desk(name: String, open: bool) -> void:
	if open:
		_desk = name
	elif _desk == name:
		_desk = ""


func _notice_new_situations() -> void:
	var fresh := false
	var live := {}
	for row in snapshot.get("situations", []):
		var id := _situation_arrival_key(row)
		live[id] = true
		if not _known_situations.has(id):
			fresh = true
	_known_situations = live
	if fresh:  # the every-situation stop lives in _apply_day_result (situation_arrived)
		_sfx_cue("alert")


func _situation_arrival_key(row: Dictionary) -> String:
	return "%s@%s" % [row.get("event_id", ""), row.get("arrived_turn", 0)]


func _open_situation(event_id: String) -> void:
	if snapshot.is_empty() or _fatal:
		return
	_sfx_cue("navigation")
	_close_all_desks()
	_situation_open = true
	_paused = true
	_selected_event_id = event_id
	_set_situation_status("")
	_resize_layout()


func _close_situation() -> void:
	_sfx_cue("navigation")
	_situation_open = false
	_resize_layout()


func _situation_row() -> Dictionary:
	for row in snapshot.get("situations", []):
		if str(row.get("event_id", "")) == _selected_event_id:
			return row
	return {}


func _refresh_world_desk() -> void:
	_world_desk.refresh(snapshot.get("spheres", {}))
	_world_desk.refresh_people(snapshot.get("leaders", []), snapshot.get("world_moves", []))


func _say_public_line(move_id: String, line: String) -> void:
	if _game == null:
		return
	var result: Dictionary = _game.public_line(move_id, line)
	_flush_snapshot()
	_sfx_result(result)
	_notice.say(String(result.get("message", result.get("error", ""))), not result.get("ok", false))


func _show_situation_face(panel: Control, row: Dictionary) -> void:
	var face: DossierPortrait = panel.find_child("SituationFace", true, false)
	var person := SituationLook.person(row, snapshot)
	face.visible = not person.is_empty()
	if face.visible:
		face.set_person(String(person["seed"]), SituationLook.backdrop(person, snapshot.get("factions", [])), "", String(person["gender"]))


func _refresh_situation() -> void:
	var row := _situation_row()
	var panel = %SituationPanel
	_show_situation_face(panel, row)
	var options_box: VBoxContainer = panel.find_child("Options")
	for child in options_box.get_children():
		options_box.remove_child(child)
		child.queue_free()
	if row.is_empty():
		panel.find_child("SituationTitle").text = "This situation has been settled."
		panel.find_child("SituationDescription").text = ""
		panel.find_child("SituationMeta").text = ""
		return
	panel.find_child("SituationTitle").text = str(row.get("title", "Situation"))
	panel.find_child("SituationDescription").text = str(row.get("description", ""))
	var deadline := _deadline_words(row)
	var meta := "%s · %s" % [str(row.get("category", "")), deadline]
	var country := str(row.get("target_country", ""))
	if str(row.get("leader_name", "")) != "":
		meta += " · from %s%s" % [row["leader_name"], ", " + country if country != "" else ""]
	elif country != "":
		meta += " · concerns %s" % country
	panel.find_child("SituationMeta").text = meta
	panel.find_child("SituationMeta").add_theme_color_override("font_color", UiPalette.BAD if int(row.get("days_left", 99)) <= 3 else UiPalette.WARN)  # it wants an answer
	var compact := _is_compact()
	# The question is what the screen is for: larger than the answers' effects, wide.
	var asked := panel.find_child("SituationDescription") as Label
	ReadingText.rebase(asked, 16 if compact else 20)
	asked.add_theme_color_override("font_color", UiPalette.TEXT)
	(panel.find_child("SituationFace", true, false) as Control).custom_minimum_size = SITUATION_FACE_COMPACT if compact else SITUATION_FACE
	var lapse: EffectText = panel.find_child("SituationDefault", true, false)
	lapse.show_effects("", [])
	lapse.tooltip_text = ""
	for option in row.get("options", []):
		if option.get("is_default", false):
			var told := situation_lapse_parts(option, compact)
			lapse.show_effects(String(told["head"]), told["parts"])
			lapse.tooltip_text = situation_lapse(option, false)
	var title := panel.find_child("SituationTitle") as Label
	title.remove_theme_font_size_override("font_size")
	if compact:
		title.add_theme_font_size_override("font_size", SITUATION_TITLE_COMPACT)
	options_box.add_theme_constant_override("separation", 6 if compact else 12)
	(panel.find_child("SituationBody") as Control).add_theme_constant_override("separation", 4 if compact else 10)
	var lines := 0 if compact else 1
	if not compact:
		for option in row.get("options", []):
			var told := EffectText.SEP.join(PackedStringArray(situation_trade_off_parts(option, false).map(func(p: Dictionary) -> String: return String(p["text"]))))
			lines = maxi(lines, ceili(told.length() / float(ANSWER_LINE_CHARS)))
	for option in row.get("options", []):
		options_box.add_child(_situation_option_card(option, compact, lines))


## One option: a short verb and its cost on the button, then its main trade-off
## on one trimmed line; the description and every effect are on hover.
## With room, every effect whole on `lines` lines, the same for each card.
func _situation_option_card(option: Dictionary, compact: bool, lines := 0) -> Control:
	var card := VBoxContainer.new()
	card.name = "OptionCard"
	card.add_theme_constant_override("separation", 0)
	var button := Button.new()
	button.name = "OptionButton"
	button.custom_minimum_size = Vector2(0, 32 if compact else 40)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Words start at the left, over trade-off lines that do (review 18 Nov, U7).
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var label := str(option.get("label", ""))
	var price := CostLabel.text(option)
	if price != "":
		label += "   · " + price
	button.text = label
	button.set_meta("answer", 17 if compact else 21)
	button.disabled = not option.get("eligible", false)
	EffectTooltip.attach(button, str(option.get("label", option.get("title", ""))),
		str(option["disabled_reason"] if option.get("disabled_reason", "") != "" else option.get("description", "")), rows_with_record_rule(option))
	button.pressed.connect(_choose_situation_option.bind(str(option.get("id", ""))))
	card.add_child(button)
	# Item 2: the gist's effects each in their colour, cut with an ellipsis on one line.
	var line := EffectText.new()
	line.name = "OptionTradeOff"
	line.set_meta("keep_case", true)
	line.one_line = compact
	if lines > 0:
		line.max_lines_visible = lines
	line.add_theme_color_override("default_color", UiPalette.TEXT_DIM)
	line.custom_minimum_size.y = 22
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.mouse_filter = Control.MOUSE_FILTER_STOP
	line.show_effects("", situation_trade_off_parts(option, compact))
	var full := PackedStringArray([str(option.get("description", ""))])
	full.append_array(PackedStringArray(option.get("preview", [])))
	if str(option.get("disabled_reason", "")) != "":
		full.append(str(option["disabled_reason"]))
	line.tooltip_text = "\n".join(full)
	card.add_child(line)
	var plate := PanelContainer.new()
	plate.name = "OptionPlate"
	var edge := StyleBoxFlat.new()
	edge.bg_color = UiPalette.WINDOW
	edge.border_color = UiPalette.EDGE
	edge.set_border_width_all(1)
	edge.set_content_margin_all(4.0 if compact else 10.0)
	edge.content_margin_left = 10.0
	plate.add_theme_stylebox_override("panel", edge)
	plate.add_child(card)
	# The card lights under the pointer or the focus, so the whole answer reads as one thing to press.
	if not button.disabled:
		var light := func(on: bool) -> void:
			edge.border_color = UiPalette.WARN if on else UiPalette.EDGE
			edge.bg_color = UiPalette.RAISED if on else UiPalette.WINDOW
		button.mouse_entered.connect(light.bind(true))
		button.focus_entered.connect(light.bind(true))
		button.mouse_exited.connect(func() -> void: light.call(button.has_focus()))
		button.focus_exited.connect(light.bind(false))
	return plate


## An answer's or programme's effect rows, then how Records will judge it when it
## opens a record (the engine says which do).
static func rows_with_record_rule(option: Dictionary) -> Array:
	return (option.get("effects_preview", []) as Array) + ([option["record_rule"]] if option.has("record_rule") else [])


## The option's main trade-off in a line: its effects when it has any (the
## first two), else its description. `named` puts the option's name first.
## The lapse block's text: the default's name on its
## own line, then every effect; with none, its description. At 720 the
## schemer's hint takes the short form.
static func situation_lapse(option: Dictionary, compact: bool) -> String:
	var preview: Array = option.get("preview", [])
	if preview.is_empty() or str(option.get("disabled_reason", "")) != "":
		return _lapse_head(option) + situation_trade_off(option, false)
	var effects := PackedStringArray()
	for effect in preview:
		effects.append(_short_hint(str(effect)) if compact else str(effect))
	return _lapse_head(option) + " · ".join(effects)


static func _lapse_head(option: Dictionary) -> String:
	return "If you do nothing, your answer is \"%s\".\n" % str(option.get("label", ""))


## The lapse block as {head, parts}: the default's name on its own line, then
## every effect with the engine's tone (effects_preview, one row per preview
## line); with none, its description in the block's own colour.
static func situation_lapse_parts(option: Dictionary, compact: bool) -> Dictionary:
	var head := _lapse_head(option)
	var preview: Array = option.get("preview", [])
	if preview.is_empty() or str(option.get("disabled_reason", "")) != "":
		return {"head": head, "parts": [{"text": situation_trade_off(option, false), "tone": 0}]}
	var tones: Array = option.get("effects_preview", [])
	var parts: Array = []
	for i in preview.size():
		var text := _short_hint(str(preview[i])) if compact else str(preview[i])
		var tone := int((tones[i] as Dictionary).get("tone", 0)) if i < tones.size() and tones[i] is Dictionary else 0
		parts.append({"text": text, "tone": tone})
	return {"head": head, "parts": parts}


## The trade-off line as parts: every effect with its tone (`brief`: the first
## two), or the description, or why it is refused, in the line's own colour.
static func situation_trade_off_parts(option: Dictionary, brief := true) -> Array:
	var preview: Array = option.get("preview", [])
	if preview.is_empty() or str(option.get("disabled_reason", "")) != "":
		return [{"text": situation_trade_off(option, false), "tone": 0}]
	var tones: Array = option.get("effects_preview", [])
	var parts: Array = []
	for i in mini(2, preview.size()) if brief else preview.size():
		var tone := int((tones[i] as Dictionary).get("tone", 0)) if i < tones.size() and tones[i] is Dictionary else 0
		parts.append({"text": str(preview[i]), "tone": tone})
	return parts


static func _short_hint(effect: String) -> String:
	var when := RegEx.create_from_string("again in ([0-9]+ months?)[.]$").search(effect)
	if when != null and effect.begins_with("The minister is not finished"):
		return "The minister returns in %s." % when.get_string(1)
	if when != null and effect.begins_with("The minister may not be finished"):
		return "Minister may return in %s." % when.get_string(1)
	return effect


static func situation_trade_off(option: Dictionary, named: bool) -> String:
	var preview: Array = option.get("preview", [])
	var gist := " · ".join(PackedStringArray(preview.slice(0, 2))) if not preview.is_empty() else str(option.get("description", ""))
	var reason := str(option.get("disabled_reason", ""))
	if reason != "" and not named:
		gist = reason
	return "%s. %s" % [str(option.get("label", "")), gist] if named else gist


func _choose_situation_option(option_id: String) -> void:
	if _game == null or _selected_event_id.is_empty():
		return
	var result: Dictionary = _game.resolve_situation(_selected_event_id, option_id)
	_flush_snapshot()
	_sfx_result(result)
	if not result.get("ok", false):
		_set_situation_status("REFUSED / %s" % result.get("error", "Unknown error"))
		return
	_notice.say("Decided: %s" % result.get("message", ""), false, "DECIDED")
	ui_event.emit("situation_answered", _selected_event_id)
	_situation_open = false
	_resize_layout()


func _set_situation_status(text: String) -> void:
	%SituationPanel.find_child("SituationStatus").text = text


func _in_government() -> bool:
	return bool(snapshot.get("player", {}).get("in_government", true))


func _open_opposition() -> void:
	_sfx_cue("navigation")
	_close_all_desks()
	_opposition_open = true
	%OppositionPanel.set_status("")
	_resize_layout()


func _close_opposition() -> void:
	_sfx_cue("navigation")
	_opposition_open = false
	_resize_layout()


func _refresh_opposition() -> void:
	%OppositionPanel.show_model(snapshot.get("opposition", {}), snapshot.get("factions", []), snapshot.get("digest", []))
	_opposition_confidence.show_model(snapshot.get("confidence", {}), _in_government())


func _on_opposition_request(action: String, argument: String) -> void:
	if _game == null or argument == "":
		return
	var result: Dictionary
	match action:
		"respond": result = _game.respond_to_government_bill(argument)
		"pledge": result = _game.add_pledge(argument)
		"drop": result = _game.drop_pledge(argument)
		"campaign": result = _game.campaign_on_pledge(argument)
		"shadow": result = _game.appoint_shadow_minister(argument)
		"court": result = _game.court_bloc(argument)
		"call_confidence": result = _game.call_in_courted(argument, "confidence")
		"call_bill": result = _game.call_in_courted(argument, "bill")
		_: return
	_flush_snapshot()
	_sfx_result(result)
	%OppositionPanel.set_status(str(result.get("message", "")) if result.get("ok", false)
		else "REFUSED / %s" % result.get("error", "Unknown error"))
	if result.get("ok", false) and action in ["shadow", "respond"]:
		ui_event.emit("shadow_named" if action == "shadow" else "bill_responded", argument)
	_refresh_opposition()


## U2: the legislation desk lives in LegislationDeskController; these keep
## the names the app and the tests call.
func _refresh_legislation() -> void:
	_legislation.refresh(snapshot)


func _set_legislation_status(message: String) -> void:
	_legislation.set_status(message)


func _withdraw_bill() -> void:
	_legislation.withdraw()


func _close_legislation() -> void:
	_sfx_cue("navigation")
	_legislation_open = false
	_resize_layout()


## {portfolio: {load, capacity, workload}}: the engine's own figures once the
## three currencies land, derived from the ministries ledger until then.
func _ministry_loads() -> Dictionary:
	if snapshot.get("ministry_load") is Dictionary:
		return snapshot["ministry_load"]
	var out := {}
	var ministries: Dictionary = snapshot.get("ministries", {})
	for portfolio in ministries:
		var m: Dictionary = ministries[portfolio]
		out[portfolio] = {"load": float(m.get("workload", 0.0)) / maxf(float(m.get("capacity", 0.0)), 0.001),
			"capacity": m.get("capacity", 0.0), "workload": m.get("workload", 0.0)}
	return out


## The WORLD tier rotates along the bottom band.
func _wire_band_news() -> void:
	_ticker.show_items(NewsLevels.world(OpeningBand.world(snapshot, OpeningBand.words()), String(_setting("news/world", "shown"))),
		int(snapshot.get("date", {}).get("turn", -1)))


## The full wire, opened from the ticker.
func _open_wire() -> void:
	if Overlay.any_open(get_tree()):
		return
	_sfx_cue("navigation")
	var overlay := Overlay.new()
	overlay.name = "WireOverlay"
	overlay.set_title("The wire")
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(560, 360)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	overlay.body.add_child(scroll)
	var wire_log := WireLog.new()
	scroll.add_child(wire_log)
	var rows: Array = snapshot.get("dispatches", []).duplicate()
	if String(_setting("news/world", "shown")) != "hidden":
		rows.append_array(OpeningBand.world_titles(snapshot))
	wire_log.show_rows(rows, "The wire is quiet.")
	add_child(overlay)


func _refresh_currencies(player: Dictionary) -> void:
	var pc: Dictionary = snapshot.get("political_capital", {"value": player.get("political_capital", 0.0)})
	var unsettled: Array[String] = []
	for law in pc.get("unsettled_laws", []):
		unsettled.append("%s (settles in %s)" % [String(law.get("name", "")),
			OptionPreview.months(maxi(0, int(law.get("settles_turn", 0)) - int(snapshot.get("date", {}).get("turn", 0))))])
	var pc_text := "Political capital is what you spend on bills, the budget, lobbying and the chamber."
	if not unsettled.is_empty():
		pc_text += "\nStill costing upkeep: %s." % ", ".join(unsettled)
	_pc_readout.show_model(pc, pc_text)


func _refresh_background_action() -> void:
	var action: Dictionary = snapshot.get("background_action", {})
	var label := String(action.get("label", ""))
	_background_button.visible = label != ""
	_background_label.visible = label != ""
	if label == "":
		return
	# The action is named on its own line; the button only says what it costs,
	# so a long name ("Redraft the Pending Bill") never trims the button.
	_background_label.text = label
	_background_label.visible = true
	_background_button.text = "Use — %.0f PC" % float(action.get("cost", 0.0))
	_background_button.disabled = not bool(action.get("eligible", false))
	var why := String(action.get("reason", "")) if _background_button.disabled else String(action.get("blurb", ""))
	EffectTooltip.attach(_background_button, label, why, action.get("effects_preview", []))


## The THIS MONTH choice with its cost and effects; Do it takes it.
func _preview_monthly_move(move_id: String) -> void:
	for move in snapshot.get("this_month", []):
		if String(move.get("id", "")) == move_id:
			var preview := MovePreview.open(self, move)
			preview.confirmed.connect(_take_monthly_move)
			return


func _take_monthly_move(move_id: String) -> void:
	var result: Dictionary = _game.take_monthly_move(move_id)
	_flush_snapshot()
	_notice.say(str(result.get("message", "Refused: %s" % result.get("error", "Unknown error"))), not result.get("ok", false))
	_sfx_result(result)


func _use_background_action() -> void:
	var result: Dictionary = _game.background_action()
	_flush_snapshot()
	_notice.say(str(result.get("message", "Refused: %s" % result.get("error", "Unknown error"))), not result.get("ok", false))
	_sfx_result(result)


func _escalation_result(result: Dictionary) -> void:
	_flush_snapshot()
	_set_diplomacy_status(str(result.get("message", "Refused: %s" % result.get("error", "Unknown error"))))
	_sfx_result(result)


func _repeal_law(law_id: String) -> void:
	var result: Dictionary = _game.repeal_law(law_id)
	_flush_snapshot()
	_set_legislation_status(str(result.get("message", "Repeal refused: %s" % result.get("error", "Unknown error"))))
	_sfx_result(result)


func _call_confidence_vote() -> void:
	var result: Dictionary = _game.call_confidence_vote()
	_flush_snapshot()
	var message := str(result.get("message", "Refused: %s" % result.get("error", "Unknown error")))
	_set_legislation_status(message)
	%OppositionPanel.set_status(message)
	_notice.say(message, not result.get("ok", false))
	_sfx_result(result)


func _select_region(region_id: String) -> void:
	_sfx_cue("selection")
	selected_region_id = region_id
	ui_event.emit("region_selected", region_id)
	if not _region_focus:
		_region_focus = true
		_resize_layout()
	_refresh_region()

func _refresh_region() -> void:
	var choice: OptionButton = %RegionBrief.find_child("ProgramChoice")
	var keep_program := _selected_program_id
	choice.clear()
	# The hover keeps its rows only on a dropdown that is on; a running programme
	# may have left this one off. _update_program_controls sets it below.
	choice.disabled = false
	_selected_program_id = ""
	_selected_program_option = {}
	%RegionBrief.find_child("RegionName").text = selected_region_id.capitalize()
	%RegionBrief.find_child("RegionId").text = ""
	%RegionBrief.find_child("RegionId").theme_type_variation = &"Muted"
	_security_kind = ""
	_security_row = {}
	%RegionBrief.find_child("PressureValue").text = "—"
	%RegionBrief.find_child("RegionMetrics").text = "No regional figures yet."
	%RegionBrief.find_child("ProgrammeStatus").text = "Select a region to review available programmes."
	_set_parties_line("")
	for region in snapshot.get("regions", []):
		if region.get("id") != selected_region_id:
			continue
		%RegionBrief.find_child("RegionName").text = str(region.get("name", selected_region_id.capitalize()))
		%RegionBrief.find_child("RegionId").text = str(region.get("control_label", ""))
		%RegionBrief.find_child("PressureValue").text = "%.0f%%, %s" % [float(region["pressure"]) * 100.0, pressure_word(float(region["pressure"]))] if region.has("pressure") else "—"
		for term_label in ["RegionMetrics", "ProgrammeStatus"]:
			%RegionBrief.find_child(term_label).tooltip_text = REGION_TERMS
			%RegionBrief.find_child(term_label).mouse_filter = Control.MOUSE_FILTER_PASS
		%RegionBrief.find_child("RegionMetrics").text = "Unemployment    %s\n\nState reach    %s" % [_percent(region, "unemployment"), _percent(region, "state_reach")]
		if String(region.get("control", "")) == "separatist":
			_fill_held_brief(region, choice)
			break
		var active: Variant = region.get("active_program")
		if active is Dictionary:
			var active_text := "%s\nMonth %d of %d, %.0f M a month." % [active.get("name", "Active programme"), int(active.get("months_active", 0)) + 1, active.get("duration", 0), active.get("monthly_cost", 0.0)]
			if _is_compact():
				active_text = "%s\n%s" % [compact_running_status(region), active_text]  # three lines is the room
			_set_programme_status(active_text, true)
			_set_parties_line(_parties_sentence(String(active.get("program_id", "")), region))
			break
		var first_eligible := -1
		for option in region.get("program_options", []):
			var index := choice.item_count
			choice.add_item(CostLabel.with(str(option.get("short_name", option.get("name", "Programme"))), option))
			choice.set_item_metadata(index, option.get("id", ""))
			choice.set_item_tooltip(index, "\n".join(PackedStringArray((option.get("effects_preview", []) as Array).map(func(r: Dictionary) -> String: return String(r.get("text", ""))))))
			if first_eligible < 0 and option.get("eligible", false):
				first_eligible = index
		if _reselect(choice, keep_program):
			_on_program_selected(choice.selected)
		elif first_eligible >= 0:
			choice.select(first_eligible)
			_on_program_selected(first_eligible)
		elif choice.item_count > 0:
			choice.select(0)
			_on_program_selected(0)
		break
	_update_program_controls(not snapshot.is_empty() and not _fatal)


## A region the separatists hold: who holds it and what that blocks first,
## then what the government can still do there, from the security model's
## own actions. The programme the state cannot run is one muted line.
func _fill_held_brief(region: Dictionary, choice: OptionButton) -> void:
	var id_label: Label = %RegionBrief.find_child("RegionId")
	id_label.text = "Held by separatists. The state governs none of it."
	id_label.theme_type_variation = &""
	var blocked: Array[String] = []
	if not (region.get("program_options", []) as Array).any(func(o: Dictionary) -> bool: return bool(o.get("eligible", false))):
		blocked.append("new programmes")
	# LawDelivery leaves held regions out of a law's reach; household services
	# there are capped (HouseholdsSim). Both are the engine's rules, not words.
	blocked.append_array(["your laws", "most public services"])
	%RegionBrief.find_child("RegionMetrics").text = "Blocked here: %s.\n\nWhat you can do:" % ", ".join(blocked)
	for row: Dictionary in snapshot.get("security", {}).get("options", []):
		var index := choice.item_count
		choice.add_item("%s — %.1f M/month" % [row.get("label", ""), float(row.get("annual_cost", 0.0)) / 12.0])
		choice.set_item_metadata(index, String(row.get("kind", "")))
		choice.set_item_tooltip(index, String(row.get("reason", "")))
	_set_programme_status(HELD_PROGRAMME_LINE, false)
	if choice.item_count > 0:
		choice.select(0)
		_on_program_selected(0)


func _on_program_choice_selected(index: int) -> void:
	_sfx_cue("selection")
	_on_program_selected(index)

func _on_program_selected(index: int) -> void:
	_selected_program_id = ""
	_selected_program_option = {}
	_set_parties_line("")
	var choice: OptionButton = %RegionBrief.find_child("ProgramChoice")
	if index < 0 or index >= choice.item_count:
		_update_program_controls(not snapshot.is_empty() and not _fatal)
		return
	var program_id := str(choice.get_item_metadata(index))
	if String(_selected_region_row().get("control", "")) == "separatist":
		for row: Dictionary in snapshot.get("security", {}).get("options", []):
			if String(row.get("kind", "")) == program_id:
				_security_kind = program_id
				_security_row = row
				EffectTooltip.attach(choice, String(row.get("label", "")), String(row.get("reason", "")), row.get("effects_preview", []))
		_update_program_controls(not snapshot.is_empty() and not _fatal)
		return
	for region in snapshot.get("regions", []):
		if region.get("id") != selected_region_id:
			continue
		for option in region.get("program_options", []):
			if option.get("id") == program_id:
				_selected_program_id = program_id
				_selected_program_option = option
				choice.text = str(option.get("short_name", option.get("name", "Programme")))  # the button says the price, whole
				EffectTooltip.attach(choice, str(option.get("name", "")), str(option.get("body", "")), rows_with_record_rule(option))
				var reason := str(option.get("disabled_reason", ""))
				var option_text := reason if not reason.is_empty() else "Run by the %s ministry\nfor %d months, %.0f M a month." % [PortfolioName.of(option.get("portfolio", "")), option.get("duration", 0), option.get("monthly_cost", 0.0)]
				if _is_compact():
					# The ministry is on the button here; its line is the one there is no room for.
					option_text = "%s\n%s" % [_compact_region_status(region), option_text if not reason.is_empty() else option_text.get_slice("\n", 1).replace("for ", "Runs ")]
				_set_programme_status(option_text, reason.is_empty())
				_set_parties_line(_parties_sentence(program_id, region) if reason.is_empty() or not _is_compact() else "")  # at 720 a refusal's reason takes the line's place (_fit_parties_box)
				break
	_update_program_controls(not snapshot.is_empty() and not _fatal)


func _update_program_controls(ready: bool) -> void:
	var choice: OptionButton = %RegionBrief.find_child("ProgramChoice")
	var action: Button = %RegionBrief.find_child("RegionAction")
	var eligible: bool = ready and not _selected_program_option.is_empty() and bool(_selected_program_option.get("eligible", false))
	choice.disabled = not ready or choice.item_count == 0
	action.disabled = not eligible
	# "work", not "workload": the longer word made the whole brief wider than its column.
	action.text = CostLabel.with("Launch", _selected_program_option).replace(" workload ", " work ") if eligible else "Launch programme"
	action.tooltip_text = str(_selected_program_option.get("disabled_reason", ""))
	if _security_kind != "":
		action.disabled = not ready or not bool(_security_row.get("enabled", false))
		action.text = String(_security_row.get("label", "Act"))
		action.tooltip_text = String(_security_row.get("reason", ""))

func _formation_pending() -> bool:
	return not (snapshot.get("domestic", {}).get("formation", {}) as Dictionary).is_empty()


## A government to form goes to the morning-after table first; the desk's list
## opens once the table is dismissed.
func _formation_desk_due() -> bool:
	var table: Variant = _stage.features.get("coalition_table")
	return _formation_pending() and not (table != null and table.holds_formation())


func _open_politics() -> void:
	if snapshot.is_empty() or _fatal or Overlay.any_open(get_tree()):
		return
	_politics_overlay = Overlay.new()
	_politics_overlay.set_title("Politics and elections")
	# A coalition being formed must be answered; Escape would close it only for _process to reopen it.
	_politics_overlay.back_blocked = _formation_pending
	_politics_desk = DomesticDeskScript.new()
	_politics_desk.custom_minimum_size = Vector2(600, 480 if _is_compact() else 560)
	_politics_overlay.body.add_child(_politics_desk)
	_politics_desk.action_requested.connect(_on_politics_action)
	_politics_desk.close_requested.connect(_politics_overlay.close)
	_politics_overlay.closed.connect(func():
		_politics_overlay = null
		_politics_desk = null
		_notice_campaign_ending.call_deferred())
	add_child(_politics_overlay)
	_refresh_politics_desk()


func _refresh_politics_desk() -> void:
	_politics_desk.apply_snapshot(snapshot.get("domestic", {}), snapshot.get("factions", []), snapshot.get("legislation", {}).get("pending") is Dictionary)


func _on_politics_action(kind: String, args: Dictionary) -> void:
	var result: Dictionary = _game.domestic_action(kind, args)
	_flush_day(result)
	_notice.say(String(result.get("message", result.get("error", ""))), not result.get("ok", false))
	# A vote due on election day is held once a government is formed.
	var vote: Dictionary = result.get("vote", {})
	if vote.get("ok", false):
		_legislation.announce_vote(vote, _message("vote") != "quiet")
	if is_instance_valid(_politics_desk):
		_refresh_politics_desk()


func _open_reforms() -> void:
	if snapshot.is_empty() or _fatal or Overlay.any_open(get_tree()):
		return
	_sfx_cue("navigation")
	var journal := ReformJournal.open(self, snapshot.get("reform", {}))
	journal.adopt_requested.connect(func(id: String) -> void:
		var result: Dictionary = _game.adopt_reform_objective(id)
		_flush_snapshot()
		if result.has("snapshot"):
			apply_snapshot(result["snapshot"])
		journal.show_model(snapshot.get("reform", {}))
		_sfx_result(result)
		journal.set_status(String(result.get("message", "")) if result.get("ok", false) else String(result.get("error", ""))))


func _open_codex() -> void:
	if Overlay.any_open(get_tree()):
		return
	_sfx_cue("navigation")
	Codex.open(self, _codex_sections())


## Find: a row opens what it names. The overlay has closed by the time this runs,
## so the desks and the codex open as they would from their own buttons.
func _open_find() -> void:
	if snapshot.is_empty() or _fatal or Overlay.any_open(get_tree()):
		return
	_sfx_cue("navigation")
	var sections := _codex_sections()
	FindOverlay.open(self, FindIndex.build(snapshot, sections)).picked.connect(_on_find_picked.bind(sections))


func _on_find_picked(route: Dictionary, sections: Array) -> void:
	if route.has("codex"):
		var at: Array = route["codex"]
		var codex := Codex.open(self, sections)
		codex.show_section(int(at[0]))
		codex.show_entry(int(at[0]), int(at[1]))
	elif String(route.get("desk", "")) == "politics":
		_open_politics()
	elif route.has("region_id"):
		# The dossier, so it shows with a desk open or the world map up.
		_on_trail_lever("region", String(route["region_id"]))
	elif route.has("target"):
		_on_trail_lever(String(route["desk"]), String(route["target"]))
	else:
		_follow_route(route)


func _codex_sections() -> Array:
	var names := {}
	for faction in snapshot.get("factions", []):
		names[String(faction.get("id", ""))] = String(faction.get("name", ""))
	return CodexModel.sections(ContentRepository.load_all().get("lore", {}), names)


## Deferred, so a moment queued behind the last one takes the screen first.
func _show_waiting_paper() -> void:
	if _paper_waits and not Overlay.any_open(get_tree()):
		_paper_waits = false
		_open_front_page()


func _open_front_page() -> void:
	var page: Dictionary = snapshot.get("front_page", {})
	if page.is_empty() or Overlay.any_open(get_tree()):
		return
	_sfx_cue("navigation")
	FrontPage.open(self, page)


## The broadsheet header: the country's flag and name, then the figures the
## situation calls for (BigFigures). At 1280x720 the four destinations move to
## a row of their own under the header so the figures have room.
## Which colour each part of the screen wears: a desk and its menu entry share one.
func _colour_subjects() -> void:
	for pair: Array in [[%BudgetButton, "COIN"], [%LegislationButton, "LAW"], [find_child("DiplomacyButton"), "WORLD"],
			[find_child("WorldButton"), "WORLD"], [find_child("RecordsButton"), "PRESS"]]:
		pair[0].set_meta("subject", pair[1])
	TerminalFrame.set_subject(find_child("AssemblyHeading"), "LAW")
	for pair: Array in [[find_child("NationalPanel"), "SKY"], [%BudgetPanel, "COIN"], [%LegislationPanel, "LAW"],
			[%OppositionPanel, "LAW"], [_cabinet, "LAW"], [%DiplomacyPanel, "WORLD"], [_world_desk, "WORLD"],
			[%RecordsPanel, "PRESS"], [%MonthlyReport, "PRESS"], [find_child("WireBand", true, false), "PRESS"],
			[%RegionPanel, "LAND"], [%RegionBrief, "LAND"]]:
		TerminalFrame.set_subject(pair[0], pair[1])


func _build_header_hierarchy() -> void:
	var header: Node = find_child("Header")
	# The flag of Ardenia, not a map. 24x9 cells at 1.5 px is 36x27.
	var flag := FlagView.new()
	flag.name = "HeaderFlag"
	flag.cell = 1.5
	flag.country_id = "ardenia"
	flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(flag)
	header.move_child(flag, 0)
	(header.find_child("Country") as Label).theme_type_variation = &"Headline"
	header.add_child(_big_figures)
	header.move_child(_big_figures, find_child("DateLabel").get_index() + 1)
	_nav_row.name = "NavRow"
	_nav_row.add_theme_constant_override("separation", 6)
	_nav_row.visible = false
	header.add_sibling(_nav_row)
	_nav_row.owner = self


## The tension gauge follows the initiatives at 720, where the choices need the
## top, unless an incident or a clash waits for an answer: that always leads.
func _place_escalation() -> void:
	var after := _is_compact() and not EscalationSection.waits(snapshot.get("escalation", {}))
	_escalation.get_parent().move_child(_escalation, 1 if after else 0)


## A fixed-width column at the report's right that the docked guide card sits
## over at 720; the report's own text reflows beside it.
## At 1280x720 a desk keeps its decision on screen without scrolling: what is
## chosen, its main consequence, its cost and the next action. The intro
## paragraphs go (each heading says what the desk is), the bill's name is in its
## dropdown, and the consequences come before the description.
func _fit_decision_desks(compact: bool) -> void:
	# The national panel closes up its rows so the assembly verdict stays on screen.
	_vitals_box().add_theme_constant_override("separation", 3 if compact else 6)
	# The lapse block: one fixed height, sized once for the longest default.
	var lapse := find_child("SituationDefault", true, false) as EffectText
	if lapse != null:
		lapse.max_lines_visible = LAPSE_LINES_COMPACT if compact else LAPSE_LINES
		lapse._hold_lines()
	for panel in [%LegislationPanel, %DiplomacyPanel]:
		(panel.find_child("Intro") as Control).visible = not compact
	_place_escalation()
	var body: Container = %LegislationPanel.find_child("BillBody")
	# The bill's name is the selector itself, set large: the title under it would say it twice.
	(body.find_child("BillTitle") as Control).visible = false
	for subject: OptionButton in [%LegislationPanel.find_child("BillChoice"), %DiplomacyPanel.find_child("CountryChoice")]:
		subject.add_theme_font_override("font", get_theme_font("font", "Headline"))
		subject.add_theme_font_size_override("font_size", 20 if compact else 26)


## Each desk's header tabs and Close button get their whole label (CellFit):
## a tab or Close is never the thing that is cut.
func _fit_desk_headers() -> void:
	for panel in [%BudgetPanel, %LegislationPanel, %SituationPanel, %DiplomacyPanel, %OppositionPanel, %RecordsPanel, %RegionPanel, _world_desk, _cabinet]:
		var header := (panel as Node).find_child("Header", true, false)
		if header != null:
			CellFit.fit_row(header)


func _guide_dock() -> Control:
	var columns: Control = %MonthlyReport.find_child("Columns")
	var spacer := columns.get_node_or_null("GuideDock") as Control
	if spacer == null:
		spacer = Control.new()
		spacer.name = "GuideDock"
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spacer.visible = false
		columns.add_child(spacer)
	return spacer


## One lead per panel, set by the window's size and never by the state: the
## republic's word, its lead figures, and what changed this month.
func _rank_dashboard(compact: bool) -> void:
	var word := find_child("StabilityLabel") as Label
	word.theme_type_variation = &"BigFigure"
	word.add_theme_font_size_override("font_size", 19 if compact else 32)
	for key in _vital_rows:
		if is_instance_valid(_vital_rows[key]):
			_rank_vital(_vital_rows[key], compact)
	var lead: Node = %MonthlyReport.find_child("Lead")
	var changed := lead.find_child("Changed").find_child("Value") as Label
	changed.theme_type_variation = &"Headline"
	changed.add_theme_font_size_override("font_size", 18 if compact else 22)
	for row_name in ["Changed", "Because", "LookAt"]:
		var key_label := lead.find_child(row_name).find_child("Key") as Label
		key_label.add_theme_color_override("font_color", UiPalette.TEXT_FAINT)
		key_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _place_nav(compact: bool) -> void:
	if compact == _nav_compact:
		return
	_nav_compact = compact
	var header: Node = find_child("Header")
	var at := _big_figures.get_index() + 1
	for i in NAV_BUTTONS.size():
		var button: Control = find_child(NAV_BUTTONS[i])
		button.get_parent().remove_child(button)
		if compact:
			_nav_row.add_child(button)
		else:
			header.add_child(button)
			header.move_child(button, at + i)
		# Reparenting clears the owner, and with it unique-name lookups.
		button.owner = self
		# In the row of their own the destinations are slimmer, so the desk
		# below keeps its height at 1280x720.
		button.custom_minimum_size.y = 28 if compact else _nav_height
	_nav_row.owner = self
	_nav_row.visible = compact
	# The dispatch column hides at 720 and took the newspaper with it (review of
	# 8294f68): there the Front Page button joins the destinations instead.
	if _front_page_button == null:
		return
	var paper_home: Node = _front_page_row if _front_page_row != null else _front_page_button.get_parent()
	_front_page_row = paper_home
	# Find and the Codex go with it: they are for every desk, not the Record's own.
	for button: Control in [_front_page_button, find_child("FindButton", true, false), find_child("CodexButton", true, false)]:
		button.get_parent().remove_child(button)
		(_nav_row if compact else paper_home).add_child(button)


func _build_world_scope() -> void:
	var ardenia: Control = %ArdeniaMap
	_world_map.name = "WorldMap"
	_world_map.visible = false
	# Same slot, same sizing: the dashboard must not move when the map changes.
	_world_map.size_flags_horizontal = ardenia.size_flags_horizontal
	_world_map.size_flags_vertical = ardenia.size_flags_vertical
	_world_map.size_flags_stretch_ratio = ardenia.size_flags_stretch_ratio
	_world_map.custom_minimum_size = ardenia.custom_minimum_size
	ardenia.add_sibling(_world_map)
	_world_map.country_selected.connect(_show_country)
	_world_map.region_clicked.connect(func(id: String) -> void:
		_set_scope("ardenia")
		_select_region(id)
		%ArdeniaMap.select_region(id))
	_scope_toggle.name = "ScopeToggle"
	_scope_toggle.add_theme_constant_override("separation", 0)
	# Review (2026-11-13, item a): two different "World"s confused, so
	# the header says "World affairs" (the desk) and this says "World map".
	for scope in ["world", "ardenia"]:
		var button := CellButton.new()
		button.name = "Scope_%s" % scope
		button.text = SCOPE_LABELS[scope]
		# Fixed widths, each just wide enough for its label (test_world_buttons),
		# so the toggle never moves between the maps.
		button.custom_minimum_size = Vector2(SCOPE_WIDTHS[scope], 28)
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = "The world or Ardenia (%s)" % Keys.label("world_map")
		button.pressed.connect(_set_scope.bind(scope))
		_scope_toggle.add_child(button)
	_mark_scope()
	var header: Node = find_child("MapHeader")
	header.add_child(_scope_toggle)
	# Far left of the bar, under the approval and stability figures.
	header.move_child(_scope_toggle, 0)
	_world_views.name = "WorldViewCycle"
	_world_views.custom_minimum_size = Vector2(140, 28)
	_world_views.focus_mode = Control.FOCUS_NONE
	_world_views.fit_to_longest_item = false
	_world_views.clip_text = true
	for v in WorldMap.VIEWS:
		_world_views.add_item(WorldMap.title(v))
		_world_views.set_item_tooltip(_world_views.item_count - 1, WorldMap.full_title(v))
	_world_views.item_selected.connect(func(index: int) -> void:
		_world_map.set_view(WorldMap.VIEWS[index])
		_map_title())
	_world_views.visible = false
	header.add_child(_world_views)
	_country_brief.open_in_diplomacy.connect(func(id: String) -> void:
		_selected_country_id = id
		_go_to_desk("diplomacy"))
	_country_brief.start_requested.connect(_start_initiative)
	_country_brief.public_line_chosen.connect(_say_public_line)
	_country_brief.size_flags_horizontal = %RegionBrief.size_flags_horizontal
	_country_brief.custom_minimum_size = %RegionBrief.custom_minimum_size
	%RegionBrief.add_sibling(_country_brief)
	_build_tier_column()


func _set_scope(scope: String) -> void:
	if scope == _scope:
		return
	# The brief takes exactly the region brief's width, measured while shown.
	if %RegionBrief.visible:
		_country_brief.custom_minimum_size.x = %RegionBrief.size.x
	_scope = scope
	_sfx_cue("navigation")
	var world := scope == "world"
	# The panel sizes to its header and map minimums: the world takes
	# Ardenia's, so switching never changes the panel's width.
	if world:
		_world_map.custom_minimum_size = %ArdeniaMap.get_combined_minimum_size()
		var header: Control = find_child("MapHeader")
		header.custom_minimum_size.x = maxf(header.custom_minimum_size.x, header.get_combined_minimum_size().x)
	_world_map.visible = world
	%ArdeniaMap.visible = not world
	_mark_scope()
	_map_title()
	_resize_layout()
	# Days may have passed while the brief was off screen.
	if world and _world_country != "":
		_show_country(_world_country)


func _show_country(id: String) -> void:
	_world_country = id
	var listed := false
	for row in snapshot.get("diplomacy", []):
		if String(row.get("id", "")) == id:
			_country_brief.show_country(row, snapshot.get("escalation", {}))
			listed = true
	# No row (Ardenia itself): the last country's actions must not stay live.
	_country_brief.show_actions(snapshot.get("initiatives", {}) if listed else {},
		snapshot.get("world_moves", []) if listed else [])
	_country_brief.visible = not _desk_open() and _scope == "world"
	%RegionBrief.visible = not _desk_open() and _scope == "ardenia" and _region_focus
	_tier_column.visible = not _desk_open() and _scope == "ardenia" and not _region_focus


const SCOPE_LABELS := {"world": "World map", "ardenia": "Ardenia"}
const SCOPE_WIDTHS := {"world": 136.0, "ardenia": 120.0}


func _mark_scope() -> void:
	for button in _scope_toggle.get_children():
		button.set_meta("active", String(button.name) == "Scope_%s" % _scope)
		(button as Control).queue_redraw()


## The header names nothing: the lit mode button and the map's colours say it
##. Title stays as the row's empty spacer.
func _map_title() -> void:
	find_child("MapHeader").find_child("Title").text = ""


func _set_map_mode(mode: String) -> void:
	%ArdeniaMap.set_map_mode(mode)
	_map_title()
	# The map explains itself; it carries no legend line.
	find_child("MapLegend").visible = false


func _next_decision() -> void:
	var decisions: Array = _decisions
	if decisions.is_empty():
		return
	await _go_to_decision((_decision_index + 1) % decisions.size())


func _go_to_decision(index: int) -> void:
	var decisions: Array = _decisions
	if index < 0 or index >= decisions.size():
		return
	if not await _may_leave_desk():
		return
	_decision_index = index
	var decision: Dictionary = decisions[index]
	var event_id := str(decision.get("event_id", ""))
	if not event_id.is_empty():
		_open_situation(event_id)
	var region_id := str(decision.get("region_id", ""))
	if not region_id.is_empty():
		%ArdeniaMap.select_region(region_id)
	var desk := str(decision.get("desk", ""))
	if not desk.is_empty() and _open_desk_name() != desk:
		_go_to_desk(desk)

func _campaign_config() -> Dictionary:
	var seed := GameFlow.pending_seed
	if seed < 0:
		seed = randi()
		GameFlow.pending_seed = seed
	var config := {
		"country_id": "ardenia",
		"background_id": GameFlow.pending_background,
		"difficulty_id": GameFlow.pending_difficulty,
		"opening_role": GameFlow.pending_role,
		"interactive_elections": true,
		"seed": seed,
	}
	# Read by L8; the game's leader when the player kept no name.
	if GameFlow.pending_player_name != "":
		config["player_name"] = GameFlow.pending_player_name
	return config

func _do_new_campaign() -> void:
	_reset_desks()
	if _fatal:
		return
	var result: Dictionary = _game.new_campaign(_campaign_config())
	_flush_snapshot()
	if not result.get("ok", false):
		_notice.say("Could not start the campaign: %s" % result.get("error", "unknown error"), true)
		_refresh_controls()
		return
	var new_snap: Dictionary = result.get("snapshot", {})
	if new_snap.is_empty():
		new_snap = _game.snapshot()
	_budget.reset_draft()
	apply_snapshot(new_snap)
	_guide.start(snapshot, "government" if _in_government() else "opposition", true)
	_saved_hash = snapshot.hash()
	_slot_is_ours = false
	_refresh_controls()

func _has_unsaved_progress() -> bool:
	return not snapshot.is_empty() and snapshot.hash() != _saved_hash


## True when a slot was picked and the save or load went through.
func _open_save_dialog(mode: String) -> bool:
	if _fatal or snapshot.is_empty():
		return false
	var dialog := SaveDialog.open(self, mode, _has_unsaved_progress())
	var slot: String = await dialog.finished
	if slot == "":
		return false
	if mode == "save":
		save_slot = slot
		_do_save()
		return _slot_is_ours and not _has_unsaved_progress()
	return _load_from(slot)


## Loads `slot`; on failure the campaign keeps saving where it did, so a
## broken save is never overwritten by the next quick save.
func _load_from(slot: String) -> bool:
	var previous := save_slot
	save_slot = slot
	if _do_load():
		return true
	save_slot = previous
	return false


## `quiet` keeps a success off the notice, which has something better to say.
func _autosave(quiet := false) -> void:
	if autosave_slot == "":
		return
	var settings := get_node_or_null("/root/Settings")
	if settings != null and not bool(settings.get_value("gameplay/autosave")):
		return
	if _failed_slots.has(autosave_slot):
		_notice.say("Not autosaved: that save could not be loaded", true, "NOT SAVED")
		return
	var result: Dictionary = _game.save(autosave_slot)
	if result.get("ok", false) and int(_game._state.month) == 1 and not _failed_slots.has(SaveStore.YEARLY_AUTOSAVE_SLOT):
		# Each 1 January as well, so a long campaign has a way back (U1).
		_game.save(SaveStore.YEARLY_AUTOSAVE_SLOT)
	if result.get("ok", false):
		_saved_hash = snapshot.hash()
		if not quiet:
			_notice.say("Autosaved", false, "", false)  # Every month: the line stays the headlines'.
	else:
		_notice.say("Autosave failed: %s" % result.get("error", "unknown error"), true, "NOT SAVED")


func _do_save() -> void:
	if _fatal or snapshot.is_empty():
		return
	var result: Dictionary = _game.save(save_slot)
	if not result.get("ok", false):
		_notice.say("Save failed: %s" % result.get("error", "unknown error"), true, "SAVE FAILED")
	else:
		_saved_hash = snapshot.hash()
		_slot_is_ours = true
		_notice.say("Saved to %s" % SaveStore.slot_label(save_slot), false, "SAVED")
	_sfx_result(result)
	_refresh_controls()

func _do_load() -> bool:
	if _fatal:
		return false
	var was_starting := _starting
	_reset_desks()
	var result: Dictionary = _game.load(save_slot, true)
	_flush_snapshot()
	if not result.get("ok", false):
		var reason := String(result.get("error", "unknown error"))
		# Keep the damaged file and never write over this slot this session (U1).
		_failed_slots[save_slot] = true
		SaveStore.quarantine(save_slot)
		if was_starting:
			_starting = false
			_do_new_campaign()
			_notice.say("Your save could not be loaded (%s), so a new campaign has begun" % reason, true)
			return false
		# Nothing changed, but the reset dropped what was queued: look again.
		apply_snapshot(_game.snapshot())
		_notice.say("Load failed: %s" % reason, true, "LOAD FAILED")
		_sfx_result(result)
		_refresh_controls()
		return false
	_starting = false
	_sfx_result(result)
	var load_snap: Dictionary = result.get("snapshot", {})
	if load_snap.is_empty():
		load_snap = _game.snapshot()
	_budget.reset_draft()
	apply_snapshot(load_snap)
	_guide.start(snapshot, "government" if _in_government() else "opposition", false)
	_saved_hash = snapshot.hash()
	_slot_is_ours = true
	_failed_slots.erase(save_slot)
	_notice.say("Loaded from the backup" if bool(result.get("from_backup", false)) else "Loaded", false, "LOADED")
	_refresh_controls()
	return true

func _on_state_changed(value: Dictionary) -> void:
	_pending_snapshot = value
	if not _snapshot_flush_queued:
		_snapshot_flush_queued = true
		_flush_snapshot.call_deferred()


func _flush_snapshot() -> void:
	_snapshot_flush_queued = false
	if _pending_snapshot.is_empty():
		return
	apply_snapshot(_pending_snapshot)
	if is_instance_valid(_politics_desk):
		_refresh_politics_desk()
	elif _formation_desk_due() and not Overlay.any_open(get_tree()):
		_open_politics.call_deferred()
	_pending_snapshot = {}
	_refresh_controls()


func _clock_held() -> bool:
	return _situation_open or (_budget_open and _budget.has_draft()) \
		or Overlay.any_open(get_tree()) or _guide.holds_clock() or _formation_pending() \
		or bool(snapshot.get("stage", {}).get("division", {}).get("due", false))  # a vote waits for the Division


## What holds a running clock, in a word for the date line.
func _held_text() -> String:
	if _guide.holds_clock():
		return "Held: Cyrus is waiting"
	return "Held" if _clock_held() else ""


func _reset_desks() -> void:
	# A start or a load: whatever the save already holds is not news.
	_stage.reset()
	_elections_seen = -1
	_laws_baselined = false
	_term_seen = -1
	_month_seen = -1
	_paper_waits = false
	_epilogue_shown = false
	_close_all_desks()
	_selected_event_id = ""
	_selected_bill_id = ""
	_selected_country_id = ""
	_selected_program_id = ""
	_budget.reset_draft()
	_bill_preview.clear()
	_known_situations = {}
	_budget.view_key = 0
	_decisions_key = 0
	_region_key = 0
	# Nor did anything rise or fall since the game left behind.
	_trend_current.clear()
	_trend_previous.clear()
	_trend_date = ""
	get_tree().call_group(&"stat_bars", "forget")


func _reselect(choice: OptionButton, wanted: String) -> bool:
	if wanted == "":
		return false
	for index in range(choice.item_count):
		var meta: Variant = choice.get_item_metadata(index)
		var id := str((meta as Dictionary).get("id", "")) if meta is Dictionary else str(meta)
		if id == wanted and not choice.is_item_disabled(index):
			choice.select(index)
			return true
	return false


func _selected_id(choice: OptionButton) -> String:
	if choice.selected < 0:
		return ""
	var meta: Variant = choice.get_item_metadata(choice.selected)
	return str((meta as Dictionary).get("id", "")) if meta is Dictionary else str(meta)

func _on_fatal_error(message: String) -> void:
	_reset_desks()
	_fatal = true
	_paused = true
	_starting = false
	_show_blocking_error(message)
	_refresh_controls()

func _toggle_pause() -> void:
	if _fatal:
		return
	_paused = not _paused
	_next_target = -1
	_clock_elapsed = 0.0
	if not _paused:
		ui_event.emit("clock_started", "")
	_sfx_cue("clock_tick")
	_refresh_controls()

func _set_speed(value: int) -> void:
	if _fatal:
		return
	_speed = clampi(value, 1, 5)
	_sfx_cue("clock_tick")
	_refresh_controls()

func _step_speed(by: int) -> void:
	_set_speed(_speed + by)


## + and -, numpad and main row. Read after the GUI: a focused map zooms with
## them and a text field types them.
func _speed_key(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed and not event.echo) or Overlay.any_open(get_tree()):
		return false
	var by := 1 if event.keycode in [KEY_KP_ADD, KEY_EQUAL, KEY_PLUS] else (-1 if event.keycode in [KEY_KP_SUBTRACT, KEY_MINUS] else 0)
	if by == 0:
		return false
	_step_speed(by)
	return true


func _start_selected_program() -> void:
	if _security_kind != "":
		_on_security_action(_security_kind, {})
		return
	if _selected_program_id.is_empty():
		return
	var result: Dictionary = _game.start_regional_program(selected_region_id, _selected_program_id)
	_flush_snapshot()
	if not result.get("ok", false):
		_notice.say("Programme refused: %s" % result.get("error", "unknown error"), true)
	else:
		_notice.say("Programme launched", false, "LAUNCHED")
		ui_event.emit("programme_launched", selected_region_id)
	_sfx_result(result)
	_refresh_controls()

func _refresh_controls() -> void:
	var ready := not snapshot.is_empty() and not _fatal
	%LegislationButton.text = "Legislation" if _in_government() else "Opposition"
	# A change of government while the desk is open swaps it for the new side's.
	if (_legislation_open and not _in_government()) or (_opposition_open and _in_government()):
		_legislation_open = _in_government()
		_opposition_open = not _in_government()
		_bill_preview.clear()
		_resize_layout()
	var open_desk := _open_desk_name()
	for pair in [["BudgetButton", "budget"], ["LegislationButton", "legislation"],
			["DiplomacyButton", "diplomacy"], ["WorldButton", "world"], ["RecordsButton", "records"]]:
		var button := find_child(pair[0]) as Button
		if button.disabled != not ready:
			button.disabled = not ready
		# The open desk's own destination is lit: it is also the way to close it.
		# Lit through the "active" meta the cell skin reads. Stripping and
		# re-adding theme overrides each day showed the stock button for a
		# frame (a daily header flicker) and recomputed the theme every tick.
		# The Cabinet opens from inside Legislation, so that is where you still are.
		var lit: bool = open_desk == pair[1] or (open_desk == "cabinet" and pair[1] == "legislation")
		if button.get_meta("active", false) != lit:
			button.set_meta("active", lit)
			button.queue_redraw()
	%PlayButton.disabled = not ready
	for index in range(5):
		(find_child("Speed%d" % (index + 1)) as Button).disabled = not ready
	# A held clock (a draft, an open overlay) is stopped whatever Play says.
	_clock.show_state(_date_text, _paused, _speed, ready, _held_text())
	_refresh_next_button(ready)
	_update_program_controls(ready)
	find_child("SaveButton").disabled = not ready
	find_child("LoadButton").disabled = not ready

func _show_blocking_error(message: String) -> void:
	_remove_blocking_error()
	_notice.say("Error", true)
	var blocker := ColorRect.new()
	blocker.name = "FatalError"
	blocker.color = Color(UiPalette.WINDOW, 0.96)
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.name = "FatalErrorBox"
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 48)
	var label := Label.new()
	label.name = "FatalErrorLabel"
	label.text = "THE GAME HIT AN ERROR\n\n%s\n\nYour last save is untouched. Restart Ardenia to carry on from it." % message
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(label)
	blocker.add_child(box)
	add_child(blocker)

func _remove_blocking_error() -> void:
	var existing := find_child("FatalError", true, false)
	if existing == null:
		return
	existing.get_parent().remove_child(existing)
	existing.queue_free()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_leave("quit")


func _open_pause_menu() -> void:
	_sfx_cue("navigation")
	var menu := PauseMenu.open(self)
	menu.action.connect(_on_pause_action.bind(menu))


func _on_pause_action(id: String, menu: PauseMenu) -> void:
	match id:
		"save":
			_open_save_dialog("save")
		"load":
			# Back to the menu after a cancelled or failed load; gone after a real one.
			if await _open_save_dialog("load") and is_instance_valid(menu):
				menu.close()
		"options":
			OptionsPanel.open(self)
		"codex":
			Codex.open(self, _codex_sections())
		"main_menu":
			_leave("menu")
		"quit":
			_leave("quit")


## Quick save never lands on a read-only slot, and never over another
## campaign: from a read-only slot it takes the first empty manual slot, and
## asks which to overwrite when all are used. "" means the player cancelled.
func _quick_save_slot(slots: Array[String] = []) -> String:
	if _slot_is_ours and save_slot != SaveStore.AUTOSAVE_SLOT and save_slot != SaveStore.LEGACY_SLOT:
		return save_slot
	if slots.is_empty():
		slots = SaveStore.MANUAL_SLOTS
	for candidate in slots:
		if not bool(SaveStore.slot_info(candidate)["exists"]):
			return candidate
	var dialog := SaveDialog.open(self, "save", false)
	return await dialog.finished


## Every way out of a campaign comes through here, so unsaved progress is
## always offered a save first.
func _leave(target: String) -> void:
	if _leaving:
		# Quitting is still meant while the screen fades to the menu.
		if target == "quit" and Motion.leaving(get_tree()):
			get_tree().quit()
		return
	_leaving = true
	if _has_unsaved_progress():
		var verb := "exit" if target == "menu" else "quit"
		var prompt := ConfirmPrompt.ask(self, "Unsaved progress",
			"You'll lose any progress since your last save.",
			[["save", "Save and %s" % verb], ["leave", "Leave without saving"], ["cancel", "Cancel"]])
		var choice: String = await prompt.chosen
		if choice == "cancel":
			_leaving = false
			return
		if choice == "save":
			var chosen: String = await _quick_save_slot()
			if chosen == "":
				_leaving = false
				return
			save_slot = chosen
			_do_save()
			if _has_unsaved_progress():
				_leaving = false
				return
	if target == "quit":
		get_tree().quit()
	else:
		_paused = true  # no day passes while the screen fades out
		Motion.change_scene(self, "res://scenes/menu.tscn")


func _exit_tree() -> void:
	get_tree().set_auto_accept_quit(true)


func _input(event: InputEvent) -> void:
	if _fatal or snapshot.is_empty():
		return
	if Overlay.any_open(get_tree()):
		return
	if _desk_focus_step(event):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		_toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("next_beat"):
		_on_next_pressed()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("back"):
		get_viewport().set_input_as_handled()
		if _desk_open():
			_request_close_desk()
		else:
			_open_pause_menu()


## U21 focus order inside an open desk: its controls top to bottom, its Close
## button last, then on to the header. True when it moved the focus.
func _desk_focus_step(event: InputEvent) -> bool:
	var back := event.is_action_pressed("ui_focus_prev")
	if not (back or event.is_action_pressed("ui_focus_next")) or not _desk_open():
		return false
	var focus := get_viewport().gui_get_focus_owner()
	for panel: Control in [%BudgetPanel, %LegislationPanel, %SituationPanel, %DiplomacyPanel, %OppositionPanel, %RecordsPanel, %RegionPanel, _world_desk, _cabinet]:
		if panel.is_visible_in_tree() and focus != null and panel.is_ancestor_of(focus):
			if FocusRing.step(panel, not back, false, FocusRing.close_button(panel)) != null:
				return true
			return not back and FocusRing.step(find_child("Header"), true, false) != null
	return false


## A control that asks for more room for one frame (a wrapping label made
## during a refresh starts 1 px wide) grew the app, and an anchored control
## never shrinks back by itself, so the app returns to the window each frame.
func _snap_to_window() -> void:
	var window := get_viewport_rect().size
	if not size.is_equal_approx(window) or not position.is_zero_approx():
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _close_open_desk() -> void:
	if _budget_open:
		_close_budget()
	elif _legislation_open:
		_close_legislation()
	elif _situation_open:
		_close_situation()
	elif _diplomacy_open:
		_close_diplomacy()
	elif _opposition_open:
		_close_opposition()
	elif _world_open:
		_sfx_cue("navigation")
		_world_open = false
		_resize_layout()
	elif _records_open:
		_close_records()
	elif _cabinet_open:
		_sfx_cue("navigation")
		_cabinet_open = false
		_resize_layout()
	elif _region_panel_open:
		_close_region_panel()


func _unhandled_key_input(event: InputEvent) -> void:
	# F1 reads the focused control, over a desk or an overlay alike.
	if event.is_action_pressed("explain"):
		Explain.toggle(self)
		get_viewport().set_input_as_handled()
		return
	if Overlay.any_open(get_tree()):
		return
	if _speed_key(event):
		get_viewport().set_input_as_handled()
	elif (event.is_action_pressed("save") or event.is_action_pressed("load")) and _desk_open():
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and _region_focus and not _desk_open():
		_leave_region_focus()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("next_decision"):
		_next_decision()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cabinet"):
		_go_to_desk("cabinet")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("reforms"):
		_open_reforms()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("codex"):
		_open_codex()
		get_viewport().set_input_as_handled()
	# "/" belongs to a focused text field, editing or not; F3 still opens Find there.
	elif event.is_action_pressed("find") and not (event.unicode > 0 and get_viewport().gui_get_focus_owner() is LineEdit):
		_open_find()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("front_page"):
		_open_front_page()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("world_map"):
		_set_scope("world" if _scope == "ardenia" else "ardenia")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("map_mode"):
		if _scope == "world":
			var next := (_world_views.selected + 1) % _world_views.item_count
			_world_views.select(next)
			_world_views.item_selected.emit(next)
		else:
			_map_modes.cycle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("save"):
		var chosen: String = await _quick_save_slot()
		if chosen != "":
			save_slot = chosen
			_do_save()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("load"):
		get_viewport().set_input_as_handled()
		_open_save_dialog("load")
	else:
		for index in range(5):
			if event.is_action_pressed("speed_%d" % (index + 1)):
				_set_speed(index + 1)
				get_viewport().set_input_as_handled()
				return
