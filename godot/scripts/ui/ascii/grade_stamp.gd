class_name GradeStamp
extends Control

## A term grade as a worn rubber stamp: a 5x7 cell letter inside a 1-cell
## frame with the corners left out, on a 9x9 grid, in one ink. Static.

const N := 9
const GLYPHS := {
	"A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
	"B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
	"C": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
	"D": ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
	"E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
	"?": [".###.", "#...#", "....#", "..##.", "..#..", ".....", "..#.."],
}

var grade := "?"
var _cells := PackedByteArray()
var _faint := PackedByteArray()  # worn letter cells: half-inked, not gone


func _init() -> void:
	custom_minimum_size = Vector2(112, 112)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_grade("?")


static func ink_for(g: String) -> Color:
	match g:
		"A", "B": return UiPalette.GOLD
		"C": return UiPalette.TEXT
	return UiPalette.TEXT_DIM


func set_grade(g: String) -> void:
	grade = g
	var glyph: Array = GLYPHS.get(g, GLYPHS["?"])
	_cells = PackedByteArray()
	_cells.resize(N * N)
	_faint = PackedByteArray()
	_faint.resize(N * N)
	for y in N:
		for x in N:
			var edge := x == 0 or y == 0 or x == N - 1 or y == N - 1
			var corner := (x == 0 or x == N - 1) and (y == 0 or y == N - 1)
			var on := edge and not corner
			if x >= 2 and x <= 6 and y >= 1 and y <= 7:
				on = glyph[y - 1][x - 2] == "#"
			# wear: ~8 % of inked cells, fixed per grade; rim gaps, letter half-inked
			# letters wear only below the crossbar: the top and crossbar identify them
			if on and (edge or y >= 5) and absi(hash([x, y, g])) % 100 < 8:
				on = false
				_faint[y * N + x] = 1 if not edge else 0
			_cells[y * N + x] = 1 if on else 0
	queue_redraw()


func cells() -> PackedByteArray:
	return _cells


func _draw() -> void:
	var cell := floori(minf(size.x, size.y) / N)
	var origin := ((size - Vector2(cell * N, cell * N)) / 2).floor()
	var ink := ink_for(grade)
	for y in N:
		for x in N:
			if _faint[y * N + x]:
				var o := origin + Vector2(x * cell, y * cell)
				for py in cell:
					for px in cell:
						if (px + py) % 2 == 0:
							draw_rect(Rect2(o + Vector2(px, py), Vector2.ONE), ink)
			if not _cells[y * N + x]:
				continue
			var r := Rect2(origin + Vector2(x * cell, y * cell), Vector2(cell, cell))
			# the rim takes the outer half of its cells, so the letter has air
			var half := cell / 2
			if y == 0:
				r.size.y = half
			elif y == N - 1:
				r = Rect2(r.position + Vector2(0, cell - half), Vector2(cell, half))
			elif x == 0:
				r.size.x = half
			elif x == N - 1:
				r = Rect2(r.position + Vector2(cell - half, 0), Vector2(half, cell))
			draw_rect(r, ink)
