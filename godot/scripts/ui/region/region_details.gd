class_name RegionDetails
extends RefCounted

## The baked small print of a region picture: things that reward a close
## look and never move. Kostrel's covered market and vineyards, Kelvet's
## harbour cranes and tram wires, campaign posters in the parties' own
## colours, graffiti tags, a rooftop telescope, washing lines, snow on the
## roofs in winter and a moon in the right phase. `RegionBake` calls in at
## fixed points; anything that moves is `RegionLife` / `RegionExtras`.

const SNOW := Color(0.80, 0.82, 0.88)
const FALLBACK_PARTIES := [
	{"name": "Liberal Democrats", "color": "#d9a33a"}, {"name": "National Conservatives", "color": "#2f4f8f"},
	{"name": "Social Democrats", "color": "#b8403a"}, {"name": "Agrarian Union", "color": "#4f7a3a"},
	{"name": "Workers Front", "color": "#8f2a2a"},
]

## A 3x5 pixel font, rows top to bottom, bit 2 = left column.
const GLYPHS := {
	"A": [2, 5, 7, 5, 5], "B": [6, 5, 6, 5, 6], "C": [3, 4, 4, 4, 3], "D": [6, 5, 5, 5, 6],
	"E": [7, 4, 6, 4, 7], "F": [7, 4, 6, 4, 4], "G": [3, 4, 5, 5, 3], "H": [5, 5, 7, 5, 5],
	"I": [7, 2, 2, 2, 7], "J": [1, 1, 1, 5, 2], "K": [5, 5, 6, 5, 5], "L": [4, 4, 4, 4, 7],
	"M": [5, 7, 7, 5, 5], "N": [6, 5, 5, 5, 5], "O": [2, 5, 5, 5, 2], "P": [6, 5, 6, 4, 4],
	"Q": [2, 5, 5, 6, 3], "R": [6, 5, 6, 5, 5], "S": [3, 4, 2, 1, 6], "T": [7, 2, 2, 2, 2],
	"U": [5, 5, 5, 5, 7], "V": [5, 5, 5, 2, 2], "W": [5, 5, 7, 7, 5], "X": [5, 5, 2, 5, 5],
	"Y": [5, 5, 2, 2, 2], "Z": [7, 1, 2, 4, 7], "!": [2, 2, 2, 0, 2], " ": [0, 0, 0, 0, 0],
}


static func text_width(text: String) -> int:
	return text.length() * 4 - 1


static func text(img: Image, x: int, y: int, words: String, c: Color, alpha: float = 1.0) -> void:
	for i in words.length():
		var rows: Array = GLYPHS.get(words[i], GLYPHS[" "])
		for r in 5:
			for b in 3:
				if int(rows[r]) & (4 >> b):
					RegionBake.blend(img, x + i * 4 + b, y + r, c, alpha)


static func party_color(p: Dictionary) -> Color:
	var hex := String(p.get("color", ""))
	return Color.html(hex) if Color.html_is_valid(hex) else Color(0.6, 0.5, 0.3)


static func initials(p: Dictionary) -> String:
	var out := ""
	for word in String(p.get("name", "?")).replace("'", "").split(" ", false):
		out += word[0].to_upper()
	return out.left(3)


static func parties(s: RegionScene) -> Array:
	return s.parties if not s.parties.is_empty() else FALLBACK_PARTIES


# --- sky -------------------------------------------------------------------

## The moon in the phase of the game's day (a 29.5-day month), replacing the
## bake's full disc: the dark limb is the sky's own colour eating the disc.
static func moon(img: Image, s: RegionScene) -> void:
	if s.trouble >= 0.6:
		return
	var mx := int(s.cols * (0.15 + s.roll(1) * 0.7))
	var my := int(s.horizon * 0.22)
	var phase := s.moon_phase()           # 0 new .. 0.5 full .. 1 new
	var lit_side := 1.0 if phase < 0.5 else -1.0
	var k := cos(phase * TAU)             # 1 new, -1 full
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			if Vector2(dx, dy).length() >= 4.5:
				continue
			# Terminator: an ellipse of half-width |k|*r across the disc.
			var half := sqrt(maxf(0.0, 20.25 - dy * dy))
			var edge := -k * half
			var lit := (dx * lit_side) > edge
			if not lit:
				var sky := RegionBake.SKY_TOP.lerp(RegionBake.SKY_LOW, float(my + dy) / s.horizon)
				RegionBake.dot(img, mx + dx, my + dy, sky.lerp(Color(0.88, 0.86, 0.78), 0.06))


