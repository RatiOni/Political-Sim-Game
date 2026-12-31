class_name MinisterTaskBox
extends HBoxContainer

## A minister's standing task (lesson L4), on the Cabinet desk under the file:
## the tasks the post offers as a list, with "No task" first. Picking one shows
## what it does and, where it is aimed at something, a dropdown of targets;
## nothing changes until the button asks (`task_requested`). The engine's row
## (`task`, `tasks_available`) says what is held and what may be given.
## Two columns, the list and what the picked task does, so the whole of it
## stands under the file at 1920x1080. Every part has a fixed size, so no task
## or reason moves what is below. Where the desk has no room for it (1280x720,
## or a shortlist's cards showing) the same box opens in a window (`open_window`).

signal task_requested(portfolio: String, task_id: String, target: String)

const TASKS := 4  # "No task" and the three a post offers at most
const ROW := 28.0
const LINE := 20.0
const WIDTH := 290.0
const NONE := ""

## What a targeted task can be aimed at: {"region" | "ministry" | "country": [[id, name]]}.
var targets: Dictionary = {}
var _post: Dictionary = {}
## The task being looked at, by portfolio; the held one until another is picked.
var _viewed: Dictionary = {}
## The target the player picked, by portfolio and task. The desk refreshes every
## day the clock runs, and a refresh must not move a pick the player has not sent.
var _aimed: Dictionary = {}
var _held := Label.new()
var _rows := VBoxContainer.new()
var _target := OptionButton.new()
var _line := Label.new()
var _price := Label.new()
var _give := CellButton.new()
## The engine's word on the last request, shown in the task's line until another task is picked.
var _word := ""


func _init() -> void:
	name = "MinisterTask"
	add_theme_constant_override("separation", 16)
	var list := VBoxContainer.new()
	list.name = "TaskList"
	list.add_theme_constant_override("separation", 2)
	add_child(list)
	var detail := VBoxContainer.new()
	detail.name = "TaskDetail"
	detail.add_theme_constant_override("separation", 2)
	add_child(detail)
	# The held task in words, over two lines: a region's name can be long. It is
	# the section's heading too; a separate one did not fit under the file.
	_held.name = "TaskHeld"
	_fixed(_held, 2)
	list.add_child(_held)
	_rows.name = "TaskRows"
	_rows.custom_minimum_size.y = TASKS * ROW
	_rows.add_theme_constant_override("separation", 0)
	list.add_child(_rows)
	var target_room := Control.new()
	target_room.name = "TargetRoom"
	target_room.custom_minimum_size = Vector2(WIDTH, 32)
	_target.name = "TaskTarget"
	_target.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_target.fit_to_longest_item = false
	_target.clip_text = true
	_target.item_selected.connect(func(_index: int) -> void:
		_aimed[_aim_key()] = _chosen_target()
		_word = ""
		_show())
	target_room.add_child(_target)
	detail.add_child(target_room)
	_line.name = "TaskLine"
	_fixed(_line, 2)  # in the desk's own face: the reading face is taller and two of its lines did not fit
	detail.add_child(_line)
	# The price on its own line: with it the button was wider than its column.
	_price.name = "TaskPrice"
	_fixed(_price, 1)
	detail.add_child(_price)
	_give.name = "GiveTaskButton"
	_give.custom_minimum_size = Vector2(WIDTH, 32)
	_give.pressed.connect(func() -> void:
		task_requested.emit(String(_post.get("portfolio", "")), _viewed_id(), _chosen_target()))
	detail.add_child(_give)


## The box in a window of its own, for `post`. Returns the box, so the caller can
## listen to it and feed it the next row.
static func open_window(host: Node, post: Dictionary, aims: Dictionary) -> MinisterTaskBox:
	var window := Overlay.new()
	window.name = "MinisterTaskWindow"
	window.set_title("%s minister" % PortfolioName.of(post.get("portfolio", "")))
	var box := MinisterTaskBox.new()
	box.targets = aims
	window.body.add_child(box)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	var close_button := CellButton.new()
	close_button.name = "CloseTaskButton"
	close_button.text = "Close"
	close_button.custom_minimum_size = Vector2(160, 44)
	close_button.pressed.connect(window.close)
	footer.add_child(close_button)
	window.body.add_child(footer)
	host.add_child(window)
	box.show_post(post)  # rows are made in the tree: made before it they take the stock button's height
	return box


## A wrapping label of exactly `lines` lines, whatever it says.
func _fixed(label: Label, lines: int) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if lines > 1 else TextServer.AUTOWRAP_OFF
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.custom_minimum_size = Vector2(WIDTH, lines * LINE)


