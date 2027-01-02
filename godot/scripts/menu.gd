extends PanelContainer

const NativeGameScript = preload("res://scripts/native/native_game.gd")

var _sfx: Node
var _reveal: TitleReveal

func _ready() -> void:
	_fit_window()
	get_window().size_changed.connect(_fit_window)
	ButtonRoles.apply(self)
	Motion.ease_buttons(self)
	_sfx = get_node_or_null("/root/UiSfx")
	var ambience := get_node_or_null("/root/Ambience")
	if ambience != null:
		ambience.set_scene("menu")
	randomize()
	%NewCampaignButton.pressed.connect(_new_campaign.bind("contextual"))
	%OppositionCampaignButton.pressed.connect(_new_campaign.bind("opposition"))
	%ContinueButton.pressed.connect(_continue_campaign)
	# One solid block: go on with the campaign you have, or start one.
	var saved: bool = SaveStore.most_recent_slot(SaveStore.player_slots()) != ""
	%ContinueButton.disabled = not saved
	%ContinueButton.theme_type_variation = &"PrimaryButton" if saved else &""
	%NewCampaignButton.theme_type_variation = &"" if saved else &"PrimaryButton"
	if saved:
		%ContinueButton.get_parent().move_child(%ContinueButton, %NewCampaignButton.get_index())
	%OptionsButton.pressed.connect(func() -> void:
		_sfx_cue("navigation")
		Motion.cancel_change(get_tree())
		OptionsPanel.open(self))
	%QuitButton.pressed.connect(_quit)
	var welcome := Button.new()
	welcome.name = "WelcomeButton"
	welcome.text = "Welcome"
	welcome.custom_minimum_size = Vector2(360, 42)
	welcome.pressed.connect(func() -> void:
		_sfx_cue("navigation")
		Motion.cancel_change(get_tree())
		WelcomePanel.open(self))
	%OptionsButton.add_sibling(welcome)
	var sound := SoundControl.new()
	sound.alignment = BoxContainer.ALIGNMENT_CENTER
	%QuitButton.add_sibling(sound)
	# Keyboard first: the title screen opens with a focused entry so arrows
	# and Enter work without touching the mouse.
	(%ContinueButton if saved else %NewCampaignButton).grab_focus()
	_reveal_title()
	# The build's version in the bottom-right corner. It fills the screen and
	# aligns itself there; a Label would otherwise shrink to the middle.
	var version := Label.new()
	version.name = "VersionLabel"
	version.theme_type_variation = &"Muted"
	version.text = GameVersion.text()
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	version.size_flags_vertical = Control.SIZE_FILL
	var inset := StyleBoxEmpty.new()
	inset.set_content_margin_all(12)
	version.add_theme_stylebox_override("normal", inset)
	version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(version)
	WelcomePanel.open_on_launch(self)


## Draws at the window's own size, as the campaign does (app.gd
## `_resize_layout`): scaled down from 1920x1080, text was 10 px at 1280x720
## and one-pixel frames vanished.
func _fit_window() -> void:
	get_window().content_scale_size = get_window().size
	# The plate stands at the side, clear of the parliament in the picture, and
	# the name gives up size in a small window so the plate stays there.
	var small := get_window().size.x < 1600
	($Side as MarginContainer).add_theme_constant_override("margin_left", 48 if small else 96)
	if _reveal != null:
		_reveal.font_size = 30 if small else 40
		($Side/Plate/Layout/Title as Label).add_theme_font_size_override("font_size", _reveal.font_size)
		($Side/Plate/Layout/Title as Label).custom_minimum_size.y = _reveal.rows * _reveal.font_size * 1.05
		_reveal.queue_redraw()


## The title surfaces from a wall of rolling capitals, then the picture behind
## burns white and settles. The label keeps its text for layout and tests;
## only its ink is hidden.
func _reveal_title() -> void:
	var title: Label = $Side/Plate/Layout/Title
	_reveal = TitleReveal.new()
	title.self_modulate = Color(1, 1, 1, 0)
	_reveal.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.add_child(_reveal)
	_fit_window()

func _sfx_cue(cue: String) -> void:
	if _sfx != null and _sfx.has_method(cue):
		_sfx.call(cue)

## New Campaign asks how to begin (difficulty, background) before it begins.
func _new_campaign(role: String) -> void:
	_sfx_cue("confirm")
	Motion.cancel_change(get_tree())  # a choice made mid-fade wins
	GameFlow.pending_role = role
	# The welcome is only an orientation; it gives way to the setup screen.
	var welcome := get_node_or_null("WelcomePanel")
	if welcome is WelcomePanel:
		welcome.close()
	var options: Dictionary = NativeGameScript.campaign_options()
	if not options.get("ok", false) or Overlay.any_open(get_tree()):
		_begin_campaign("normal", "none")
		return
	var setup := CampaignSetupScreen.open(self, options, role)
	setup.begin.connect(func(difficulty_id: String, background_id: String) -> void:
		GameFlow.pending_player_name = setup.player_name
		_begin_campaign(difficulty_id, background_id, setup.campaign_seed))


func _begin_campaign(difficulty_id: String, background_id: String, campaign_seed := -1) -> void:
	GameFlow.start_mode = "new"
	GameFlow.pending_difficulty = difficulty_id
	GameFlow.pending_background = background_id
	# The setup screen's seed; a fresh one when it gives none.
	GameFlow.pending_seed = campaign_seed if campaign_seed >= 0 else randi()
	if is_inside_tree():
		Motion.change_scene(self, "res://scenes/main.tscn")

func _continue_campaign() -> void:
	_sfx_cue("selection")
	GameFlow.start_mode = "continue"
	GameFlow.continue_slot = SaveStore.most_recent_slot(SaveStore.player_slots())
	Motion.change_scene(self, "res://scenes/main.tscn")

func _quit() -> void:
	_sfx_cue("navigation")
	get_tree().quit()
