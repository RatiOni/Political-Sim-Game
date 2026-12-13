class_name PortraitGen
extends RefCounted

## A person as a 20x20 pixel bust, decided entirely by their id: the same
## minister always has the same face. Flat colours with one shade step,
## painted in layers from hand-authored row masks (no noise), so every
## shape is exactly what was drawn.

const N := 20

# --- Palette: every colour a bust uses. Warm, to sit with the city scenes.
const INK := Color(0.08, 0.06, 0.06)
const SLATE := Color(0.25, 0.28, 0.32)
const SHIRT := Color(0.90, 0.88, 0.80)
const BRASS := Color(0.89, 0.66, 0.24)
const LIP_TINT := Color(0.55, 0.16, 0.14)
const LENS := Color(0.74, 0.86, 0.92)
## Brass rims are the Liberal Circle's alone (BLOC_LOOKS), never drawn at random.
const FRAMES := [
	Color(0.20, 0.18, 0.22),  # horn
	Color(0.42, 0.22, 0.12),  # tortoiseshell
]
const SKINS := [
	Color(0.97, 0.80, 0.66),  # pale
	Color(0.93, 0.69, 0.50),  # fair
	Color(0.82, 0.58, 0.38),  # olive
	Color(0.70, 0.46, 0.28),  # tan
	Color(0.53, 0.33, 0.20),  # brown
	Color(0.37, 0.23, 0.15),  # deep
]
const HAIRS := [
	Color(0.12, 0.10, 0.10),  # black
	Color(0.38, 0.22, 0.12),  # brown
	Color(0.72, 0.30, 0.10),  # auburn
	Color(0.92, 0.74, 0.34),  # blond
	Color(0.60, 0.60, 0.60),  # grey
	Color(0.93, 0.92, 0.88),  # white
]
const SUITS := [
	Color(0.22, 0.23, 0.26),  # charcoal
	Color(0.15, 0.20, 0.36),  # navy
	Color(0.36, 0.24, 0.16),  # brown
	Color(0.40, 0.43, 0.48),  # slate
	Color(0.11, 0.11, 0.13),  # black
]
const UNIFORMS := [
	Color(0.32, 0.36, 0.18),  # olive
	Color(0.40, 0.42, 0.38),  # field grey
	Color(0.13, 0.18, 0.32),  # navy
]
const JUMPERS := [
	Color(0.52, 0.15, 0.17),  # maroon
	Color(0.76, 0.56, 0.18),  # mustard
	Color(0.18, 0.38, 0.24),  # forest
	Color(0.74, 0.67, 0.54),  # oatmeal
]

const HAIR_STYLES := ["bald", "crop", "side_part", "swept_back", "long", "bun", "receding", "curly"]
const CLOTHING := ["suit_tie", "suit_open", "uniform", "jumper"]
const FACIAL_HAIR := ["moustache", "beard", "stubble"]
## Hair by the person's `gender` ("f" or "m"), so faces match names.
## Anyone without the field keeps the full set.
const FEMALE_HAIR := ["long", "bun", "curly", "side_part", "swept_back"]
const MALE_HAIR := ["bald", "crop", "side_part", "swept_back", "receding", "curly"]

# --- Face shapes, rows 3..14. Widths step by one pixel a side.
const FACE_TOP := 3
const FACES := [
	[  # narrow, long
		".......######.......", "......########......", "......########......",
		"......########......", "......########......", "......########......",
		"......########......", "......########......", "......########......",
		"......########......", ".......######.......", "........####........",
	],
	[  # oval
		".......######.......", "......########......", ".....##########.....",
		".....##########.....", ".....##########.....", ".....##########.....",
		".....##########.....", ".....##########.....", ".....##########.....",
		".....##########.....", "......########......", ".......######.......",
	],
	[  # broad, square
		"......########......", ".....##########.....", "....############....",
		"....############....", "....############....", "....############....",
		"....############....", "....############....", "....############....",
		"....############....", "....############....", ".....##########.....",
	],
]