# --- the land --------------------------------------------------------------

## Kostrel's southern steppe: vine rows and orchard rounds on the slope.
static func steppe(img: Image, s: RegionScene) -> void:
	var vine := Color(0.12, 0.16, 0.07)
	var autumn := s.season() == "autumn"
	for row in range(s.horizon + 4, s.ground - 3, 3):
		for x in range(0, s.cols, 2):
			if s.roll(x / 7, row, 3) < 0.75:
				RegionBake.dot(img, x, row, vine.lightened(0.08 * ((x / 7) % 2)))
				if autumn and s.roll(x, row, 4) < 0.15:
					RegionBake.dot(img, x, row - 1, Color(0.32, 0.12, 0.22))   # grapes
	for i in int(s.cols / 18):
		var ox := s.rng.randi_range(0, s.cols)
		var oy := s.rng.randi_range(s.horizon + 2, s.horizon + 14)
		RegionBake.fill(img, ox, oy, 1, 3, Color(0.14, 0.10, 0.07))
		for dy in range(-3, 1):
			RegionBake.fill(img, ox - 2 + absi(dy + 1) / 2, oy + dy, 5 - absi(dy + 1), 1, Color(0.10, 0.17, 0.08))
		if autumn or s.season() == "summer":
			RegionBake.dot(img, ox + 1, oy - 2, Color(0.70, 0.36, 0.12))   # fruit


## Rovets covered market (an iron-and-glass hall with a low dome) and the
## wine co-operative's water tower and cellar door beside it.
static func market(img: Image, s: RegionScene) -> void:
	var cx := s.landmark_x
	var g := s.ground
	var stone := Color(0.46, 0.43, 0.37)
	var glass := Color(0.20, 0.26, 0.30)
	RegionBake.fill(img, cx - 60, g - 34, 120, 34, stone)
	RegionBake.fill(img, cx - 62, g - 37, 124, 3, stone.lightened(0.2))
	for ax in range(cx - 56, cx + 52, 14):         # arched bays, lit inside
		RegionBake.fill(img, ax, g - 26, 10, 22, RegionBake.LIT.darkened(0.25))
		RegionBake.fill(img, ax, g - 26, 10, 2, stone.lightened(0.1))
		RegionBake.fill(img, ax + 4, g - 24, 1, 20, stone.darkened(0.2))
		s.lit_windows.append(Vector2i(ax + 5, g - 15))
	for i in 18:                                    # glass roof, ribbed
		var inset := i * 3
		RegionBake.fill(img, cx - 58 + inset, g - 38 - i, 116 - inset * 2, 1, glass.lightened(0.04 * (i % 2)))
	RegionBake.fill(img, cx - 2, g - 66, 4, 10, RegionBake.IRON.lightened(0.3))
	RegionBake.fill(img, cx - 6, g - 58, 12, 3, RegionBake.GOLD.darkened(0.25))
	s.flag_at = Vector2i(cx, g - 74)
	RegionBake.fill(img, cx, g - 74, 1, 10, RegionBake.IRON.lightened(0.4))
	# Signboard: ROVETS MARKET in the 3x5 face.
	var sign := "ROVETS MARKET"
	RegionBake.fill(img, cx - text_width(sign) / 2 - 2, g - 45, text_width(sign) + 4, 7, Color(0.10, 0.09, 0.08))
	text(img, cx - text_width(sign) / 2, g - 44, sign, RegionBake.GOLD, 0.9)
	# The co-operative: water tower on legs, a barrel-vault cellar door.
	var wx := cx + 84
	for leg in [wx - 6, wx + 5]:
		RegionBake.fill(img, leg, g - 50, 1, 50, RegionBake.IRON.lightened(0.2))
	RegionBake.fill(img, wx - 9, g - 64, 18, 14, Color(0.40, 0.30, 0.22))
	RegionBake.fill(img, wx - 10, g - 66, 20, 2, Color(0.30, 0.22, 0.16))
	text(img, wx - 7, g - 62, "VIN", RegionBake.LIT.darkened(0.2), 0.8)
	RegionBake.fill(img, wx - 22, g - 16, 26, 16, stone.darkened(0.15))
	RegionBake.fill(img, wx - 16, g - 12, 12, 12, RegionBake.BOARD)
	for bx in [wx - 26, wx - 30, wx + 8]:            # barrels stacked by the door
		RegionBake.fill(img, bx, g - 5, 4, 5, Color(0.36, 0.22, 0.12))
		RegionBake.fill(img, bx, g - 3, 4, 1, RegionBake.IRON)


