class_name MapSprites
extends RefCounted

## The map's pixel art (the pixel style is the style of
## the whole game, and the map has to match it). 6x8 sprites in four tones:
## "." ground, "d" shadow, "m" body, "l" light. Each terrain colours the tones
## from its own ramp in `ascii_terrain.gdshader`, so one sprite serves day,
## dusk and every neighbour. Index order is the shader's contract: append,
## never reorder.

const W := 6
const H := 8
const LEVELS := {".": 0, "d": 1, "m": 2, "l": 3}

const SPRITES := [
	["......", "..m...", ".m.m..", "......", "....l.", "...m.m", "......", "d....."],  # 0 grass
	["......", "......", "l.....", "......", "...d..", "..m...", "......", "....m."],  # 1 grass, sparse
	["..l...", ".lmd..", ".lmd..", "lmmdd.", ".lmd..", "lmmmdd", "..d...", "......"],  # 2 pine
	[".lll..", "lllmm.", "lmmmd.", "mmmdd.", ".mdd..", "..d...", "..d...", "......"],  # 3 broadleaf
	["......", "......", "......", "..lm..", ".llmm.", "llmmdd", "......", "......"],  # 4 hill
	["..l...", ".llm..", ".llmd.", "lllmdd", "llmmdd", "lmmddd", "......", "......"],  # 5 mountain
	["mmmmmm", "llllll", "......", "dddddd", "mmmmmm", "llllll", "......", "dddddd"],  # 6 farm rows
	["......", ".m....", "....d.", "......", "..l...", "......", "d...m.", "......"],  # 7 fallow / sand speckle
	["......", "..d...", ".ddd..", "ddddd.", ".lml..", ".lml..", "......", "......"],  # 8 house (m: window)
	["dddd..", "lmlm..", "llll..", "lmlm..", "llll..", "lmlm..", "llll..", "......"],  # 9 tower block
	["..l...", ".lll..", "lllll.", "m.m.m.", "lllll.", "ddddd.", "......", "......"],  # 10 capital hall
	["......", "l.l.l.", "mdmdmd", "dmdmdm", "l.l.l.", "......", "......", "......"],  # 11 barricade
	["...l..", "..ll..", "..lm..", ".lmm.l", ".mmdm.", "mmddmm", ".dddd.", "......"],  # 12 fire
	["..mm..", ".mllm.", ".mlm..", "..mm..", ".mmlm.", "mlllm.", ".mmm..", "......"],  # 13 smoke
	["l.l.l.", "dmdmd.", "l.l.l.", "ldldl.", "l.l.l.", "dmdmd.", "l.l.l.", "......"],  # 14 scaffolding
	["......", "......", "......", "..d...", ".mdl..", "dmmdl.", "mddmmd", "......"],  # 15 rubble
	["..dd..", "..dm..", "d.dm..", "dmdmd.", "dmmmmd", "dlmlmd", "dmmmmd", "dddddd"],  # 16 factory: chimney, saw roof, windows (l)
	["..dd..", ".dmmd.", "dmmmmd", "dddddd", "ldldld", "ldldld", "mmmmmm", "dddddd"],  # 17 office hall: pediment (m roof), columns (l)
	["ddd...", "dlld..", "dmld..", "dlld..", "dllmlm", "dlld..", "dlld..", "dddd.."],  # 18 customs booth and striped barrier (m red, l white)
	["dmm...", "dmm...", "d.....", "dddddd", "dlllld", "dldldd", "dlllld", "dddddd"],  # 19 barracks: flag (m), long hut (l)
	["mmmmmd", ".m...d", ".mdddd", ".mdlld", ".mdlld", ".mdlld", ".mdddd", "dddddd"],  # 20 public works: crane (m), new block (l windows)
	["......", "dddddd", "dllmld", "dlmmmd", "dllmld", "dlllld", "dldlld", "dddddd"],  # 21 clinic: white walls, red cross (m)
	["..m...", "..d...", ".dddd.", "dddddd", "dlmlmd", "dlllld", "dlmdmd", "dddddd"],  # 22 school: bell (m) over a gabled schoolhouse
	["..mm..", "..md..", "..mm..", "..d...", "..d...", ".dld..", "llllll", "......"],  # 23 land survey: striped marker pole on a cleared plot
	["..ll..", ".llll.", "dllmld", "dddddd", "ldldld", "ldldld", "mmmmmm", "dddddd"],  # 24 university: dome (l) over columns
	["dddd..", "d..m..", "d..m..", "d.mmm.", "d.....", "dddddd", "llllll", "mmmmmm"],  # 25 port: gantry crane over the quay (l) and water (m)
	["......", ".dddd.", "dmmmmd", "dmllmd", "dmllmd", "dddddd", "ldldld", "dddddd"],  # 26 rail spur: depot shed over sleepers
	["l.d..l", "ldddl.", ".dmd..", "..d...", ".d.d..", ".d.d..", "d...d.", "......"],  # 27 electrification: pylon (d), insulators (l), lamp (m)
	[".ddd..", ".dmd..", ".ddd..", "..d...", ".dld..", ".d.d..", "dd.dd.", "llllll"],  # 28 border post: watchtower (m lamp) on a cleared strip
	["m.....", "md....", "d.dddd", "dddmmd", "dlllld", "dlmlld", "dlllld", "dddddd"],  # 29 police academy: pennant (m), hall with blue door (m)
	["dd.dd.", "lm.ml.", "ll.ll.", "lm.ml.", "ll.ll.", "lm.ml.", "ll.ll.", "dddddd"],  # 30 housing: twin new blocks, windows (m)
]


## One row strip: sprite i occupies x in [i*W, i*W + W); tone n is n/3.
static func strip() -> Image:
	var image := Image.create_empty(SPRITES.size() * W, H, false, Image.FORMAT_L8)
	for s in SPRITES.size():
		for y in H:
			var row: String = SPRITES[s][y]
			for x in W:
				var tone: float = LEVELS[row[x]] / 3.0
				image.set_pixel(s * W + x, y, Color(tone, tone, tone))
	return image