# --- Hair, rows 0.. drawn for the oval face; other widths stretch it from
# the centre. '#' hair, 's' its shade, 'l' its highlight.
const HAIR := {
	"bald": [
		"", "", "", "", "", "",
		".....#........s.....", ".....#........s.....",
	],
	"crop": [
		"", "",
		".......lll###.......", "......#lll###s......", ".....#########s.....",
		".....##l#.#.#ss.....", ".....#........s.....", ".....#........s.....",
	],
	"side_part": [
		"", "",
		".......sllll#.......", "......#sllll##......", ".....#slll####s.....",
		".....#.l#####ss.....", ".....#.....###s.....", ".....#........s.....",
	],
	"swept_back": [
		"", "........ll##........",
		"......#l#l#l##......", ".....#l#l#l###s.....", ".....#l######ss.....",
		".....##......ss.....", ".....#........s.....", ".....#........s.....",
	],
	"long": [
		"", "",
		".......lll###.......", "......#lll###s......", "....##ll#####sss....",
		"....###......sss....", "....##........ss....", "....##........ss....",
		"....##........ss....", "....##........ss....", "....##........ss....",
		"....##........ss....", "....##........ss....", "....##........ss....",
		"...###........sss...", "...###........sss...", "...##..........ss...",
		"...##..........ss...",
	],
	"bun": [
		"........l##s........", ".......l###ss.......",
		".......ssssss.......", "......#lll###s......", ".....#ll######s.....",
		".....##......ss.....", ".....#........s.....", ".....#........s.....",
	],
	"receding": [
		"", "", "",
		"......#......s......", ".....##......ss.....",
		".....##......ss.....", ".....#........s.....", ".....#........s.....",
	],
	"curly": [
		"", ".......l#ll#s.......",
		".....#ls#ls#ls#.....", "....#ls#ls#ls#ss....", "....s#ls#ls#ls#s....",
		"....#s#.#..#.#s#....", "....##........##....", "....#s........s#....",
	],
}

# --- Clothing, rows 15..19 (row 15 is the neck). Codes: J body, j shade,
# S shirt, A party accent, K skin, G brass, C dark collar, '.' background.
const CLOTHES := {
	"suit_tie": [
		"",
		"...JJJJSSAASSJJjj...",
		".JJJJJJjSAASjJJJjjj.",
		"JJJJJJJJjAAjJJJJjjjj",
		"JJJJJJJJJAAJJJJJjjjj",
	],
	"suit_open": [
		"",
		"...JJJJASKKSAJJjj...",
		".JJJJJjASKKSAjJJjjj.",
		"JJJJJJJjSSSSjJJJjjjj",
		"JJJJJJJJjSSjJJJJjjjj",
	],
	"uniform": [
		"",
		"...GGGJACCCCAJGGG...",
		".JJJJJJJJGjJJJJJjjj.",
		"JJJJAAJJJJjJJJJJjjjj",
		"JJJJJJJJJGjJJJJJjjjj",
	],
	"jumper": [
		"",
		"...JJJJCAKKACJJjj...",
		".JJJJJJCCCCCCJJJjjj.",
		"JJJJJJJJJJJJJJJJjjjj",
		"JJJJJJJJJJJJJJJJjjjj",
	],
}


## The choices that make a face, drawn in a fixed order from the id; `gender`
## ("f", "m" or "") picks the hair set and rules out facial hair on women
## without moving any other draw.
static func features(id: String, gender: String = "", bloc: String = "") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var f := {}
	f["skin"] = rng.randi_range(0, SKINS.size() - 1)
	f["face"] = rng.randi_range(0, FACES.size() - 1)
	var styles: Array = {"f": FEMALE_HAIR, "m": MALE_HAIR}.get(gender, HAIR_STYLES)
	f["hair_style"] = styles[rng.randi_range(0, HAIR_STYLES.size() - 1) % styles.size()]
	f["hair_colour"] = rng.randi_range(0, HAIRS.size() - 1)
	f["brows"] = "heavy" if rng.randf() < 0.5 else "thin"
	f["eyes"] = "dot" if rng.randf() < 0.5 else "dash"
	f["nose"] = rng.randi_range(0, 1)
	f["mouth"] = ["line", "smile", "frown"][rng.randi_range(0, 2)]
	var facial: bool = rng.randf() < 0.35 and f["hair_style"] not in ["bun", "long"] and gender != "f"
	var beard: String = FACIAL_HAIR[rng.randi_range(0, 2)]  # drawn always, so the draws after it never shift
	f["facial_hair"] = beard if facial else "none"
	f["glasses"] = rng.randf() < 0.25
	f["frames"] = FRAMES[rng.randi_range(0, FRAMES.size() - 1)]
	f["clothing"] = CLOTHING[rng.randi_range(0, CLOTHING.size() - 1)]
	var cloth: Array = {"uniform": UNIFORMS, "jumper": JUMPERS}.get(f["clothing"], SUITS)
	f["cloth"] = cloth[rng.randi_range(0, cloth.size() - 1)]
	f.merge(OVERRIDES.get(id, {}), true)
	if BLOC_LOOKS.has(bloc):
		f.merge(BLOC_LOOKS[bloc]["features"], true)
	return f