## `post`: one row of the cabinet model's `portfolios`.
func show_post(post: Dictionary) -> void:
	_post = post
	visible = post.get("incumbent") is Dictionary
	if not visible:
		return
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var offered: Array = [{"id": NONE, "name": "No task"}]
	offered.append_array((post.get("tasks_available", []) as Array).slice(0, TASKS - 1))
	for task: Dictionary in offered:
		var id := String(task.get("id", ""))
		var row := CellButton.new()
		row.name = "Task_%s" % (id if id != NONE else "none")
		row.text = String(task.get("name", ""))  # which one is held is said in words on the line above
		row.custom_minimum_size = Vector2(0, ROW)
		row.set_meta("active", id == _viewed_id())
		row.pressed.connect(_view.bind(id))
		_rows.add_child(row)
	_fill_targets()
	_show()


func set_status(message: String) -> void:
	_word = message
	_show()


static func held_text(task: Variant, target_name: String) -> String:
	if not (task is Dictionary):
		return "Standing task: none"
	return "Standing task: %s" % String(task.get("name", "")) + (" (%s)" % target_name if target_name != "" else "")


## The button's words: what pressing it would do.
static func give_text(post: Dictionary, viewed: String) -> String:
	if viewed == NONE:
		return "End the task"
	return "Change to this task" if post.get("task") is Dictionary else "Give this task"


## What the button costs: a first task adds to the ministry's workload; a change
## or an end adds nothing, since the ministry already carries it.
static func price_text(post: Dictionary, viewed: String) -> String:
	if viewed == NONE or post.get("task") is Dictionary:
		return ""
	for task: Dictionary in post.get("tasks_available", []):
		if String(task.get("id", "")) == viewed:
			return CostLabel.text({"currency": "ministry", "added_load": float(task.get("load", 0.0)), "portfolio": post.get("portfolio", "")})
	return ""


func _held_id() -> String:
	var task: Variant = _post.get("task")
	return String(task.get("id", "")) if task is Dictionary else NONE


func _held_target() -> String:
	var task: Variant = _post.get("task")
	return String(task.get("target", "")) if task is Dictionary else ""


func _viewed_id() -> String:
	var id := String(_viewed.get(String(_post.get("portfolio", "")), _held_id()))
	return id if id == NONE or not _viewed_task(id).is_empty() else _held_id()


func _viewed_task(id: String) -> Dictionary:
	for task: Dictionary in _post.get("tasks_available", []):
		if String(task.get("id", "")) == id:
			return task
	return {}


func _view(task_id: String) -> void:
	_viewed[String(_post.get("portfolio", ""))] = task_id
	_word = ""
	show_post(_post)


func _kind() -> String:
	return String(_viewed_task(_viewed_id()).get("target_kind", ""))


func _aim_key() -> String:
	return "%s/%s" % [_post.get("portfolio", ""), _viewed_id()]


## The dropdown for the viewed task, on the target the player picked for it; with
## no pick (or one no longer offered), on the held target when the held task is
## viewed, else on the first.
func _fill_targets() -> void:
	var kind := _kind()
	_target.visible = kind != ""
	_target.clear()
	var held := _held_target() if _viewed_id() == _held_id() else ""
	for pair: Array in targets.get(kind, []):
		_target.add_item(String(pair[1]))
		_target.set_item_metadata(_target.item_count - 1, String(pair[0]))
	for choice: String in [held, String(_aimed.get(_aim_key(), ""))]:  # the pick last, so it wins while it is still offered
		for i in _target.item_count:
			if choice != "" and String(_target.get_item_metadata(i)) == choice:
				_target.select(i)


func _chosen_target() -> String:
	return String(_target.get_selected_metadata()) if _target.visible and _target.selected >= 0 else ""


func _target_name(kind: String, id: String) -> String:
	for pair: Array in targets.get(kind, []):
		if String(pair[0]) == id:
			return String(pair[1])
	return id


func _show() -> void:
	var viewed := _viewed_id()
	var task := _viewed_task(viewed)
	var held: Variant = _post.get("task")
	var held_kind := String(_viewed_task(_held_id()).get("target_kind", ""))
	_held.text = held_text(held, _target_name(held_kind, _held_target()) if _held_target() != "" else "")
	_give.text = give_text(_post, viewed)
	_price.text = price_text(_post, viewed)
	var same := viewed == _held_id() and _chosen_target() == _held_target()
	var why := String(task.get("reason", "")) if viewed != NONE and not bool(task.get("eligible", true)) else ""
	_give.disabled = same or why != "" or (_target.visible and _target.item_count == 0)
	# One two-line place for words: the engine's answer, else why the task is
	# refused, else what it does (a second place did not fit under the file).
	var does := String(task.get("line", "")) if viewed != NONE else "The minister works to no standing task."
	_line.text = _word if _word != "" else (why if why != "" else does)
