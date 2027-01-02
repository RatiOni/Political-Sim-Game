extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int = 2) -> void:
	for _i in count:
		await process_frame


func _run() -> void:
	var t = TestSupportScript.new()
	var options: Dictionary = NativeGameScript.campaign_options()
	t.truth(options.get("ok", false), "the game offers its campaign options")

	var menu: Node = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await _frames()
	var flow := root.get_node("GameFlow")
	flow.pending_role = "contextual"
	menu.call("_new_campaign", "opposition")
	await _frames()
	var open: Array = get_nodes_in_group(Overlay.GROUP)
	t.truth(open.size() == 1 and open[0] is CampaignSetupScreen, "New Campaign asks how to begin before it begins")
	t.equal(flow.pending_role, "opposition", "the opening role is carried")
	var setup: CampaignSetupScreen = open[0]
	t.equal(setup.find_child("DifficultyRows", true, false).get_child_count(), options["difficulties"].size(), "every difficulty is offered")
	t.equal(setup.find_child("BackgroundRows", true, false).get_child_count(), options["backgrounds"].size(), "every background is offered")
	t.equal(setup.difficulty_id, "normal", "Normal is the default")
	t.truth(String((setup.find_child("RoleLine", true, false) as Label).text).to_upper().contains("IN OPPOSITION"), "the opening role is stated")

	# The player's own name: a field, defaulting to the
	# game's leader, cleaned and checked before BEGIN.
	var name_field: LineEdit = setup.find_child("PlayerName", true, false)
	t.truth(name_field != null, "the setup asks for the player's name")
	t.equal(name_field.text, String(options.get("default_player_name", "Maren Steele")), "defaulting to the game's leader")
	t.equal(CampaignSetupScreen.clean_name("  Ada   Lovelace \t"), "Ada Lovelace", "a name is trimmed and its spaces collapsed")
	t.equal(CampaignSetupScreen.clean_name("Ada\u0007 Lovelace\u009b"), "Ada Lovelace", "control characters are dropped")
	t.equal(CampaignSetupScreen.clean_name("   "), "", "a blank name is no name")
	t.equal(name_field.max_length, CampaignSetupScreen.NAME_MAX, "the field takes no more than %d characters" % CampaignSetupScreen.NAME_MAX)
	name_field.text = "   "
	name_field.text_changed.emit(name_field.text)
	var begin_button: Button = setup.find_child("BeginButton", true, false)
	t.truth(begin_button.disabled and begin_button.tooltip_text != "", "BEGIN waits for a name, and says why")
	name_field.text = "  Ada  Lovelace "
	name_field.text_changed.emit(name_field.text)
	t.truth(not begin_button.disabled, "a name lets it begin")
	t.truth(ButtonSkin.is_main(begin_button), "and Begin is the setup's one solid block")
	t.truth(setup.find_children("Background_*", "CellButton", true, false).all(func(b: Button) -> bool: return b.alignment == HORIZONTAL_ALIGNMENT_LEFT), "the choices start at one left edge")
	t.equal(setup.player_name, "Ada Lovelace", "the cleaned name is the one carried")
	t.truth(name_field.focus_mode == Control.FOCUS_ALL, "the name field is a Tab stop")

	var last: Dictionary = options["backgrounds"][-1]
	(setup.find_child("Background_%d" % (options["backgrounds"].size() - 1), true, false) as Button).pressed.emit()
	await _frames(1)
	t.equal(setup.background_id, String(last["id"]), "choosing a background selects it")
	var reading := String((setup.find_child("ReadingBody", true, false) as Label).text)
	t.truth(reading.begins_with(String(last["description"])), "and the pane reads its description")
	if String(last.get("action_label", "")) != "":
		t.truth(reading.contains(String(last["action_label"])), "and names its ability")
	t.truth(String((setup.find_child("ReadingTitle", true, false) as Label).text).contains(String(last["name"]).to_upper()), "titled by name")
	(setup.find_child("Difficulty_0", true, false) as Button).pressed.emit()
	var first_difficulty := String(options["difficulties"][0]["id"])
	t.equal(setup.difficulty_id, first_difficulty, "choosing a difficulty selects it")

	# BACK abandons; BEGIN hands the picks to the campaign.
	var picks := []
	setup.begin.connect(func(difficulty: String, background: String) -> void: picks.append([difficulty, background]))
	(setup.find_child("BeginButton", true, false) as Button).pressed.emit()
	await _frames()
	t.equal(picks, [[first_difficulty, String(last["id"])]], "BEGIN starts with the picks")
	t.equal(flow.pending_difficulty, first_difficulty, "which reach the campaign")
	t.equal(flow.pending_background, String(last["id"]), "both of them")
	t.equal(flow.pending_player_name, "Ada Lovelace", "and the player's name")
	t.truth(Motion.leaving(self), "and the campaign is on its way, behind the fade")
	(menu.find_child("OptionsButton", true, false) as Button).pressed.emit()  # else it loads under the checks below
	t.truth(not Motion.leaving(self), "and a choice that stays on the menu, made in the fade, calls it off")
	menu.queue_free()
	await _frames()

	# The contextual line reads whole at 1280x720.
	root.size = Vector2i(1280, 720)
	root.content_scale_size = root.size  # the canvas a campaign leaves behind; 1920x1080 before one
	var ctx := CampaignSetupScreen.open(root, options, "contextual")
	await _frames()
	var ctx_line: Label = ctx.find_child("RoleLine", true, false)
	t.equal(ctx_line.text, "You open where the result puts you", "the contextual role is stated")
	t.truth(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(ctx_line.get_global_rect()), "and sits inside the 720 window")
	t.truth(ctx_line.get_theme_font("font").get_string_size(ctx_line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, ctx_line.get_theme_font_size("font_size")).x <= ctx_line.size.x, "on one whole line")
	var window := Rect2(Vector2.ZERO, Vector2(root.size))
	for part in ["PlayerName", "BeginButton", "BackButton", "ReadingBody"]:
		t.truth(window.encloses((ctx.find_child(part, true, false) as Control).get_global_rect()), "720: %s sits inside the window" % part)
	# Enter in the name field begins, as BEGIN does.
	var began := [false]
	ctx.begin.connect(func(_d: String, _b: String) -> void: began[0] = true)
	(ctx.find_child("PlayerName", true, false) as LineEdit).text_submitted.emit("Ada")
	t.truth(began[0], "Enter in the name field begins")
	ctx.queue_free()
	await _frames()
	flow.pending_role = "contextual"
	flow.pending_difficulty = "normal"
	flow.pending_background = "none"
	flow.pending_player_name = ""
	quit(t.finish())