## Each bloc's leader carries one detail of the bloc (L2, 16-lessons-plan):
## features it fixes, then a mask painted last from row `top`. Every look sets
## `glasses`, so no bloc leader keeps a randomly drawn frame.
const TWEED := Color(0.40, 0.33, 0.24)
const BLOC_LOOKS := {
	"ld_circle": {"features": {"glasses": true, "frames": BRASS, "clothing": "suit_tie"}, "top": 7,
		"mask": ["......GGGGGGGG......", "", "", "", "", "", "", "", "", "", ".............GG....."], "codes": {"G": BRASS}},
	"ld_return": {"features": {"glasses": false, "clothing": "suit_open"}, "top": 1,
		"mask": ["......###..###......", ".....##########.....", ".....bbbbbbbbbb.....", "...##############..."],
		"codes": {"#": Color(0.24, 0.25, 0.22), "b": Color(0.10, 0.10, 0.10)}},
	"ld_bar": {"features": {"glasses": false, "clothing": "suit_open", "cloth": Color(0.15, 0.20, 0.36)}, "top": 16,
		"mask": ["......BBBkkBBB......", ".......BB..BB.W....."],
		"codes": {"B": Color(0.55, 0.10, 0.18), "k": Color(0.30, 0.05, 0.10), "W": SHIRT}},
	"nc_square": {"features": {"glasses": false, "clothing": "suit_tie"}, "top": 17,
		"mask": ["..rwrrwr............", "..rwrrwr............", ".....G.............."],
		"codes": {"r": Color(0.70, 0.14, 0.14), "w": SHIRT, "G": BRASS}},
	"nc_line": {"features": {"glasses": false, "clothing": "uniform", "cloth": Color(0.32, 0.36, 0.18)}, "top": 0,
		"mask": ["......########......", ".....##########.....", ".....##########.....",
			".....bbbbGGbbbb.....", "....kkkkkkkkkkkk...."],
		"codes": {"#": Color(0.30, 0.34, 0.16), "b": Color(0.50, 0.12, 0.12), "G": BRASS, "k": INK}},
	"nc_parish": {"features": {"glasses": false, "clothing": "jumper", "cloth": Color(0.11, 0.11, 0.13)}, "top": 16,
		"mask": ["......kkkWWkkk......"], "codes": {"k": Color(0.05, 0.05, 0.06), "W": SHIRT}},
	"sd_works": {"features": {"glasses": false, "clothing": "jumper"}, "top": 1,
		"mask": ["......########......", ".....##########.....", ".....#####ss###.....", "....ssssssssssss...."],
		"codes": {"#": TWEED, "s": Color(0.28, 0.231, 0.168)}},
	"sd_reform": {"features": {"glasses": true, "frames": FRAMES[0], "clothing": "suit_open"}, "top": 16,
		"mask": ["..............ur....", "..............ur....", "..............ur...."],
		"codes": {"u": Color(0.15, 0.30, 0.70), "r": Color(0.70, 0.14, 0.14)}},
	"ag_grange": {"features": {"glasses": false, "clothing": "jumper"}, "top": 1,
		"mask": ["......########......", "......########......", "......bbbbbbbb......", "..################.."],
		"codes": {"#": Color(0.86, 0.76, 0.46), "b": Color(0.45, 0.25, 0.15)}},
	"ag_leftout": {"features": {"glasses": false, "clothing": "jumper"}, "top": 15,
		"mask": [".......rrrrrr.......", "......rrsrrsrr......"],
		"codes": {"r": Color(0.72, 0.20, 0.14), "s": Color(0.50, 0.12, 0.08)}},
	"wf_shopfloor": {"features": {"glasses": false, "clothing": "jumper"}, "top": 1,
		"mask": [".......######.......", "......##l#####......", ".....###l######.....", "...ssssssssssssss..."],
		"codes": {"#": Color(0.92, 0.74, 0.12), "l": Color(1.0, 0.90, 0.50), "s": Color(0.70, 0.52, 0.06)}},
	"wf_nostalgics": {"features": {"glasses": false, "clothing": "suit_open", "hair_colour": 4}, "top": 1,
		"mask": ["......########......", ".....#ffffRfff#.....", "....#ffffffffff#....",
			"...##..........##...", "...##..........##...", "...##..........##...",
			"...##..........##...", "...##..........##...", "...##..........##..."],
		"codes": {"#": Color(0.40, 0.30, 0.22), "f": Color(0.58, 0.46, 0.34), "R": Color(0.75, 0.12, 0.10)}},
}


