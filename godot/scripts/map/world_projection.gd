class_name WorldProjection
extends RefCounted

## The one transform between the two maps, both drawn from the Lorvaury
## export (tools/build_lorvaury.gd). Its drawing units are miles (the export's
## distance scale is one mile per unit, y down the page).
## - The world map is the whole 1536 x 735 drawing at WORLD_SCALE world
##   pixels per mile, centred in WORLD_SIZE.
## - The domestic map's frame (u/v 0..1 across TileBaker.GRID) is FRAME:
##   Ardenia and Vetrenka with enough of their neighbours round them to show
##   the frontier, at the grid's own aspect.

const DRAWING := Vector2(1536.0, 735.0)
const WORLD_SIZE := Vector2i(3600, 1800)
const WORLD_SCALE := 3600.0 / 1536.0
const WORLD_OFFSET := Vector2(0.0, (1800.0 - 735.0 * 3600.0 / 1536.0) / 2.0)
const FRAME := Rect2(777.0, 245.975, 158.0, 94.048)
const METRES_PER_MILE := 1609.344


static func drawing_to_world(p: Vector2) -> Vector2:
	return p * WORLD_SCALE + WORLD_OFFSET


static func world_to_drawing(w: Vector2) -> Vector2:
	return (w - WORLD_OFFSET) / WORLD_SCALE


static func drawing_to_domestic(p: Vector2) -> Vector2:
	return (p - FRAME.position) / FRAME.size


static func domestic_to_drawing(uv: Vector2) -> Vector2:
	return FRAME.position + uv * FRAME.size


static func to_world(uv: Vector2) -> Vector2:
	return drawing_to_world(domestic_to_drawing(uv))


static func to_domestic(world: Vector2) -> Vector2:
	return drawing_to_domestic(world_to_drawing(world))


## Miles across one domestic tile (the grid is square-celled on the frame).
static func miles_per_tile() -> float:
	return FRAME.size.x / TileBaker.GRID.x
