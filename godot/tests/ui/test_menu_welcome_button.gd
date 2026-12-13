extends SceneTree

## QA plan item 1 (18 Nov review): the title menu's Welcome *button* opens the
## welcome once, and a ticked "Don't show this again" survives a restart while
## the button still reopens it, shown ticked.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const SettingsScript = preload("res://scripts/settings.gd")
const TEST_PATH := "user://test_menu_welcome_button.cfg"


func _initialize() -> void:
	_run.call_deferred()


func _settings() -> Node:
	var settings: Node = SettingsScript.new()
	settings.name = "Settings"
	settings.path = TEST_PATH
	settings.load_from_disk()
	root.add_child(settings)
	return settings


func _menu() -> Node:
	var menu: Node = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await process_frame
	await process_frame
	return menu


func _panels(menu: Node) -> Array:
	return menu.get_children().filter(func(c: Node) -> bool: return c is WelcomePanel and not c.is_queued_for_deletion())


func _drop(node: Node) -> void:
	root.remove_child(node)
	node.free()


func _run() -> void:
	var t = TestSupportScript.new()
	# The player's own settings are set aside and never written.
	var real := root.get_node_or_null("Settings")
	if real != null:
		root.remove_child(real)
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)

	var settings := _settings()
	var menu: Node = await _menu()
	t.equal(_panels(menu).size(), 1, "first launch: the welcome opens over the menu")
	# The close fades before it frees; wait for the panel to leave, not for frames.
	var first: WelcomePanel = _panels(menu)[0]
	first.close()
	await first.tree_exited
	t.equal(_panels(menu).size(), 0, "sanity: closed")
	var button: Button = menu.find_child("WelcomeButton", true, false)
	t.truth(button != null and button.is_visible_in_tree(), "the menu shows a Welcome button")
	button.pressed.emit()
	await process_frame
	t.equal(_panels(menu).size(), 1, "pressing it opens the welcome")
	button.pressed.emit()
	await process_frame
	t.equal(_panels(menu).size(), 1, "pressing it again never opens a second")
	# ...nor pressing it while a closed one is still fading out.
	(_panels(menu)[0] as WelcomePanel).close()
	button.pressed.emit()
	await process_frame
	button.pressed.emit()
	await process_frame
	t.equal(_panels(menu).filter(func(p: Node) -> bool: return p.is_in_group(Overlay.GROUP)).size(), 1, "pressing it during a fade-out opens exactly one")
	var open_now: Array = _panels(menu).filter(func(p: Node) -> bool: return p.is_in_group(Overlay.GROUP))
	var toggle: BaseButton = (open_now[0] as Node).find_child("DontShowAgain", true, false)
	toggle.button_pressed = true
	_drop(menu)
	_drop(settings)

	settings = _settings()
	menu = await _menu()
	t.equal(_panels(menu).size(), 0, "after a restart, a dismissed welcome stays shut")
	(menu.find_child("WelcomeButton", true, false) as Button).pressed.emit()
	await process_frame
	t.equal(_panels(menu).size(), 1, "but the button still opens it")
	t.truth((_panels(menu)[0].find_child("DontShowAgain", true, false) as BaseButton).button_pressed, "shown ticked")
	_drop(menu)
	_drop(settings)

	DirAccess.remove_absolute(TEST_PATH)
	if real != null:
		root.add_child(real)
	quit(t.finish())
