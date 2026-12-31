extends SceneTree

## Every picture in the game, for review, in one short run: the twelve towns by
## day and by night (and in revolt or in winter where that changes them), the
## desk rooms, the menu, the front-page motifs, the ending, the election card and
## both maps. The window is parked off the desktop.
## Usage: --script res://tools/scene_art_capture.gd -- --out=DIR [--only=REGEX]
## Names: town_<id>, town_<id>_<state>, room_<name>, menu, front_page, epilogue, map_*.

const PANEL := Vector2(1552, 380)   # the region dossier's picture at 1920x1080
const ROOMS := ["treasury", "parliament", "foreign", "records", "situation", "opposition"]
## Extra states: the figures that differ from a town at rest.
const STATES := {
	"zavost_revolt": {"id": "zavost", "pressure": 0.85, "unemployment": 0.22},
	"vetrenka_lost": {"id": "vetrenka", "development": 0.05, "state_reach": 0.04, "pressure": 0.9, "unemployment": 0.22},
	"sela_poor": {"id": "sela", "development": 0.25, "state_reach": 0.3, "unemployment": 0.2},
	"sela_winter": {"id": "sela", "month": 1},
	"sela_spring": {"id": "sela", "month": 4},
	"sela_autumn": {"id": "sela", "month": 10},
	"sela_revolt": {"id": "sela", "pressure": 0.85, "unemployment": 0.22},
	"vashtera_winter": {"id": "vashtera", "month": 1},
	"kelvet_revolt": {"id": "kelvet", "pressure": 0.85, "unemployment": 0.22},
	"mining_basin_winter": {"id": "mining_basin", "month": 1},
	"mining_basin_idle": {"id": "mining_basin", "development": 0.25, "unemployment": 0.3},
	"darev_winter": {"id": "darev", "month": 1},
	"lower_kesla_spring": {"id": "lower_kesla", "month": 4},
	"karsen_revolt": {"id": "karsen", "pressure": 0.9, "unemployment": 0.22},
	"orvena_autumn": {"id": "orvena", "month": 10},
	"anera_winter": {"id": "anera", "month": 1},
	"kostrel_autumn": {"id": "kostrel", "month": 10},
	"kostrel_winter": {"id": "kostrel", "month": 1},
}
## The figures a new campaign opens with (1 March 1993, seed 424242), as `NativeGame.snapshot` gives them.
const START := {
	"anera": {"id": "anera", "development": 0.17, "state_reach": 0.28, "unemployment": 0.17, "pressure": 0.70, "hardship": 0.35, "population_share": 0.100, "control": "limited", "month": 3},
	"darev": {"id": "darev", "development": 0.24, "state_reach": 0.43, "unemployment": 0.18, "pressure": 0.66, "hardship": 0.32, "population_share": 0.060, "control": "limited", "month": 3},
	"karsen": {"id": "karsen", "development": 0.24, "state_reach": 0.39, "unemployment": 0.16, "pressure": 0.61, "hardship": 0.31, "population_share": 0.070, "control": "limited", "month": 3},
	"kelvet": {"id": "kelvet", "development": 0.35, "state_reach": 0.51, "unemployment": 0.10, "pressure": 0.48, "hardship": 0.24, "population_share": 0.090, "control": "state", "month": 3},
	"kostrel": {"id": "kostrel", "development": 0.30, "state_reach": 0.48, "unemployment": 0.14, "pressure": 0.55, "hardship": 0.28, "population_share": 0.050, "control": "state", "month": 3},
	"lower_kesla": {"id": "lower_kesla", "development": 0.32, "state_reach": 0.52, "unemployment": 0.14, "pressure": 0.50, "hardship": 0.26, "population_share": 0.040, "control": "state", "month": 3},
	"mining_basin": {"id": "mining_basin", "development": 0.26, "state_reach": 0.47, "unemployment": 0.19, "pressure": 0.62, "hardship": 0.32, "population_share": 0.020, "control": "state", "month": 3},
	"orvena": {"id": "orvena", "development": 0.29, "state_reach": 0.47, "unemployment": 0.15, "pressure": 0.64, "hardship": 0.29, "population_share": 0.070, "control": "state", "month": 3},
	"sela": {"id": "sela", "development": 0.34, "state_reach": 0.54, "unemployment": 0.14, "pressure": 0.51, "hardship": 0.26, "population_share": 0.070, "control": "state", "month": 3},
	"vashtera": {"id": "vashtera", "development": 0.60, "state_reach": 0.92, "unemployment": 0.07, "pressure": 0.24, "hardship": 0.12, "population_share": 0.220, "control": "state", "month": 3},
	"vetrenka": {"id": "vetrenka", "development": 0.05, "state_reach": 0.04, "unemployment": 0.23, "pressure": 0.90, "hardship": 0.47, "population_share": 0.070, "control": "separatist", "month": 3},
	"zavost": {"id": "zavost", "development": 0.32, "state_reach": 0.61, "unemployment": 0.20, "pressure": 0.68, "hardship": 0.31, "population_share": 0.140, "control": "state", "month": 3},
}
## What each town might have finished by the time it is doing well.
const DONE := {
	"anera": ["clinic_network", "school_building", "electrification"], "darev": ["border_post", "public_works", "clinic_network"],
	"karsen": ["public_works", "police_academy", "housing_programme"], "kelvet": ["customs_enforcement", "port_modernisation", "housing_programme"],
	"kostrel": ["land_survey", "rail_spur", "school_building"], "lower_kesla": ["public_works", "clinic_network", "rail_spur"],
	"mining_basin": ["industrial_recovery", "housing_programme", "regional_university"], "orvena": ["housing_programme", "school_building", "rail_spur"],
	"sela": ["land_survey", "clinic_network", "school_building"], "vashtera": ["public_works", "regional_university", "housing_programme"],
	"vetrenka": ["administrative_deployment", "port_modernisation", "clinic_network"], "zavost": ["industrial_recovery", "housing_programme", "regional_university"],
}
## Rough 1993 starting figures, so each town looks like itself and not like one average.
const SHARE := {"vashtera": 0.22, "zavost": 0.14, "kelvet": 0.12, "vetrenka": 0.07}

