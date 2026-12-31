class_name EpilogueScene
extends Control

## Vashtera at the end of the campaign (2005), seen across the Kesla at night: the capital drawn by the
## region-scene engine (`RegionScene`, `RegionBake`, `RegionLife`), fuller and
## brighter the better the record, with what became of Vetrenka (the left
## third) and Vasca (the far range) painted on by `EpilogueProps`. Below it a
## 48 px band carries the year in large digits.

const W := 640
const H := 240
const BAND_TEXT_ROWS := 48
const VETRENKA := ["unresolved", "settled", "partitioned", "partitioned_contested", "retaken", "routed"]
const VASCA := ["unresolved", "captured", "dead", "exiled", "isolated"]
const DIGITS := {
	"0": [".###.", "#...#", "#..##", "#.#.#", "##..#", "#...#", ".###."],
	"1": ["..#..", ".##..", "..#..", "..#..", "..#..", "..#..", ".###."],
	"2": [".###.", "#...#", "....#", "...#.", "..#..", ".#...", "#####"],
	"3": ["####.", "....#", "....#", ".###.", "....#", "....#", "####."],
	"4": ["...#.", "..##.", ".#.#.", "#..#.", "#####", "...#.", "...#."],
	"5": ["#####", "#....", "####.", "....#", "....#", "#...#", ".###."],
	"6": [".###.", "#....", "#....", "####.", "#...#", "#...#", ".###."],
	"7": ["#####", "....#", "...#.", "..#..", ".#...", ".#...", ".#..."],
	"8": [".###.", "#...#", "#...#", ".###.", "#...#", "#...#", ".###."],
	"9": [".###.", "#...#", "#...#", ".####", "....#", "....#", ".###."],
}

var _layers := PackedStringArray()
var _year := "2005"
var _scene: RegionScene
var _picture: Image
var _tex: ImageTexture
var _life := RegionLife.new()
var _clock := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(W, H + BAND_TEXT_ROWS)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	set_epilogue(null)


func _ready() -> void:
	set_process(not Overlay.reduced_motion(self))


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_clock += delta
		queue_redraw()


func layers() -> PackedStringArray:
	return _layers


## The baked still above the year band, without the moving life layer.
func picture() -> Image:
	return _picture


func set_epilogue(data: Variant) -> void:
	var d: Dictionary = data if data is Dictionary else {}
	var arcs: Dictionary = d.get("arcs", {})
	var stats: Dictionary = d.get("stats", {})
	var vet := str(arcs.get("vetrenka", "unresolved"))
	var vas := str(arcs.get("vasca", "unresolved"))
	if not vet in VETRENKA:
		vet = "unresolved"
	if not vas in VASCA:
		vas = "unresolved"
	var score := float(stats.get("average_score", 0.0))
	_year = str(int(d.get("year", 2005)))
	var town := {"id": "vashtera", "state_reach": 0.8, "population_share": 0.24,
		"development": clampf(0.55 + score * 2.5, 0.3, 0.95),
		"pressure": clampf(0.25 - score, 0.05, 0.6)}
	_scene = RegionScene.new()
	_scene.month = 10
	_scene.day_index = 12   # a gibbous moon over the river
	_scene.setup(town, W, H)
	_picture = RegionBake.bake(_scene)
	var bare := _picture.duplicate() as Image
	_layers = PackedStringArray(["sky", "skyline", "kesla", "windows"])
	_scene.river_taken = vet == "settled" or vas == "exiled"   # a bridge or a boat has the river to itself
	_layers.append(EpilogueProps.vetrenka(_picture, _scene, vet))
	if vet in ["settled", "routed"]:   # the bridge and the tape; the others' lamplight would lie on the road like a lid
		RegionTown.stand_near(_scene, bare, _picture)
	_layers.append(EpilogueProps.vasca(_picture, _scene, vas))
	if vet == "routed":   # the burnt quarter still burns, and nobody walks it
		var edge := EpilogueProps.left(_scene)
		_scene.people.assign(_scene.people.filter(func(p: Dictionary) -> bool: return float(p["x"]) > edge))
		for fx in [edge * 0.18, edge * 0.62]:
			_scene.fires.append({"x": fx, "size": 0.9})
	_tex = ImageTexture.create_from_image(_picture)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, custom_minimum_size), UiPalette.WINDOW)
	draw_texture(_tex, Vector2.ZERO)
	_life.canvas = self
	_life.origin = Vector2.ZERO
	_life.px = 1.0
	_life.night = 1.0
	_life.hour = 21.5
	_life.draw(_scene, _clock)
	draw_rect(Rect2(0, H, W, BAND_TEXT_ROWS), UiPalette.WINDOW)
	_draw_year()


func _draw_year() -> void:
	var cell := 5
	var w := (_year.length() * 6 - 1) * cell
	var o := Vector2(floorf((W - w) / 2.0), H + floorf((BAND_TEXT_ROWS - 7 * cell) / 2.0))
	for k in _year.length():
		var glyph: Array = DIGITS.get(_year[k], DIGITS["0"])
		for y in 7:
			for x in 5:
				if glyph[y][x] == "#":
					draw_rect(Rect2(o + Vector2((k * 6 + x) * cell, y * cell), Vector2(cell, cell)), UiPalette.TEXT_DIM)