## Every pixel a bloc's detail paints, as [Vector2i, Color].
static func bloc_signature(bloc: String) -> Array:
	var look: Dictionary = BLOC_LOOKS[bloc]
	var out := []
	for r in look["mask"].size():
		var row: String = look["mask"][r]
		for x in row.length():
			if look["codes"].has(row[x]):
				out.append([Vector2i(x, int(look["top"]) + r), look["codes"][row[x]]])
	return out


## Named characters whose look is written down elsewhere. Only the listed
## features are fixed; the rest still come from the seed.
const OVERRIDES := {
	# Cyrus Baran, the guide: charcoal suit, white shirt, dark tie, grey hair.
	"baran": {"clothing": "suit_tie", "cloth": Color(0.22, 0.23, 0.26), "hair_colour": 4,
		"accent": Color(0.12, 0.12, 0.14)},
}


## The bust for `id` on its party's colour (alpha 0 = no party: slate).
static func generate(id: String, party_colour: Color, gender: String = "", bloc: String = "") -> Image:
	var f := features(id, gender, bloc)
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var accent: Color = f.get("accent", party_colour if party_colour.a > 0.0 else SLATE.lightened(0.3))
	img.fill(party_colour.darkened(0.2) if party_colour.a > 0.0 else SLATE)

	var skin: Color = SKINS[f["skin"]]
	var skin_shade := skin.darkened(0.2)
	var hair: Color = HAIRS[f["hair_colour"]]
	_paint_clothes(img, f, accent, skin, skin_shade)
	var face: Array = FACES[f["face"]]
	_paint_face(img, face, skin, skin_shade)
	if f["hair_style"] in ["bald", "receding"]:
		_put(img, 7, 4, skin.lightened(0.3))
		_put(img, 8, 4, skin.lightened(0.3))
	_paint_mask(img, _stretch(HAIR[f["hair_style"]], f["face"] - 1), {
		"#": hair, "s": hair.darkened(0.3), "l": hair.lightened(0.3)})
	_paint_features(img, f, face, skin, hair)
	if BLOC_LOOKS.has(bloc):
		_paint_mask(img, BLOC_LOOKS[bloc]["mask"], BLOC_LOOKS[bloc]["codes"], int(BLOC_LOOKS[bloc]["top"]))
	return img


static func _paint_clothes(img: Image, f: Dictionary, accent: Color, skin: Color, skin_shade: Color) -> void:
	var cloth: Color = f["cloth"]
	var codes := {
		"J": cloth, "j": cloth.darkened(0.3), "S": SHIRT, "A": accent,
		"K": skin_shade, "G": BRASS, "C": cloth.darkened(0.45),
	}
	_paint_mask(img, CLOTHES[f["clothing"]], codes, 15)
	for x in range(8, 12):  # the neck, in the chin's shadow
		_put(img, x, 15, skin_shade)


static func _paint_face(img: Image, face: Array, skin: Color, shade: Color) -> void:
	for r in face.size():
		var row: String = face[r]
		var right := row.rfind("#")
		for x in N:
			if row[x] == "#":
				_put(img, x, FACE_TOP + r, shade if x == right else skin)
	var left := _edge(face, 8, true)
	var right := _edge(face, 8, false)
	for y in [8, 9]:  # ears
		_put(img, left - 1, y, skin if y == 8 else shade)
		_put(img, right + 1, y, shade)


