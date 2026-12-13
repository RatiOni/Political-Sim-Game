class_name AsciiAnimation
extends RefCounted

## Presentation time, separate from simulation time: a fixed-step clock at
## `fps` frames a second. Randomness comes only from `rng_for`, a local
## generator seeded from (scene id, turn, object id, frame), so the same
## inputs always give the same picture and the simulation's global RNG
## stream is never read or advanced.

var fps := 15
var scene_id := 0
var turn := 0
var frame := 0
var playing := true
var _acc := 0.0


func _init(scene := 0, sim_turn := 0, rate := 15) -> void:
	scene_id = scene
	turn = sim_turn
	fps = rate


## Accumulates real time; returns how many whole frames to step (0 most
## calls at 60 Hz). Caps catch-up so a stall does not replay a backlog.
func advance(delta: float) -> int:
	if not playing:
		return 0
	_acc += delta
	var step := 1.0 / fps
	var n := mini(int(_acc / step), 3)
	_acc = fposmod(_acc, step) if n == 3 else _acc - n * step
	frame += n
	return n


static func rng_for(scene: int, sim_turn: int, object_id: int, at_frame: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([scene, sim_turn, object_id, at_frame])
	return rng


func rng(object_id: int, at_frame := -1) -> RandomNumberGenerator:
	return rng_for(scene_id, turn, object_id, frame if at_frame < 0 else at_frame)


# --- transitions between a grid's current and target content ---------------

## Teleprinter feed: rows above the head show `src`, the head row carries a
## block cursor, rows below are blank. progress 0..1.
static func row_feed(dst: GlyphGrid, src: GlyphGrid, rect: Rect2i, progress: float) -> void:
	var head := rect.position.y + int(progress * rect.size.y)
	for r in range(rect.position.y, rect.end.y):
		for c in range(rect.position.x, rect.end.x):
			var i := src.index(c, r)
			if r < head:
				dst.set_cell(c, r, src.glyph[i], src.fg[i], src.bg[i], src.intensity[i], src.flags[i])
			elif r == head and c == rect.position.x + int(fposmod(progress * rect.size.y, 1.0) * rect.size.x):
				dst.set_cell(c, r, "█".unicode_at(0), SemanticStyleRole.ACCENT, src.bg[i])
			else:
				dst.set_cell(c, r, 32, src.fg[i], src.bg[i])


## Character assembly: each cell settles on its target once progress passes
## its own seeded threshold; until then it shows a seeded mid-bank glyph.
func char_assembly(dst: GlyphGrid, src: GlyphGrid, rect: Rect2i, progress: float, object_id := 0) -> void:
	var noise: Array = GlyphBank.bank("mid")
	for r in range(rect.position.y, rect.end.y):
		for c in range(rect.position.x, rect.end.x):
			var i := src.index(c, r)
			var settle := rng_for(scene_id, turn, object_id, i).randf()
			if progress >= settle or src.glyph[i] == 32:
				dst.set_cell(c, r, src.glyph[i], src.fg[i], src.bg[i], src.intensity[i], src.flags[i])
			else:
				var g: GlyphBank.Metrics = noise[rng(object_id * 100003 + i).randi() % noise.size()]
				dst.set_cell(c, r, g.code, SemanticStyleRole.DIM, src.bg[i], 160)


## Density wipe: a left-to-right front of ░▒▓█ that leaves `src` behind it.
static func density_wipe(dst: GlyphGrid, src: GlyphGrid, rect: Rect2i, progress: float) -> void:
	var front := rect.position.x + int(progress * (rect.size.x + 4))
	var ramp := "█▓▒░"
	for r in range(rect.position.y, rect.end.y):
		for c in range(rect.position.x, rect.end.x):
			var i := src.index(c, r)
			var lag := front - c
			if lag > 3:
				dst.set_cell(c, r, src.glyph[i], src.fg[i], src.bg[i], src.intensity[i], src.flags[i])
			elif lag >= 0:
				dst.set_cell(c, r, ramp.unicode_at(lag), SemanticStyleRole.DIM, src.bg[i])
