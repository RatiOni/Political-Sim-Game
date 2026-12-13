class_name GlyphGrid
extends RefCounted

## A virtual character grid. Storage is packed per column of data, not an
## object per cell: glyph codepoint, foreground and background style tokens
## (`SemanticStyleRole`), intensity 0..255 and flag bits. Interaction
## metadata is sparse (cell index -> Dictionary). Writes that change nothing
## do not dirty their row, so a redraw costs only what actually changed.

enum Tier { DOCUMENT, OPERATIONS, CINEMATIC }
const TIER_COLUMNS: Array[int] = [120, 160, 192]
const SCREEN_ASPECT := 16.0 / 9.0

const EMPHASIS := 1
const ANIMATED := 2
const INTERACTIVE := 4

var cols := 0
var rows := 0
var tier := Tier.OPERATIONS
var glyph := PackedInt32Array()
var fg := PackedByteArray()
var bg := PackedByteArray()
var intensity := PackedByteArray()
var flags := PackedByteArray()
var meta := {}
var _dirty := PackedByteArray()


func _init(columns: int, row_count: int, grid_tier := Tier.OPERATIONS, background := SemanticStyleRole.BG) -> void:
	cols = columns
	rows = row_count
	tier = grid_tier
	var n := cols * rows
	glyph.resize(n)
	glyph.fill(32)
	fg.resize(n)
	fg.fill(SemanticStyleRole.TEXT)
	bg.resize(n)
	bg.fill(background)
	intensity.resize(n)
	intensity.fill(255)
	flags.resize(n)
	_dirty.resize(rows)
	_dirty.fill(1)


## A full-screen grid for a tier: rows follow from the font's real cell
## aspect so the grid is 16:9 without ever forcing cells square.
static func for_tier(grid_tier: int, cell_aspect: float) -> GlyphGrid:
	var c := TIER_COLUMNS[grid_tier]
	return GlyphGrid.new(c, rows_for(c, cell_aspect), grid_tier)


static func rows_for(columns: int, cell_aspect: float) -> int:
	return roundi(columns * cell_aspect / SCREEN_ASPECT)


## Integer cell size and letterbox origin, in physical pixels, for a grid on
## a surface of `logical` size at device-pixel ratio `dpr`. The cell is the
## largest whole-pixel size that fits; its height tracks the font aspect to
## within the one-pixel rounding that integer cells demand.
static func fit(columns: int, row_count: int, cell_aspect: float, logical: Vector2, dpr := 1.0) -> Dictionary:
	var phys := Vector2i((logical * dpr).floor())
	var ch_max := phys.y / row_count
	var cw_max := phys.x / columns
	var cw := mini(cw_max, roundi(ch_max * cell_aspect))
	var ch := mini(ch_max, roundi(cw / cell_aspect))
	cw = maxi(cw, 1)
	ch = maxi(ch, 1)
	var span := Vector2i(cw * columns, ch * row_count)
	return {"cell": Vector2i(cw, ch), "origin": (phys - span) / 2, "span": span, "physical": phys, "dpr": dpr}


## The cell size a tier would have across the whole screen; nested surfaces
## of that tier use it so a tier means the same density wherever it appears.
static func tier_cell(grid_tier: int, cell_aspect: float, logical: Vector2, dpr := 1.0) -> Vector2i:
	var c := TIER_COLUMNS[grid_tier]
	return fit(c, rows_for(c, cell_aspect), cell_aspect, logical, dpr)["cell"]


func index(c: int, r: int) -> int:
	return r * cols + c


func inside(c: int, r: int) -> bool:
	return c >= 0 and r >= 0 and c < cols and r < rows


func set_cell(c: int, r: int, code: int, fore: int, back: int, level := 255, bits := 0) -> void:
	if not inside(c, r):
		return
	var i := r * cols + c
	if glyph[i] == code and fg[i] == fore and bg[i] == back and intensity[i] == level and flags[i] == bits:
		return
	glyph[i] = code
	fg[i] = fore
	bg[i] = back
	intensity[i] = level
	flags[i] = bits
	_dirty[r] = 1


func get_char(c: int, r: int) -> String:
	return String.chr(glyph[index(c, r)])


func fill(rect: Rect2i, ch: String, fore: int, back: int, level := 255) -> void:
	var code := ch.unicode_at(0)
	for r in range(rect.position.y, rect.end.y):
		for c in range(rect.position.x, rect.end.x):
			set_cell(c, r, code, fore, back, level)


## Writes text left to right, clipped to the grid. Returns columns written.
func blit_text(c: int, r: int, text: String, fore: int, back: int, level := 255, bits := 0) -> int:
	for k in text.length():
		set_cell(c + k, r, text.unicode_at(k), fore, back, level, bits)
	return text.length()


const FRAME_LIGHT := "┌┐└┘─│"
const FRAME_DOUBLE := "╔╗╚╝═║"


func frame_box(rect: Rect2i, fore: int, back: int, style := FRAME_LIGHT, level := 255) -> void:
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.end.x - 1
	var y1 := rect.end.y - 1
	for c in range(x0 + 1, x1):
		set_cell(c, y0, style.unicode_at(4), fore, back, level)
		set_cell(c, y1, style.unicode_at(4), fore, back, level)
	for r in range(y0 + 1, y1):
		set_cell(x0, r, style.unicode_at(5), fore, back, level)
		set_cell(x1, r, style.unicode_at(5), fore, back, level)
	set_cell(x0, y0, style.unicode_at(0), fore, back, level)
	set_cell(x1, y0, style.unicode_at(1), fore, back, level)
	set_cell(x0, y1, style.unicode_at(2), fore, back, level)
	set_cell(x1, y1, style.unicode_at(3), fore, back, level)


func mark_all_dirty() -> void:
	_dirty.fill(1)


## Rows changed since the last call, cleared as they are returned.
func take_dirty_rows() -> PackedInt32Array:
	var out := PackedInt32Array()
	for r in rows:
		if _dirty[r]:
			out.append(r)
			_dirty[r] = 0
	return out