var out := ""
var only := RegEx.new()
var snapshot := {"date": {"month": 6, "day_index": 10}}
var _opening := {}


func _initialize() -> void:
	only.compile(".")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only.compile(arg.trim_prefix("--only="))
	if out == "":
		push_error("scene_art_capture: pass -- --out=<directory>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _wants(tag: String) -> bool:
	return only.search(tag) != null


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _stage(size: Vector2i) -> void:
	root.size = size
	root.position = Vector2i(-6000, 0)


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _save(img: Image, tag: String) -> void:
	img.save_png("%s/%s.png" % [out, tag])
	print("shot ", tag)


func _light(day: bool) -> void:
	DayCycle._skip_at = -1.0e9
	DayCycle._offset = fposmod((0.0 if day else 0.5) - DayCycle.phase() + DayCycle._offset, 1.0)


func _town(tag: String, figures: Dictionary) -> void:
	if not _wants(tag):
		return
	_stage(Vector2i(int(PANEL.x), int(PANEL.y) * 2 + 10))
	var region := {"development": 0.55, "state_reach": 0.6, "pressure": 0.2, "unemployment": 0.12,
		"insurgency": 0.0, "population_share": SHARE.get(figures["id"], 0.08), "control": "state"}
	region.merge(figures, true)
	var holder := DatedHolder.new()
	holder.snapshot = {"date": {"month": int(figures.get("month", 6)), "day_index": 10}}
	root.add_child(holder)
	var view := RegionView.new()
	view.custom_minimum_size = Vector2.ZERO
	view.size = PANEL
	holder.add_child(view)
	view.show_region(region)
	var sheet := Image.create_empty(int(PANEL.x), int(PANEL.y) * 2 + 10, false, Image.FORMAT_RGBA8)
	for i in 2:
		_light(i == 0)
		await _frames(8)
		var img := await _grab()
		img.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, Vector2i(PANEL)), Vector2i(0, i * (int(PANEL.y) + 10)))
	_save(sheet, tag)
	holder.queue_free()
	await _frames(1)


