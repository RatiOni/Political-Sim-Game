extends SceneTree

## A minister's standing task on the Cabinet desk (L4):
## the post's tasks as a list with "No task" first, a target
## dropdown where the task is aimed at something, and nothing changed until
## the button asks. The box never changes size.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _post(game: Node, portfolio: String) -> Dictionary:
	for row: Dictionary in game.snapshot()["cabinet"]["portfolios"]:
		if row["portfolio"] == portfolio:
			return row
	return {}


func _button(box: Control, task_id: String) -> Button:
	return box.find_child("Task_%s" % (task_id if task_id != "" else "none"), true, false)


func _run() -> void:
	var t = T.new()
	t.equal(MinisterTaskBox.held_text(null, ""), "Standing task: none", "a minister with no task says so")
	t.equal(MinisterTaskBox.held_text({"name": "Audit a ministry"}, "Interior"), "Standing task: Audit a ministry (Interior)", "a task names what it is aimed at")
	t.equal(MinisterTaskBox.held_text({"name": "Keep order"}, ""), "Standing task: Keep order", "and one with no target is named alone")
	var free := {"portfolio": "Finance", "task": null, "tasks_available": [{"id": "chase_arrears", "load": 0.06}]}
	var busy: Dictionary = free.merged({"task": {"id": "x"}}, true)
	t.equal(MinisterTaskBox.give_text(free, "chase_arrears"), "Give this task", "a first task is given")
	t.equal(MinisterTaskBox.price_text(free, "chase_arrears"), "Finance workload +6%", "and shows the workload it adds")
	t.equal(MinisterTaskBox.give_text(busy, "chase_arrears"), "Change to this task", "a change is named as one")
	t.equal(MinisterTaskBox.price_text(busy, "chase_arrears"), "", "and adds no workload")
	t.equal(MinisterTaskBox.give_text(busy, ""), "End the task", "no task ends it")
	t.equal(MinisterTaskBox.price_text(busy, ""), "", "at no price")

	var h = AppHarness.new(self, "test_minister_task_box")
	var app: Node = await h.fresh("government")
	var game: Node = root.get_node("NativeGame")
	app._open_legislation()
	await h.frames(2)
	(app.find_child("CabinetButton", true, false) as Button).pressed.emit()
	await h.frames(4)
	var desk: CabinetDesk = app.find_child("CabinetPanel", true, false)
	var scroll: ScrollContainer = desk.find_child("CabinetScroll", true, false)
	var inline: MinisterTaskBox = desk.find_child("MinisterTask", true, false)
	var opener: Button = desk.find_child("TaskButton", true, false)

	# 1280x720 has no room under the file: a button opens the same box in a window.
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(6)
	desk.select("Finance")
	await h.frames(4)
	t.truth(not inline.is_visible_in_tree() and opener.is_visible_in_tree() and not CellFit.elided(opener), "720: the file offers the standing task by a button, whole")
	t.truth(scroll.get_v_scroll_bar().max_value <= scroll.size.y, "720: and the desk still fits without scrolling")
	opener.pressed.emit()
	await create_timer(0.3).timeout
	await h.frames(3)
	var windows := get_nodes_in_group(Overlay.GROUP).filter(func(o: Node) -> bool: return o.name == "MinisterTaskWindow")
	t.equal(windows.size(), 1, "720: the button opens the task window")
	var windowed: MinisterTaskBox = windows[0].find_child("MinisterTask", true, false)
	t.truth(Rect2(Vector2.ZERO, Vector2(root.size)).encloses((windows[0] as Overlay)._panel.get_global_rect()), "720: inside the screen")
	_button(windowed, "chase_arrears").pressed.emit()
	await h.frames(3)
	var frame: Rect2 = (windows[0] as Overlay)._panel.get_global_rect()
	(windowed.find_child("GiveTaskButton", true, false) as Button).pressed.emit()
	await h.frames(4)
	t.equal(String(_post(game, "Finance")["task"]["id"]), "chase_arrears", "720: giving a task from the window sets it in the game")
	t.truth((windowed.find_child("TaskHeld", true, false) as Label).text == "Standing task: Collect unpaid taxes" and (windowed.find_child("TaskLine", true, false) as Label).text != "", "720: and the window names it held, with the engine's word")
	t.truth(opener.tooltip_text.begins_with("Standing task: Collect unpaid taxes"), "720: the button's hover names it too (%s)" % opener.tooltip_text)
	t.equal((windows[0] as Overlay)._panel.get_global_rect(), frame, "720: the window keeps its size")
	# A target picked in the window survives the window being fed a new row.
	_button(windowed, "audit_ministry").pressed.emit()
	await h.frames(2)
	var window_aim: OptionButton = windowed.find_child("TaskTarget", true, false)
	window_aim.select(3)
	window_aim.item_selected.emit(3)
	await h.frames(2)
	var window_pick := String(window_aim.get_item_metadata(3))
	windowed.show_post(_post(game, "Finance"))
	await h.frames(2)
	window_aim = windowed.find_child("TaskTarget", true, false)
	t.truth(window_aim.visible and window_aim.selected == 3 and String(window_aim.get_selected_metadata()) == window_pick, "720: a target picked in the window is kept when the window is refreshed (%d)" % window_aim.selected)
	_button(windowed, "").pressed.emit()
	await h.frames(2)
	(windowed.find_child("GiveTaskButton", true, false) as Button).pressed.emit()
	await h.frames(4)
	t.truth(_post(game, "Finance")["task"] == null, "720: and ending it there clears it")
	(windows[0] as Overlay).close()
	await create_timer(0.35).timeout
	await h.frames(2)

	# 1920x1080 has the room: the box stands under the file.
	root.size = Vector2i(1920, 1080)
	app._resize_layout()
	await h.frames(6)
	desk.select("Finance")
	await h.frames(4)
	var box := inline
	var tag := "1080"
	var post := _post(game, "Finance")
	var offered: Array = post["tasks_available"]
	t.truth(box.is_visible_in_tree() and not opener.visible, "%s: the Finance minister's file shows the standing task itself" % tag)
	t.truth(scroll.get_v_scroll_bar().max_value <= scroll.size.y, "%s: all of it without scrolling" % tag)
	t.equal(box.find_child("TaskRows", true, false).get_child_count(), offered.size() + 1, "%s: every task the post offers, and no task" % tag)
	t.equal((box.find_child("TaskHeld", true, false) as Label).text, "Standing task: none", "%s: none is held" % tag)
	t.truth(_button(box, "").text == "No task" and (box.find_child("GiveTaskButton", true, false) as Button).disabled, "%s: so nothing can be ended" % tag)
	var room: Vector2 = box.size
	var desk_rect := desk.get_global_rect()
	for other: Dictionary in game.snapshot()["cabinet"]["portfolios"]:
		desk.select(String(other["portfolio"]))
		await h.frames(4)
		for task: Dictionary in other["tasks_available"]:
			var pick := _button(box, String(task["id"]))
			t.truth(pick != null and not CellFit.elided(pick), "%s: %s is listed whole" % [tag, task["id"]])
			pick.pressed.emit()
			await h.frames(3)
			var line: Label = box.find_child("TaskLine", true, false)
			t.truth(line.text == String(task["line"]) and line.get_visible_line_count() >= line.get_line_count(), "%s: %s says what it does, whole (%d of %d lines)" % [tag, task["id"], line.get_visible_line_count(), line.get_line_count()])
			var aim: OptionButton = box.find_child("TaskTarget", true, false)
			t.equal(aim.visible, String(task["target_kind"]) != "", "%s: a target is asked only where the task has one (%s)" % [tag, task["id"]])
			t.truth(not aim.visible or aim.item_count > 0, "%s: with something to aim it at" % tag)
			var give: Button = box.find_child("GiveTaskButton", true, false)
			t.truth(not give.disabled and give.text == "Give this task" and not CellFit.elided(give), "%s: it can be given (%s)" % [tag, give.text])
			var cost: Label = box.find_child("TaskPrice", true, false)
			t.truth(cost.text == "%s workload +6%%" % PortfolioName.of(other["portfolio"]) and cost.get_theme_font("font").get_string_size(cost.text, HORIZONTAL_ALIGNMENT_LEFT, -1, cost.get_theme_font_size("font_size")).x <= cost.size.x + 1.0, "%s: its price whole (%s)" % [tag, cost.text])
			t.equal(box.size, room, "%s: the box keeps its size on %s" % [tag, task["id"]])
			t.equal(desk.get_global_rect(), desk_rect, "%s: and the desk too" % tag)
			t.truth(_post(game, String(other["portfolio"]))["task"] == null, "%s: looking changes nothing" % tag)
		_button(box, "").pressed.emit()
		await h.frames(2)
	desk.select("Economy")
	await h.frames(3)
	# A day passing must not move the target the player picked (it reset to the first, so a
	# player who picked one region and waited gave the task to another).
	_button(box, "jobs_drive").pressed.emit()
	await h.frames(2)
	var picked_aim: OptionButton = box.find_child("TaskTarget", true, false)
	picked_aim.select(4)
	picked_aim.item_selected.emit(4)
	await h.frames(2)
	var picked := String(picked_aim.get_item_metadata(4))
	game.invalidate_snapshot()
	app.apply_snapshot(game.snapshot())
	await h.frames(4)
	picked_aim = box.find_child("TaskTarget", true, false)
	t.truth(picked != "" and picked_aim.selected == 4 and String(picked_aim.get_selected_metadata()) == picked, "a fresh snapshot keeps the target the player picked (%d)" % picked_aim.selected)
	t.truth(_button(box, "jobs_drive").get_meta("active", false), "and the task they were looking at")
	(box.find_child("GiveTaskButton", true, false) as Button).pressed.emit()
	await h.frames(4)
	t.equal(String(_post(game, "Economy")["task"]["target"]), picked, "and that target is the one sent")
	# Another task of the post starts from its own first target, not this one's pick.
	_button(box, "").pressed.emit()
	await h.frames(2)
	(box.find_child("GiveTaskButton", true, false) as Button).pressed.emit()
	await h.frames(4)
	t.truth(_post(game, "Economy")["task"] == null, "sanity: the task is ended again")
	_button(box, "jobs_drive").pressed.emit()
	await h.frames(2)
	t.equal((box.find_child("TaskTarget", true, false) as OptionButton).selected, 4, "the pick is remembered for that task while the desk is open")
	# The longest held line: a jobs drive in the region with the longest name.
	_button(box, "jobs_drive").pressed.emit()
	await h.frames(2)
	var regions: OptionButton = box.find_child("TaskTarget", true, false)
	var longest := 0
	for i in regions.item_count:
		if regions.get_item_text(i).length() > regions.get_item_text(longest).length():
			longest = i
	regions.select(longest)
	regions.item_selected.emit(longest)
	await h.frames(2)
	(box.find_child("GiveTaskButton", true, false) as Button).pressed.emit()
	await h.frames(4)
	var named: Label = box.find_child("TaskHeld", true, false)
	t.truth(named.text == "Standing task: Jobs drive in a region (%s)" % regions.get_item_text(longest) and named.get_visible_line_count() >= named.get_line_count(), "the longest held task reads whole (%s, %d of %d lines)" % [named.text, named.get_visible_line_count(), named.get_line_count()])
	t.truth(not CellFit.elided(_button(box, "jobs_drive")), "and its row is whole")
	t.equal(box.size, room, "in the same room")
	t.truth(scroll.get_v_scroll_bar().max_value <= scroll.size.y, "with the desk still unscrolled")
	_button(box, "").pressed.emit()
	await h.frames(2)
	(box.find_child("GiveTaskButton", true, false) as Button).pressed.emit()
	await h.frames(4)
	desk.select("Finance")
	await h.frames(3)

	# Giving, changing the target, and ending a task.
	_button(box, "chase_arrears").pressed.emit()
	await h.frames(3)
	(box.find_child("GiveTaskButton", true, false) as Button).pressed.emit()
	await h.frames(4)
	t.equal(String(_post(game, "Finance")["task"]["id"]), "chase_arrears", "giving a task sets it in the game")
	t.equal((box.find_child("TaskHeld", true, false) as Label).text, "Standing task: Collect unpaid taxes", "the box names it held, in words")
	t.truth((box.find_child("GiveTaskButton", true, false) as Button).disabled, "it cannot be given twice")
	t.equal((box.find_child("TaskLine", true, false) as Label).text, String(_post(game, "Finance")["task"]["effect_line"]), "with the engine's word on it")
	t.equal(box.size, room, "at the same size")

	_button(box, "audit_ministry").pressed.emit()
	await h.frames(3)
	var target: OptionButton = box.find_child("TaskTarget", true, false)
	t.truth(target.visible and target.item_count == game.snapshot()["cabinet"]["portfolios"].size(), "an audit asks which ministry (%d)" % target.item_count)
	t.equal((box.find_child("GiveTaskButton", true, false) as Button).text, "Change to this task", "a change is named as one")
	target.select(1)
	target.item_selected.emit(1)
	await h.frames(2)
	var aimed := String(target.get_item_metadata(1))
	(box.find_child("GiveTaskButton", true, false) as Button).pressed.emit()
	await h.frames(4)
	var held: Dictionary = _post(game, "Finance")["task"]
	t.truth(held["id"] == "audit_ministry" and held["target"] == aimed, "the task is aimed where the dropdown said (%s)" % held["target"])
	t.equal((box.find_child("TaskHeld", true, false) as Label).text, "Standing task: Audit a ministry (%s)" % target.get_item_text(1), "and the box says where")
	t.truth(target.selected == 1 and (box.find_child("GiveTaskButton", true, false) as Button).disabled, "the same task at the same target cannot be given again")
	target.select(2)
	target.item_selected.emit(2)
	await h.frames(2)
	t.truth(not (box.find_child("GiveTaskButton", true, false) as Button).disabled, "but another target can")

	_button(box, "").pressed.emit()
	await h.frames(3)
	var end: Button = box.find_child("GiveTaskButton", true, false)
	t.truth(end.text == "End the task" and not end.disabled, "a held task can be ended")
	t.equal((box.find_child("TaskPrice", true, false) as Label).text, "", "at no price")
	end.pressed.emit()
	await h.frames(4)
	t.truth(_post(game, "Finance")["task"] == null, "ending it clears it in the game")
	t.truth((box.find_child("TaskLine", true, false) as Label).text == "The task is ended." and (box.find_child("TaskHeld", true, false) as Label).text == "Standing task: none", "and the box says so")
	t.equal(box.size, room, "still the same size")

	# A task the engine refuses says why and cannot be given; a vacant post has no task.
	var refused := _post(game, "Finance").duplicate(true)
	refused["tasks_available"][0]["eligible"] = false
	refused["tasks_available"][0]["reason"] = "Finance would reach 104% of capacity."
	box.show_post(refused)
	_button(box, String(refused["tasks_available"][0]["id"])).pressed.emit()
	await h.frames(3)
	t.truth((box.find_child("GiveTaskButton", true, false) as Button).disabled, "a refused task cannot be given")
	t.equal((box.find_child("TaskLine", true, false) as Label).text, "Finance would reach 104% of capacity.", "and the box says why")
	box.show_post({"portfolio": "Finance", "incumbent": null})
	t.truth(not box.visible, "a vacant post shows no task")

	# A shortlist's cards take the room: the box gives way to its button.
	app._cabinet_result(game.issue_cabinet_shortlist("Finance"))
	desk.select("Finance")
	await h.frames(6)
	t.truth(not (_post(game, "Finance")["candidates"] as Array).is_empty(), "sanity: a shortlist is drawn")
	t.truth(not inline.is_visible_in_tree() and opener.is_visible_in_tree(), "with a shortlist showing the task is behind its button")
	t.truth(scroll.get_v_scroll_bar().max_value <= scroll.size.y, "and the desk still shows whole at 1920x1080")
	h.finish()
	quit(t.finish())