# --- walls -----------------------------------------------------------------

## Posters in the parties' colours and spray-painted initials, on house
## fronts to the left of the door, below the first windows.
static func walls(img: Image, s: RegionScene) -> void:
	var ps := parties(s)
	for b in s.buildings:
		var kind := int(b["kind"])
		if not kind in [RegionScene.Build.COTTAGE, RegionScene.Build.TOWNHOUSE, RegionScene.Build.BLOCK]:
			continue
		var x := int(b["x"])
		var w := int(b["w"])
		if w < 18:
			continue
		var r := s.roll(x, 51)
		var p: Dictionary = ps[int(s.roll(x, 52) * ps.size()) % ps.size()]
		if r < 0.22:
			var px := x + 2
			var py := s.ground - 13
			var c := party_color(p)
			RegionBake.fill(img, px, py, 5, 7, Color(0.85, 0.82, 0.72))
			RegionBake.fill(img, px, py, 5, 3, c)
			RegionBake.fill(img, px + 1, py + 4, 3, 1, c.darkened(0.3))
			RegionBake.fill(img, px + 2, py + 1, 1, 2, Color(0.85, 0.82, 0.72))   # a face
			s.posters.append({"x": px, "y": py, "party": initials(p)})
		elif r < 0.34:
			var tag := initials(p)
			if s.roll(x, 53) < 0.4:
				tag += "!"
			if text_width(tag) <= w / 2 - 3:
				var shade := party_color(p).lightened(0.25)
				text(img, x + 2, s.ground - 9, tag, shade, 0.65)


## A long slogan on a low wall in the foreground verge (dry scenes only).
static func slogan_wall(img: Image, s: RegionScene) -> void:
	if s.water_top >= 0:
		return
	var ps := parties(s)
	var p: Dictionary = ps[absi(hash(s.id)) % ps.size()]
	var lines := ["VOTE " + initials(p), initials(p) + " OUT", "BREAD NOT WORDS", "WORK FOR ALL", "NO MORE LIES"]
	var words: String = lines[absi(hash([s.id, "slogan"])) % lines.size()]
	var w := text_width(words) + 8
	var x := int(s.cols * (0.08 + s.roll(61) * 0.25))
	var y := s.front + 3
	RegionBake.fill(img, x, y, w, 8, Color(0.24, 0.23, 0.21))
	RegionBake.fill(img, x, y, w, 1, Color(0.32, 0.31, 0.29))
	text(img, x + 4, y + 2, words, party_color(p).lightened(0.3), 0.75)


## Washing lines strung between neighbouring houses; positions recorded so
## the cloths can move in the wind.
static func washing(s: RegionScene) -> void:
	for i in s.buildings.size() - 1:
		var a: Dictionary = s.buildings[i]
		var b: Dictionary = s.buildings[i + 1]
		if not int(a["kind"]) in [RegionScene.Build.TOWNHOUSE, RegionScene.Build.COTTAGE, RegionScene.Build.BLOCK]:
			continue
		if int(b["kind"]) == RegionScene.Build.LOT or int(b["x"]) - int(a["x"]) - int(a["w"]) > 30:   # a line needs a wall at both ends
			continue
		if s.roll(int(a["x"]), 71) > 0.14:
			continue
		var y := s.ground - mini(int(a["h"]), int(b["h"])) + 6
		s.washing.append({"x": int(a["x"]) + int(a["w"]) - 8, "w": 14, "y": y})


