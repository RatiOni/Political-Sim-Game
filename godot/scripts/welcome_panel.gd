class_name WelcomePanel
extends Overlay

## The Early Access note: what the game is, how a month goes, and where to send
## feedback. Opens over the title screen on first launch until the player ticks
## "Don't show this again"; the menu's Welcome button reopens it any time.

const KEY := "welcome/dismissed"
## Where players send feedback. Empty hides the Feedback section until a
## channel is chosen.
const FEEDBACK := ""
const PARAGRAPHS := [
	["Early Access", "This is an early build. Things will change, break and be rebalanced, and saves may not carry over between versions."],
	["What this is", "A political sandbox. It is 1993, and Ardenia is a fragile state the Union left behind. You can govern it or oppose its government. Before a law changes anyone's life, it has to get past the blocs in parliament, the money, the ministries and the regions. Losing office does not end the game: you carry on from opposition."],
	["How time passes", "Press Next to go to the next date on the calendar; the button shows which date that is. You can also let the clock run and pause it whenever you like. The dashboard shows the state of the country and what is waiting for you. Table a bill, win the votes for it, then watch it reach the regions. Every promise you make and every law you pass goes on the trail of commitments, and people remember them."],
]


static func should_show(settings: Node) -> bool:
	return not bool(settings.get_value(KEY))


## Called by the title screen as it opens: the panel, or null once dismissed.
static func open_on_launch(host: Node) -> WelcomePanel:
	var settings := host.get_node_or_null("/root/Settings")
	if settings == null or not should_show(settings):
		return null
	return open(host)


static func open(host: Node) -> WelcomePanel:
	# Never two at once. A panel still fading out has left the group, and a
	# new one may have taken another name while it fades.
	for existing in host.get_children():
		if existing is WelcomePanel and existing.is_in_group(GROUP):
			return existing
	var panel := WelcomePanel.new()
	panel.name = "WelcomePanel"
	panel.set_title("Welcome")
	var settings := host.get_node("/root/Settings")
	for item: Array in PARAGRAPHS:
		panel._section(item[0])
		panel._prose(item[1])
	# The folder follows the project's name, so the line cannot drift from it.
	panel._prose("Saves and logs are kept in %APPDATA%\\Godot\\app_userdata\\" + String(ProjectSettings.get_setting("application/config/name")) + "\\")
	if FEEDBACK != "":
		panel._section("Feedback")
		panel._prose(FEEDBACK)
	var dismiss := CellToggle.new()
	dismiss.name = "DontShowAgain"
	dismiss.text = "Don't show this again"
	dismiss.custom_minimum_size = Vector2(520, 32)
	dismiss.button_pressed = not should_show(settings)
	dismiss.toggled.connect(func(on: bool) -> void: settings.set_value(KEY, on))
	panel.body.add_child(dismiss)
	var begin := CellButton.new()
	begin.name = "Close"
	begin.text = "Close"
	begin.custom_minimum_size = Vector2(520, 40)
	begin.pressed.connect(panel.close)
	panel.body.add_child(begin)
	host.add_child(panel)
	begin.grab_focus.call_deferred()
	return panel


func _section(text: String) -> void:
	var heading := Label.new()
	heading.theme_type_variation = &"Headline"
	heading.set_meta("keep_case", true)
	heading.text = text
	body.add_child(heading)


func _prose(text: String) -> void:
	var line := Label.new()
	line.theme_type_variation = &"Prose"
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size = Vector2(520, 0)
	line.text = text
	body.add_child(line)
