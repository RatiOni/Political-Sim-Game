extends Node

## The host for on-screen moments (a division, election night, a ribbon). One
## at a time, in order. While one is up it sits in the overlay group, so the
## clock holds and the dashboard keys rest; Escape skips it.
##
## A moment is a full-screen Control with a `finished` signal. skip() (Escape)
## ends it, or jumps to its end state and ends on the next skip; either way it
## decides what not watching decides. close() (the tests) always ends it. It may
## have can_show() to wait for its turn, such as the map being on screen.
##
## Each feature is one optional file under features/: setup(stage),
## on_snapshot(stage, snapshot) and reset() are each optional too.

const FEATURE_DIR := "res://scripts/ui/stage/features/"
const FEATURES := ["division", "election_night", "campaign_bus", "coalition_table",
	"ribbon", "replay", "office", "square"]
const FADE_S := 0.18

var host: Control
var features := {}
var _queue: Array[Control] = []
var _current: Frame


func setup(app: Control) -> void:
	host = app
	for feature_name in FEATURES:
		var path := "%s%s.gd" % [FEATURE_DIR, feature_name]
		if ResourceLoader.exists(path):
			var feature: Object = (load(path) as GDScript).new()
			if feature.has_method("setup"):
				feature.setup(self)
			features[feature_name] = feature


func on_snapshot(snapshot: Dictionary) -> void:
	for feature in features.values():
		if feature.has_method("on_snapshot"):
			feature.on_snapshot(self, snapshot)


func show_moment(moment: Control) -> void:
	_queue.append(moment)
	_advance()


func busy() -> bool:
	return _current != null or not _queue.is_empty()


## A load or a new campaign: nothing on screen or waiting is news any more.
func reset() -> void:
	_drop_queue()
	if _current != null:
		_current.leave(false)
		_current = null
	for feature in features.values():
		if feature.has_method("reset"):
			feature.reset()


func _process(_delta: float) -> void:
	if _current == null and not _queue.is_empty():
		_advance()


func _advance() -> void:
	if _current != null or host == null or Overlay.any_open(get_tree()):
		return
	for i in _queue.size():
		var moment := _queue[i]
		if moment.has_method("can_show") and not moment.can_show():
			continue
		_queue.remove_at(i)
		_current = Frame.new(moment)
		_current.done.connect(_on_done.bind(_current))
		host.add_child(_current)
		return


func _on_done(frame: Frame) -> void:
	if frame != _current:
		return
	_current = null
	# The term report and the epilogue wait while anything covers the dashboard.
	if host.has_method("_notice_campaign_ending"):
		host._notice_campaign_ending.call_deferred()


func _drop_queue() -> void:
	for moment in _queue:
		moment.queue_free()
	_queue.clear()


func _exit_tree() -> void:
	_drop_queue()


## Holds one moment: the clock hold, Escape and the soft fade in and out.
class Frame extends Control:
	signal done

	var moment: Control
	var _tween: Tween

	func _init(content: Control) -> void:
		name = "StageFrame"
		moment = content
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP
		add_to_group(Overlay.GROUP)
		moment.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		moment.connect("finished", leave.bind(true), CONNECT_ONE_SHOT)
		add_child(moment)

	func _ready() -> void:
		var focus := get_viewport().gui_get_focus_owner()
		if focus != null and not is_ancestor_of(focus):
			focus.release_focus()
		if not Overlay.reduced_motion(self):
			modulate.a = 0.0
			_tween = create_tween()
			_tween.tween_property(self, "modulate:a", 1.0, FADE_S)

	func close() -> void:
		if not is_in_group(Overlay.GROUP):
			return
		_skip()
		leave(true)

	func leave(softly: bool) -> void:
		if not is_in_group(Overlay.GROUP):
			return
		remove_from_group(Overlay.GROUP)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for child in find_children("*", "Control", true, false):
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_process_input(false)
		if _tween != null:
			_tween.kill()
		done.emit()
		if not softly or Overlay.reduced_motion(self):
			queue_free()
			return
		_tween = create_tween()
		_tween.tween_property(self, "modulate:a", 0.0, FADE_S)
		_tween.tween_callback(queue_free)

	func _skip() -> void:
		if moment.has_method("skip"):
			moment.skip()

	func _input(event: InputEvent) -> void:
		if not is_in_group(Overlay.GROUP):
			return
		var open := get_tree().get_nodes_in_group(Overlay.GROUP)
		if open.is_empty() or open[-1] != self:
			return  # a newer overlay above has the keys
		if event.is_action_pressed("back"):
			get_viewport().set_input_as_handled()
			_skip()
		elif event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
			get_viewport().set_input_as_handled()
			FocusRing.step(self, not event.is_action_pressed("ui_focus_prev"), true)