## A telescope on one flat roof, its tripod and tube against the sky; a
## balcony per block for a late-night smoker.
static func rooftops(img: Image, s: RegionScene) -> void:
	for b in s.buildings:
		if int(b["kind"]) != RegionScene.Build.BLOCK:
			continue
		var x := int(b["x"])
		var top := s.ground - int(b["h"])
		if s.telescope.x < 0 and s.roll(x, 81) < 0.5 and x > s.cols * 0.1:
			s.telescope = Vector2i(x + int(b["w"]) / 2, top - 2)
			var t := s.telescope
			RegionBake.dot(img, t.x - 1, t.y + 1, RegionBake.IRON.lightened(0.35))
			RegionBake.dot(img, t.x + 1, t.y + 1, RegionBake.IRON.lightened(0.35))
			RegionBake.dot(img, t.x, t.y, RegionBake.IRON.lightened(0.35))
			RegionBake.fill(img, t.x - 2, t.y - 2, 4, 1, RegionBake.IRON.lightened(0.5))
			RegionBake.dot(img, t.x + 2, t.y - 3, RegionBake.IRON.lightened(0.5))
		if int(b["storeys"]) >= 4 and s.roll(x, 82) < 0.6:
			s.balconies.append(Vector2i(x + 4, s.ground - 21))


# --- seasons and the harbour -----------------------------------------------

## Winter: snow along every roofline and kerb, drifts on the pavement edge.
static func snow(img: Image, s: RegionScene) -> void:
	if s.season() != "winter":
		return
	for x in s.cols:
		var y := s.front_top[x] if x < s.front_top.size() else s.ground
		if y < s.ground - 4:
			RegionBake.fill(img, x, y - 1, 1, 2, SNOW.darkened(0.15 * float(x % 3 == 0)))
		if s.roll(x, 91) < 0.5:
			RegionBake.dot(img, x, s.road_top - 2, SNOW.darkened(0.2))
		if s.water_top < 0 and s.roll(x, 92) < 0.6:
			RegionBake.dot(img, x, s.front + 2, SNOW.darkened(0.1))


## Kelvet's harbour: three gantry cranes on the quay, their tips recorded
## for the blinking lights; and the capital's tram wire over the near lane.
static func harbour(img: Image, s: RegionScene) -> void:
	if s.id == "kelvet":
		for k in 3:
			var x := int(s.cols * (0.08 + k * 0.08))
			var top := s.horizon - 30 + k * 4
			RegionBake.fill(img, x, top, 2, s.ground - top, RegionBake.IRON.lightened(0.15))
			RegionBake.fill(img, x + 14, top + 6, 2, s.ground - top - 6, RegionBake.IRON.lightened(0.15))
			RegionBake.fill(img, x - 10, top, 40, 2, RegionBake.GOLD.darkened(0.45))
			for d in range(0, 14, 2):
				RegionBake.dot(img, x + 2 + d, top + 2 + d / 2, RegionBake.IRON.lightened(0.1))
			s.crane_tips.append(Vector2i(x + 29, top - 1))
	if s.tram():
		RegionBake.fill(img, 0, s.ground - 30, s.cols, 1, RegionBake.IRON.lightened(0.2))
		RegionBake.fill(img, 0, s.road_top + 3 + int(s.road_h * 0.45) + 6, s.cols, 1, RegionBake.KERB.darkened(0.1))
	if s.paved:
		for sx in range(30, s.cols, 160):                  # tram and bus stops
			RegionBake.fill(img, sx, s.road_top - 14, 1, 13, RegionBake.IRON.lightened(0.4))
			RegionBake.fill(img, sx - 2, s.road_top - 16, 5, 3, Color(0.86, 0.70, 0.25))
			s.stops.append(sx)
