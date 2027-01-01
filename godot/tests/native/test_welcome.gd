extends SceneTree

## The Early Access welcome opens over the title on first launch and stays shut
## once the player ticks "Don't show this again", across a restart.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const TEST_PATH := "user://test_welcome.cfg"


func _initialize() -> void:
	_run.call_deferred()


func _settings() -> Node:
	var settings: Node = SettingsScript.new()
	settings.name = "Settings"
	settings.path = TEST_PATH
	settings.load_from_disk()
	root.add_child(settings)
	return settings


func _drop(node: Node) -> void:
	root.remove_child(node)
	node.free()


func _run() -> void:
	var t = TestSupportScript.new()
	# Set the real Settings autoload aside so the player's own file is never written.
	var real := root.get_node_or_null("Settings")
	if real != null:
		root.remove_child(real)
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)

	var settings := _settings()
	var host := Control.new()
	root.add_child(host)
	var panel := WelcomePanel.open_on_launch(host)
	t.truth(panel != null, "first launch opens the welcome")
	var toggle: BaseButton = panel.find_child("DontShowAgain", true, false)
	t.equal(toggle.button_pressed, false, "the box starts unticked")
	t.equal(WelcomePanel.open(host), panel, "opening again returns the same panel")
	t.equal(host.get_children().filter(func(c: Node) -> bool: return c is WelcomePanel).size(), 1, "so it never opens twice")
	var words := "\n".join(panel.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
	t.equal(words.contains("a month at a time"), false, "the clock is not described as a month at a time")
	t.truth(words.contains("Next"), "it names the Next button that moves time")
	# The game was renamed on 1 Jan 2027; the folder was not, so saves from the released builds still load.
	var folder := "%APPDATA%\\Godot\\app_userdata\\Ardenia — Ministerial Wire"
	t.truth(words.contains(folder), "it says where saves and logs are kept")
	t.truth(OS.get_user_data_dir().ends_with("Godot/app_userdata/Ardenia — Ministerial Wire"), "and the game really keeps them there (%s)" % OS.get_user_data_dir().get_file())
	t.equal(String(ProjectSettings.get_setting("application/config/name")), "State of the Republic", "under its new name")
	var headings :=panel.find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.text == "Feedback")
	t.equal(headings.size(), 0 if WelcomePanel.FEEDBACK == "" else 1, "the feedback section shows only when a channel is set")
	toggle.button_pressed = true
	_drop(host)
	_drop(settings)

	settings = _settings()
	host = Control.new()
	root.add_child(host)
	t.equal(WelcomePanel.open_on_launch(host), null, "a dismissed welcome stays shut after a restart")
	panel = WelcomePanel.open(host)
	toggle = panel.find_child("DontShowAgain", true, false)
	t.equal(toggle.button_pressed, true, "reopened from the menu, the box shows it ticked")
	toggle.button_pressed = false
	_drop(host)
	_drop(settings)

	settings = _settings()
	host = Control.new()
	root.add_child(host)
	t.truth(WelcomePanel.open_on_launch(host) != null, "unticking it brings it back on the next launch")
	_drop(host)
	_drop(settings)

	DirAccess.remove_absolute(TEST_PATH)
	if real != null:
		root.add_child(real)
	quit(t.finish())
