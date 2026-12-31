class_name Motion
extends RefCounted

## The game's shared movement.
## Short and never in the way: input works from the first frame, a new change
## replaces a running one, and Reduced motion makes every one a cut. Only tint
## moves, so nothing on the dashboard changes size or place.

const FADE_S := 0.15     # a desk, a panel or a map coming into view
const FADE_FROM := 0.25  # it is there on the next frame, then settles
const EASE_S := 0.1      # a button answering the pointer
const HOVER_FROM := 0.6
const PRESS_FROM := 0.5
const OUT_S := 0.12      # down into dark between menu and campaign
const IN_S := 0.16
const CURTAIN := "SceneCurtain"
const _TWEEN := "motion_tween"
const _SHOWN := "motion_shown"
const _EASED := "motion_eased"


## Fades `item` in each time it turns visible.
static func fade_on_show(item: CanvasItem) -> void:
	item.set_meta(_SHOWN, item.visible)
	item.visibility_changed.connect(func() -> void:
		if item.visible and not item.get_meta(_SHOWN):
			_run(item, "modulate:a", FADE_FROM, FADE_S)
		item.set_meta(_SHOWN, item.visible))


## Buttons ease in under the pointer and dip when pressed: every one under
## `root`, including those built later.
static func ease_buttons(root: Node) -> void:
	for node in root.find_children("*", "BaseButton", true, false):
		_ease(node as BaseButton)
	var tree := root.get_tree()
	var later := func(node: Node) -> void:
		if node is BaseButton and root.is_ancestor_of(node):
			_ease(node as BaseButton)
	tree.node_added.connect(later)
	root.tree_exiting.connect(func() -> void: tree.node_added.disconnect(later), CONNECT_ONE_SHOT)


static func _ease(button: BaseButton) -> void:
	# A duplicated button copies the mark but not the hooks: mark by identity.
	if button.get_meta(_EASED, 0) == button.get_instance_id():
		return
	button.set_meta(_EASED, button.get_instance_id())
	button.mouse_entered.connect(func() -> void: _pulse(button, HOVER_FROM))
	button.button_down.connect(func() -> void: _pulse(button, PRESS_FROM))


static func _pulse(button: BaseButton, from: float) -> void:
	if not button.disabled:
		# modulate, not self_modulate: the tier rows' words are child labels
		_run(button, "modulate:a", from, EASE_S)


static func _run(item: CanvasItem, property: String, from: float, seconds: float) -> void:
	if item.has_meta(_TWEEN):  # get_meta with a null default still raises
		(item.get_meta(_TWEEN) as Tween).kill()
	if not item.is_inside_tree() or Overlay.reduced_motion(item):
		item.set_indexed(property, 1.0)
		return
	item.set_indexed(property, from)
	var tween := item.create_tween()
	tween.tween_property(item, property, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	item.set_meta(_TWEEN, tween)


## Menu to campaign and back: down into dark, load off the main thread, up
## again. Called again while one is running, the newest path wins.
static func change_scene(from: Node, path: String) -> void:
	var tree := from.get_tree()
	var curtain := _curtain(tree)
	if curtain == null:
		if Overlay.reduced_motion(from):
			tree.change_scene_to_file.call_deferred(path)
			return
		curtain = Curtain.new()
		curtain.name = CURTAIN
		tree.root.add_child(curtain)
	curtain.go(path)


## A scene change is still on its way (the dark has not handed over yet).
static func leaving(tree: SceneTree) -> bool:
	var curtain := _curtain(tree)
	return curtain != null and curtain._path != ""


## A choice that stays on this screen, made during the fade, wins: the dark lifts.
static func cancel_change(tree: SceneTree) -> void:
	var curtain := _curtain(tree)
	if curtain != null:
		curtain._path = ""


static func _curtain(tree: SceneTree) -> Curtain:
	return tree.root.get_node_or_null(CURTAIN) as Curtain


## Lives on the root, above both scenes, and frees itself when the new one is
## lit. It never takes input.
class Curtain extends CanvasLayer:
	var _shade := ColorRect.new()
	var _path := ""
	var _hold := 0
	var _asked: Array[String] = []  # loads requested and not yet collected

	func _init() -> void:
		layer = 128
		_shade.name = "Shade"
		_shade.color = Color(UiPalette.WINDOW, 0.0)
		_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_shade)

	func go(path: String) -> void:
		if not _asked.has(path) and ResourceLoader.load_threaded_request(path) == OK:
			_asked.append(path)
		_path = path

	func _process(delta: float) -> void:
		var step := minf(delta, 1.0 / 30.0)  # the new scene's first frame is long
		if _path != "":
			_shade.color.a = move_toward(_shade.color.a, 1.0, step / Motion.OUT_S)
			if _shade.color.a >= 1.0 and ResourceLoader.load_threaded_get_status(_path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				_swap()
		elif _hold > 0:
			_hold -= 1
		else:
			_shade.color.a = move_toward(_shade.color.a, 0.0, step / Motion.IN_S)
			# Unused loads (a cancelled or replaced choice) finish first: collecting
			# one still loading would stall the frame.
			if _shade.color.a <= 0.0 and not _asked.any(_still_loading):
				name = "LiftedCurtain"  # a change asked this frame must not find it
				queue_free()

	func _still_loading(path: String) -> bool:
		return ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS

	func _swap() -> void:
		var path := _path
		_path = ""
		_hold = 2  # the new scene is added at the end of this frame and drawn on the next
		var packed: PackedScene = null
		if _asked.has(path):
			_asked.erase(path)
			packed = ResourceLoader.load_threaded_get(path) as PackedScene
		if packed != null:
			get_tree().change_scene_to_packed(packed)
		else:
			get_tree().change_scene_to_file(path)  # the engine says why

	## A load still waiting when the curtain goes is collected, not abandoned.
	func _exit_tree() -> void:
		for path in _asked:
			ResourceLoader.load_threaded_get(path)
