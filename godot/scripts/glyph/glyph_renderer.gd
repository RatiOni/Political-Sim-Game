class_name GlyphGridView
extends Control

## Draws a `GlyphGrid` with every cell on whole physical pixels.
##
## One RenderingServer canvas item per grid row: only rows the grid reports
## dirty are cleared and re-recorded, so an unchanged frame records nothing.
## Backgrounds are merged into one rect per same-style run. Glyphs are placed
## one per cell at the snapped cell origin, all from one font texture, which
## the renderer batches. (A `draw_string` per run was measured and rejected:
## IBM Plex Mono's advance is fractional at most sizes, e.g. 7.8 px at 13 px,
## so a run drifts off the cell grid within a few characters.)
##
## The font is fitted to the cell, not the cell to the font: a FontVariation
## transform scales the outlines by at most a few percent so box-drawing lines
## meet and full blocks tile without seams.

## Main surface: fit the grid to the control, letterboxed. Nested surface:
## use `fixed_cell` (the tier's screen cell) and centre in the control.
var grid: GlyphGrid
var fixed_cell := Vector2i.ZERO
var letterbox_role := SemanticStyleRole.BG
var draw_letterbox := true

var cell := Vector2i.ZERO
var origin := Vector2i.ZERO   # physical px, relative to the snapped control origin
var dpr := 1.0
var font_size := 0
var baseline := 0
var cells_drawn := 0          # glyphs + background runs recorded; the reader resets
var rows_drawn := 0

var _rows: Array[RID] = []
var _root: RID
var _snap := Vector2.ZERO
var _regular: FontVariation
var _emphasis: FontVariation
var _laid_out_for := Rect2()


func setup(g: GlyphGrid, nested_cell := Vector2i.ZERO) -> void:
	grid = g
	fixed_cell = nested_cell
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_laid_out_for = Rect2()
	queue_redraw()


func _ready() -> void:
	_root = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(_root, get_canvas_item())



func _exit_tree() -> void:
	for rid in _rows:
		RenderingServer.free_rid(rid)
	_rows.clear()
	if _root.is_valid():
		RenderingServer.free_rid(_root)


func _process(_delta: float) -> void:
	update_now()


## Lays out if the surface moved or resized, then re-records dirty rows.
func update_now() -> void:
	if grid == null or not is_inside_tree():
		return
	var full := get_viewport().get_final_transform() * get_global_transform_with_canvas()
	var key := Rect2(full.origin, size * full.get_scale())
	if key != _laid_out_for:
		_laid_out_for = key
		_layout(full)
	for r in grid.take_dirty_rows():
		_draw_row(r)


func _layout(full: Transform2D) -> void:
	dpr = full.get_scale().x
	var phys := Vector2i((size * dpr).floor())
	if fixed_cell == Vector2i.ZERO:
		var f := GlyphGrid.fit(grid.cols, grid.rows, GlyphBank.cell_aspect(), size, dpr)
		cell = f["cell"]
		origin = f["origin"]
	else:
		cell = fixed_cell
		origin = (phys - Vector2i(cell.x * grid.cols, cell.y * grid.rows)) / 2
	_snap = full.origin.round() - full.origin
	RenderingServer.canvas_item_set_transform(_root, Transform2D(0.0, Vector2.ONE / dpr, 0.0, _snap / dpr))
	_fit_font()
	while _rows.size() < grid.rows:
		var rid := RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(rid, _root)
		_rows.append(rid)
	while _rows.size() > grid.rows:
		RenderingServer.free_rid(_rows.pop_back())
	grid.mark_all_dirty()
	queue_redraw()


## Physical pixel position of a cell's top-left corner, relative to the
## snapped control origin. Always whole pixels.
func cell_origin(c: int, r: int) -> Vector2i:
	return origin + Vector2i(c * cell.x, r * cell.y)


## A cell rectangle in this control's local (logical) coordinates, for
## placing a nested surface over a region of this one.
func cells_to_local(rect: Rect2i) -> Rect2:
	var p := Vector2(cell_origin(rect.position.x, rect.position.y)) + _snap
	return Rect2(p / dpr, Vector2(rect.size * cell) / dpr)


func _fit_font() -> void:
	# The cell is the full block's box (see GlyphBank): fit that box to the
	# cell exactly and hang the baseline from the block's top.
	var base := GlyphBank.font()
	var box := GlyphBank.block_box_em()
	var best := 0
	var best_cost := INF
	for s in range(4, 96):
		var adv := base.get_char_size("M".unicode_at(0), s).x
		var cost := absf(log(cell.x / adv)) + absf(log(cell.y / (box.y * s)))
		if cost < best_cost:
			best_cost = cost
			best = s
	font_size = best
	var sx := cell.x / base.get_char_size("M".unicode_at(0), best).x
	var sy := cell.y / (box.y * best)
	var xf := Transform2D(Vector2(sx, 0), Vector2(0, sy), Vector2.ZERO)
	baseline = roundi(box.x * best * sy)
	_regular = _variation(base, xf)
	_emphasis = _variation(load(GlyphBank.EMPHASIS_FONT_PATH), xf)


static func _variation(base: Font, xf: Transform2D) -> FontVariation:
	var v := FontVariation.new()
	v.base_font = base
	v.variation_transform = xf
	v.opentype_features = {"liga": 0, "calt": 0, "dlig": 0}
	return v


func _draw() -> void:
	if grid == null or not draw_letterbox:
		return
	draw_rect(Rect2(Vector2.ZERO, size), SemanticStyleRole.color(letterbox_role))


func _draw_row(r: int) -> void:
	var ci := _rows[r]
	RenderingServer.canvas_item_clear(ci)
	rows_drawn += 1
	var colors := SemanticStyleRole.colors()
	var y := origin.y + r * cell.y
	var row0 := r * grid.cols
	var run := 0
	for c in range(1, grid.cols + 1):
		if c == grid.cols or grid.bg[row0 + c] != grid.bg[row0 + run]:
			RenderingServer.canvas_item_add_rect(ci, Rect2(origin.x + run * cell.x, y, (c - run) * cell.x, cell.y), colors[grid.bg[row0 + run]])
			cells_drawn += 1
			run = c
	for c in grid.cols:
		var i := row0 + c
		var code := grid.glyph[i]
		if code == 32 or code == 0:
			continue
		var f := _emphasis if grid.flags[i] & GlyphGrid.EMPHASIS else _regular
		f.draw_char(ci, Vector2(origin.x + c * cell.x, y + baseline), code, font_size,
			SemanticStyleRole.ink(grid.fg[i], grid.bg[i], grid.intensity[i]))
		cells_drawn += 1