static func _paint_features(img: Image, f: Dictionary, face: Array, skin: Color, hair: Color) -> void:
	var brow := hair.darkened(0.35) if f["hair_colour"] < 4 else hair.darkened(0.15)
	if f["brows"] == "heavy":
		for x in [6, 7, 8, 11, 12, 13]:
			_put(img, x, 7, brow)
	else:
		for x in [7, 8, 11, 12]:
			_put(img, x, 6, brow)
	if f["eyes"] == "dash":
		for x in [7, 8, 11, 12]:
			_put(img, x, 8, INK)
	else:
		for x in [7, 12]:
			_put(img, x, 8, SHIRT)
		for x in [8, 11]:
			_put(img, x, 8, INK)

	var shade := skin.darkened(0.2)
	_put(img, 10, 9, shade)
	_put(img, 9, 10, shade)
	_put(img, 10, 10, shade)
	if f["nose"] == 1:
		_put(img, 10, 8, shade)
		_put(img, 11, 10, shade)

	var lip := skin.darkened(0.45).lerp(LIP_TINT, 0.3)
	var mouth := [Vector2i(8, 12), Vector2i(9, 12), Vector2i(10, 12), Vector2i(11, 12)]
	match f["mouth"]:
		"smile": mouth += [Vector2i(7, 11), Vector2i(12, 11)]
		"frown": mouth += [Vector2i(7, 13), Vector2i(12, 13)]

	var beard := hair if f["hair_colour"] != 0 else hair.lightened(0.08)
	match f["facial_hair"]:
		"moustache":
			for x in range(7, 13):
				_put(img, x, 11, beard.darkened(0.1))
		"beard", "stubble":
			var tint := beard if f["facial_hair"] == "beard" else skin.lerp(SLATE, 0.3)
			for r in face.size():
				var y: int = FACE_TOP + r
				var row: String = face[r]
				var l := row.find("#")
				var rr := row.rfind("#")
				for x in N:
					if row[x] != "#":
						continue
					var cheek: bool = y >= 9 and y <= 11 and (x == l or x == rr)
					if y >= 12 or cheek or (y == 11 and x >= 7 and x <= 12):
						_put(img, x, y, tint.darkened(0.2) if x == rr else tint)

	for p in mouth:
		_put(img, p.x, p.y, INK if f["facial_hair"] == "beard" else lip)
	if f["hair_colour"] >= 4 and f["facial_hair"] == "none":  # grey or white: lines of age
		_put(img, 7, 10, shade)
		_put(img, 12, 10, shade)

	if f["glasses"]:
		var frame: Color = f["frames"]
		for x in range(6, 14):
			_put(img, x, 7, frame)
		for x in range(_edge(face, 8, true), 7):
			_put(img, x, 8, frame)
		for x in range(13, _edge(face, 8, false) + 1):
			_put(img, x, 8, frame)
		# behind the lenses the eyes become pupils with a glint beside them;
		# the bridge stays on the top bar so pupils never touch the frame
		_put(img, 7, 8, LENS)
		_put(img, 8, 8, INK)
		_put(img, 11, 8, INK)
		_put(img, 12, 8, LENS)
		for x in [7, 8, 11, 12]:
			_put(img, x, 9, frame.lerp(LENS, 0.45))


## Leftmost or rightmost face pixel on row y.
static func _edge(face: Array, y: int, left: bool) -> int:
	var row: String = face[y - FACE_TOP]
	return row.find("#") if left else row.rfind("#")


## Widen (d > 0) or narrow (d < 0) a mask by moving each half outwards.
static func _stretch(mask: Array, d: int) -> Array:
	if d == 0:
		return mask
	var out := []
	for row: String in mask:
		if row == "":
			out.append(row)
			continue
		var s := ""
		for x in N:
			var src := x
			if d > 0:
				src = mini(x + 1, 9) if x <= 9 else maxi(x - 1, 10)
			else:
				src = x - 1 if x <= 9 else x + 1
			s += row[src] if src >= 0 and src < N else "."
		out.append(s)
	return out


static func _paint_mask(img: Image, mask: Array, codes: Dictionary, top := 0) -> void:
	for r in mask.size():
		var row: String = mask[r]
		for x in row.length():
			if codes.has(row[x]):
				_put(img, x, top + r, codes[row[x]])


static func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < N and y < N:
		img.set_pixel(x, y, c)