func _single(tag: String, view: Control, size: Vector2i, frames := 20) -> void:
	if not _wants(tag):
		view.free()
		return
	_stage(size)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(view)
	await _frames(frames)
	_save(await _grab(), tag)
	view.queue_free()
	await _frames(1)


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for id: String in RegionScene.LAND_OF:
		await _town("town_" + id, {"id": id})
	for state: String in STATES:
		await _town("town_" + state, STATES[state])
	for id: String in START:
		var opening: Dictionary = START[id].duplicate()
		opening["insurgency"] = 0.6 if id == "vetrenka" else 0.0
		await _town("start_" + id, opening)
		# The same town left to rot, half way up, and looked after for a decade.
		var left: Dictionary = opening.duplicate()
		left.merge({"development": 0.10, "state_reach": 0.2, "unemployment": 0.24, "pressure": 0.55, "month": 6}, true)
		await _town("left_" + id, left)
		var done: Array = []
		for program: String in DONE[id]:
			done.append({"program_id": program, "month": 40})
		var mid: Dictionary = opening.duplicate()
		mid.merge({"development": 0.55, "state_reach": 0.62, "unemployment": 0.12, "pressure": 0.35, "insurgency": 0.0, "control": "state", "month": 6,
			"programmes_done": done.slice(0, 1), "active_program": {"program_id": DONE[id][1], "months_active": 7, "duration": 14}}, true)
		await _town("mid_" + id, mid)
		var kept: Dictionary = opening.duplicate()
		kept.merge({"development": 0.86, "state_reach": 0.85, "unemployment": 0.06, "pressure": 0.12, "insurgency": 0.0, "control": "state", "month": 6,
			"programmes_done": done}, true)
		await _town("kept_" + id, kept)
	for room_name: String in ROOMS:
		var room := load("res://scripts/ui/desk/room_%s.gd" % room_name) as GDScript
		for night in 2:
			var tag := "room_" + room_name + ("_night" if night == 1 else "")
			if not _wants(tag):
				continue
			var view := DeskView.new()
			view.painter = room.paint
			view.data = room.data_from(_campaign())
			_light(night == 0)
			await _single(tag, view, Vector2i(960, 675))
		if _wants("tall_" + room_name):                    # the shape beside the text at 1920x1080
			var tall := DeskView.new()
			tall.painter = room.paint
			tall.data = room.data_from(_campaign())
			_light(true)
			await _single("tall_" + room_name, tall, Vector2i(590, 680))
	await _single("menu", MenuBackdrop.new(), Vector2i(1920, 1080))
	await _front_pages()
	var ending := EpilogueScene.new()
	ending.set_epilogue({"arcs": {"vetrenka": "settled", "vasca": "captured"}, "stats": {"average_score": 0.1}, "year": 2005})
	await _single("epilogue", ending, Vector2i(EpilogueScene.W, EpilogueScene.H + EpilogueScene.BAND_TEXT_ROWS))
	await _maps()
	quit(0)


## The snapshot a new campaign opens with, so a room is shown as the player meets it.
func _campaign() -> Dictionary:
	if _opening.is_empty():
		var game: Node = (load("res://scripts/native/native_game.gd") as GDScript).new()
		root.add_child(game)
		game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
		_opening = game.snapshot()
		game.queue_free()
	return _opening


func _host() -> Control:
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	return host


## All nine motifs on one sheet, at twice their size on the page.
func _front_pages() -> void:
	if not _wants("front_page"):
		return
	var keys := ["election", "civil_war_x", "vasca_x", "protest", "scandal", "minister_appointed", "world_x", "economy_move", "quiet"]
	var cell := FrontPageCut.SIZE * 2 + Vector2i(8, 8)
	_stage(FrontPageCut.SIZE)
	var sheet := Image.create_empty(cell.x * 3, cell.y * 3, false, Image.FORMAT_RGBA8)
	for i in keys.size():
		var cut := FrontPageCut.new()
		cut.set_story(keys[i])
		root.add_child(cut)
		await _frames(6)
		var img := await _grab()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(FrontPageCut.SIZE.x * 2, FrontPageCut.SIZE.y * 2, Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(i % 3, i / 3) * cell)
		cut.queue_free()
		await _frames(1)
	_save(sheet, "front_page")


## The dashboard with each map, as the player meets them.
func _maps() -> void:
	if not _wants("map"):
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	_stage(Vector2i(1920, 1080))
	var flow := root.get_node("GameFlow")
	flow.start_mode = "new"
	flow.pending_role = "contextual"
	flow.pending_seed = 424242
	var app: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	app.autosave_slot = ""
	root.add_child(app)
	await _frames(16)
	_light(true)
	await _frames(6)
	_save(await _grab(), "map_ardenia_day")
	_light(false)
	await _frames(6)
	_save(await _grab(), "map_ardenia_night")
	_light(true)
	# The country in the terrain lens, with nothing laid over the ground.
	var map: ArdeniaMap = app.get_node("%ArdeniaMap")
	app._set_map_mode("physical")
	await _frames(8)
	var shot := await _grab()
	_save(shot.get_region(Rect2i(Vector2i(map.global_position), Vector2i(map.size))), "map_terrain")
	app._set_scope("world")
	await _frames(10)
	_save(await _grab(), "map_world")


## A parent carrying a date, which is where `RegionView` reads the season.
class DatedHolder extends Control:
	var snapshot := {}
