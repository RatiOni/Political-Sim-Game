class_name RoomParliament
extends RefCounted

## The legislation desk's room: the National Assembly seen from the press
## gallery. A high back wall of arched windows over the public gallery, the
## Speaker under a lit canopy with the clerks and the mace before him, and
## benches climbing in a hemicycle toward us, every seat filled by a delegate
## in a muted wash of their party's colour, government on the left. When a
## division is called the members voting aye rise and the board counts.
##
## data: factions (snapshot rows: seats, color, in_coalition), bill (title or
## ""), division (true while a vote is being taken), ayes (0..1 share).

const CENTRE := Vector2(320, 196)   # the rostrum, at the far end of the floor
const ROWS := 5
const INNER := 100.0
const STEP := 41.0
const SQUASH := 0.66                # seen from above: circles read as ellipses
const WIDEN := 1.42                 # wide, so the tiers read as long curved rows
const ARC_FROM := PI * 0.09
const ARC_TO := PI * 0.91
const AISLES := 3                   # stairs dividing the benches into blocks
const AISLE_GAP := 0.06             # radians
const PITCH := 10.5                 # a member's width on the bench, at u = 1
const WINDOWS := [64.0, 146.0, 228.0, 412.0, 494.0]
const BOARD := Rect2(548, 46, 72, 96)
const WELL_FOOT := 232.0            # the well ends here, clear above the innermost tier

## The Chamber inside is the Chamber outside (`RegionVashtera`): yellow stucco
## and white stone, with oak, a red carpet up the tiers and green baize in the well.
const STUCCO := Color(0.84, 0.68, 0.40)
const STONE := Color(0.90, 0.87, 0.78)
const PANEL := Color(0.40, 0.26, 0.16)
const DARK_WOOD := Color(0.36, 0.23, 0.14)
const BROWN := Color(0.58, 0.42, 0.26)
const MAHOGANY := Color(0.24, 0.14, 0.09)
const PARQUET := Color(0.56, 0.40, 0.24)
const CARPET := Color(0.56, 0.16, 0.14)
const TIER := Color(0.27, 0.17, 0.12)        # the tier floors: dark boards, so no party's coat is lost on them
const BAIZE := Color(0.15, 0.40, 0.28)
const BRASS := Color(0.86, 0.66, 0.26)
const DESK_FACE := Color(0.38, 0.24, 0.14)
const DESK_TOP := Color(0.78, 0.62, 0.40)
const SUIT := Color(0.30, 0.29, 0.28)
const SKIN_LIT := Color(0.86, 0.72, 0.56)
const COLUMN := Color(0.92, 0.89, 0.80)
const COATS := [Color(0.30, 0.36, 0.48), Color(0.46, 0.30, 0.26), Color(0.34, 0.42, 0.34), Color(0.52, 0.48, 0.40), Color(0.24, 0.24, 0.28)]


## What the room shows, read from the app snapshot.
static func data_from(snapshot: Dictionary) -> Dictionary:
	var model: Dictionary = snapshot.get("legislation", {})
	var pending: Variant = model.get("pending")
	var ayes := 0.5
	var preview: Variant = model.get("pending_preview")
	if preview is Dictionary:
		# Every member votes, so the two counts make up the house.
		var cast := float(preview.get("votes_for", 0)) + float(preview.get("votes_against", 0))
		if cast > 0.0:
			ayes = float(preview.get("votes_for", 0)) / cast
	return {
		"factions": snapshot.get("factions", []),
		"bill": str(pending.get("name", "")) if pending is Dictionary else "",
		"division": pending is Dictionary,
		"ayes": ayes,
	}


static func paint(v: DeskView, t: float, d: Dictionary) -> void:
	var division := bool(d.get("division", false))
	var ayes := float(d.get("ayes", 0.0))
	v.ceiling(Vector2(320, 120), STUCCO.darkened(0.22), STUCCO.darkened(0.34), STONE.darkened(0.08), 40.0)
	_wall(v, t)
	_gallery(v, t)
	_board(v)
	_floor(v)
	_rostrum(v, t)
	# The well sits in the open floor inside the innermost arc and is painted
	# before the benches, so nothing in it can ever overprint a member.
	_well(v, t)
	_benches(v, t, d.get("factions", []), division, ayes, d.get("standing", []))
	_press_rail(v, t)
	# The parapet's panelled face, below the core picture on a tall frame.
	v.apron(DARK_WOOD.darkened(0.2), STONE.darkened(0.1), DESK_FACE, 72.0)
	# After dark the chandeliers light the benches under them, and the Speaker sits in the light.
	v.dusk()
	v.light(Vector2(320, 300), Vector2(330, 135), 0.72)
	v.light(Vector2(320, 176), Vector2(74, 92), 0.7)
	for x: float in [40.0, 600.0]:
		v.light(Vector2(x, 372), Vector2(64, 40), 0.8)
	if division:
		v.light(BOARD.get_center(), Vector2(80, 90), 0.8)
	_board_lamps(v, t, division, ayes, float(d.get("noes", -1.0)))
	_chandeliers(v, t)


# --- the back wall ------------------------------------------------------

static func _wall(v: DeskView, t: float) -> void:
	v.rect(v.left, 0, v.right - v.left, 200, STUCCO)
	v.rect(v.left, 22, v.right - v.left, 10, STUCCO.darkened(0.12))            # the cornice's shade
	# Coffered ceiling and a dentilled cornice.
	v.rect(v.left, 0, v.right - v.left, 22, STUCCO.darkened(0.25))
	for x in range(int(v.left) - 8, int(v.right) + 8, 40):
		v.line(Vector2(x, 0), Vector2(x, 14), STONE.darkened(0.45), 1.5)
	v.line(Vector2(v.left, 14), Vector2(v.right, 14), STONE.darkened(0.25), 2.0)
	for x in range(int(v.left), int(v.right), 7):
		v.rect(x, 16, 3.5, 3, STONE.darkened(0.3))
	v.line(Vector2(v.left, 21), Vector2(v.right, 21), STONE, 2.0)
	# Pilasters between the windows, with capitals and bases.
	for x in [v.left + 2.0, 22.0, 105.0, 187.0, 269.0, 371.0, 453.0, 535.0, v.right - 8.0]:
		v.rect(x, 22, 8, 124, STONE.darkened(0.35))
		v.line(Vector2(x + 2, 30), Vector2(x + 2, 140), STONE.darkened(0.15), 1.5)
		v.rect(x - 2, 22, 12, 4, STONE.darkened(0.1))
		v.rect(x - 2, 142, 12, 4, STONE.darkened(0.1))
	for cx in WINDOWS:
		_window(v, cx, t)
	# The string course the gallery hangs from.
	v.line(Vector2(v.left, 146), Vector2(v.right, 146), STONE.darkened(0.1), 2.0)


static func _window(v: DeskView, cx: float, t: float) -> void:
	var w := 21.0
	var top := 52.0
	var bottom := 134.0
	var arch := PackedVector2Array()
	for k in 13:
		var a := PI + PI * k / 12.0
		arch.append(Vector2(cx + cos(a) * w, top + sin(a) * w))
	arch.append(Vector2(cx + w, bottom))
	arch.append(Vector2(cx - w, bottom))
	v.poly(arch, v.sky_tone(0.1))
	v.sky(cx - w, top, w * 2.0, bottom - top, cx)
	v.accent(cx - w, top - w, w * 2.0, bottom - top + w)   # the sky beyond
	# Frame, mullions, transoms and the radiating arch bars.
	var frame := STONE.darkened(0.05)
	for k in 12:
		var a0 := PI + PI * k / 12.0
		var a1 := PI + PI * (k + 1) / 12.0
		v.line(Vector2(cx + cos(a0) * w, top + sin(a0) * w), Vector2(cx + cos(a1) * w, top + sin(a1) * w), frame, 2.0)
	for a in [PI * 1.25, PI * 1.5, PI * 1.75]:
		v.line(Vector2(cx, top), Vector2(cx + cos(a) * w, top + sin(a) * w), frame, 1.5)
	v.line(Vector2(cx - w, top), Vector2(cx - w, bottom), frame, 2.0)
	v.line(Vector2(cx + w, top), Vector2(cx + w, bottom), frame, 2.0)
	v.line(Vector2(cx, top), Vector2(cx, bottom), frame, 1.5)
	for y in [top, 80.0, 107.0]:
		v.line(Vector2(cx - w, y), Vector2(cx + w, y), frame, 1.5)
	v.rect(cx - w - 3, bottom, w * 2 + 6, 4, STONE)        # sill
	v.rect(cx - 3, top - w - 5, 6, 5, STONE)                # keystone


static func _gallery(v: DeskView, t: float) -> void:
	# The public gallery: two rows of spectators behind a balustrade.
	v.rect(v.left, 146, v.right - v.left, 54, PANEL)
	var first := int(floorf(v.left / 11.0))
	for row in 2:
		var foot := 160.0 + row * 7.0
		for i in range(first, first + int((v.right - v.left) / 11.0) + 1):
			var x := 3.0 + i * 11.0 + row * 5.5 + sin(i * 12.9 + row) * 1.5
			if absf(x - 320.0) < 40.0 or fmod(absf(i * 7.0 + row * 3.0), 9.0) < 1.0:
				continue
			var bob := 1.0 if sin(t * 0.45 + i * 1.3 + row * 2.0) > 0.93 else 0.0
			v.figure(x, foot - bob, (COATS[posmod(i * 3 + row, COATS.size())] as Color).darkened(0.25 - row * 0.1), "sit", t, 12.0 - row)
	# Balustrade: rails and turned balusters.
	v.rect(v.left, 168, v.right - v.left, 3, STONE.darkened(0.05))
	v.rect(v.left, 183, v.right - v.left, 2.5, STONE.darkened(0.2))
	for x in range(int(v.left), int(v.right), 8):
		v.rect(x, 171, 2, 12, STONE.darkened(0.35))
	# Wainscot below the gallery, down to the floor.
	v.rect(v.left, 185, v.right - v.left, 15, DARK_WOOD)
	for x in range(int(v.left), int(v.right), 24):
		v.line(Vector2(x, 187), Vector2(x, 199), MAHOGANY, 1.5)


static func _chandeliers(v: DeskView, t: float) -> void:
	for i in 4:
		var x: float = [104.0, 236.0, 404.0, 536.0][i]
		var drop: float = [62.0, 50.0, 50.0, 62.0][i]
		v.line(Vector2(x, 22), Vector2(x, drop - 10), BRASS.darkened(0.35), 1.5)
		v.light(Vector2(x, drop), Vector2(92, 84), 0.95)
		var breathe := 0.87 + 0.13 * sin(t * 0.6 + i * 1.9)
		var lamp := DeskView.LAMP * Color(breathe, breathe, breathe)
		# Two tiers of arms, a lit candle-bulb at each tip.
		for tier in 2:
			var y := drop - 6 + tier * 9.0
			var span := 18.0 - tier * 7.0
			v.line(Vector2(x - span, y + 2), Vector2(x + span, y + 2), BRASS, 1.5)
			for k in 5 - tier * 2:
				var px := x - span + k * span * 2.0 / maxf(1.0, 4 - tier * 2)
				v.rect(px - 1, y - 1, 2, 2, lamp)
		v.rect(x - 2, drop + 8, 4, 5, BRASS.darkened(0.2))


static func _board(v: DeskView) -> void:
	# The division board on the right wall: ayes fill as the vote is counted.
	var b := BOARD
	v.rect(b.position.x - 3, b.position.y - 3, b.size.x + 6, b.size.y + 6, STONE.darkened(0.2))
	v.rect(b.position.x, b.position.y, b.size.x, b.size.y, Color(0.08, 0.14, 0.12))
	v.line(Vector2(b.position.x + 2, b.position.y + 12), Vector2(b.end.x - 2, b.position.y + 12), DeskView.METAL.darkened(0.2), 1.5)
	v.line(Vector2(b.position.x + b.size.x * 0.5, b.position.y + 14), Vector2(b.position.x + b.size.x * 0.5, b.end.y - 4), DeskView.METAL.darkened(0.3), 1.5)
	for k in 8:
		v.rect(b.position.x + 6 + k * 8, b.position.y + 4, 5, 4, Color(0.18, 0.26, 0.23))
	for side in 2:
		for i in 30:
			_tally(v, side, i, Color(0.16, 0.23, 0.20))


## What burns on the board while a vote is counted: painted after nightfall, so
## it is as bright at midnight as at noon. `noes` < 0: everyone not aye is a
## no; else a count still climbing.
static func _board_lamps(v: DeskView, t: float, division: bool, ayes: float, noes: float = -1.0) -> void:
	if not division:
		return
	var b := BOARD
	if int(t) % 2 == 0:
		for k in 8:
			v.rect(b.position.x + 6 + k * 8, b.position.y + 4, 5, 4, DeskView.LAMP.darkened(0.1))
	var lit_ayes := int(round(ayes * 30.0))
	for i in lit_ayes:
		_tally(v, 0, i, DeskView.LAMP)
	for i in (30 - lit_ayes if noes < 0.0 else int(round(noes * 30.0))):
		_tally(v, 1, i, DeskView.LAMP)
	# The division bell.
	if fmod(t, 1.0) < 0.5:
		v.rect(b.position.x + b.size.x * 0.5 - 4, b.position.y - 10, 8, 5, DeskView.ALARM)


## The `i`th lamp of the ayes (0) or the noes (1), counted from the bottom.
static func _tally(v: DeskView, side: int, i: int, c: Color) -> void:
	v.rect(BOARD.position.x + 5 + side * 36 + (i % 5) * 6, BOARD.end.y - 9 - floorf(i / 5.0) * 12, 4, 8, c)


# --- the floor ------------------------------------------------------------

static func _floor(v: DeskView) -> void:
	# The chamber floor outside the benches: parquet, laid in long boards.
	v.rect(v.left, 200, v.right - v.left, 220, PARQUET)
	var y := 204.0
	var gap := 5.0
	while y < 420.0:
		v.line(Vector2(v.left, y), Vector2(v.right, y), PARQUET.darkened(0.16), 1.0)
		y += gap
		gap *= 1.16
	v.line(Vector2(v.left, 200), Vector2(v.right, 200), BROWN.lightened(0.1), 2.0)
	for cx: float in WINDOWS:                             # the windows' light on the boards
		v.sunpatch(Vector2(cx - 18, 204), Vector2(cx + 18, 204), 26.0, (cx - 320.0) * 0.10)


static func _rostrum(v: DeskView, t: float) -> void:
	# The Speaker's canopy, the hero of the room: a dark oak frame around a
	# lit panel, so the Speaker reads as a clean silhouette against it.
	var oak := Color(0.36, 0.22, 0.13)
	v.rect(280, 82, 80, 118, oak)
	v.poly(PackedVector2Array([Vector2(272, 88), Vector2(320, 58), Vector2(368, 88)]), oak)
	v.poly(PackedVector2Array([Vector2(282, 86), Vector2(320, 63), Vector2(358, 86)]), COLUMN.darkened(0.2))
	v.line(Vector2(272, 88), Vector2(368, 88), DeskView.PAPER.darkened(0.15), 2.0)
	v.line(Vector2(274, 94), Vector2(366, 94), COLUMN, 1.5)
	# The crest: a gilt shield in the pediment.
	v.rect(314, 69, 12, 12, DeskView.LAMP.darkened(0.25))
	v.rect(316, 71, 8, 6, DeskView.ALARM.darkened(0.35))
	v.rect(319, 81, 2, 3, DeskView.LAMP.darkened(0.25))
	# Fluted columns either side of the panel.
	for x: float in [282.0, 350.0]:
		v.rect(x, 96, 8, 74, COLUMN)
		v.line(Vector2(x + 2.5, 98), Vector2(x + 2.5, 168), COLUMN.lightened(0.25), 1.0)
		v.line(Vector2(x + 5.5, 98), Vector2(x + 5.5, 168), oak, 1.0)
		v.rect(x - 1, 95, 10, 3, DeskView.PAPER.darkened(0.3))
	var lit := 0.94 + 0.06 * sin(t * 0.5)
	v.rect(292, 98, 56, 70, BAIZE.darkened(0.15) * Color(lit, lit, lit))               # the hanging behind the chair
	for x: float in [301.0, 339.0]:
		v.line(Vector2(x, 102), Vector2(x, 164), BRASS.darkened(0.2), 1.0)
	# The Speaker's tall chair, and the Speaker in a black gown, wigged.
	var leather := Color(0.56, 0.18, 0.14)
	v.rect(307, 112, 26, 54, leather)
	v.rect(309, 108, 22, 5, leather.lightened(0.1))
	v.rect(308, 112, 24, 1.5, DeskView.LAMP.darkened(0.3))
	var nod := 1.0 if sin(t * 0.7) > 0.8 else 0.0
	var speaking := sin(t * 0.8) > 0.35
	v.figure(316, 168 + nod, Color(0.09, 0.09, 0.10), "point" if speaking else "sit", t, 34.0, DeskView.SKIN)
	v.rect(315, 134 + nod, 10, 3, DeskView.PAPER.lightened(0.1))      # wig and bands
	v.rect(318.5, 148 + nod, 3, 4, DeskView.PAPER.lightened(0.1))
	# Two brass sconces on the columns.
	for x: float in [280.0, 358.0]:
		var p := 0.88 + 0.12 * sin(t * 0.6 + x)
		v.rect(x, 108, 3, 4, DeskView.LAMP * Color(p, p, p))
	# The dais and its panelled front.
	v.rect(266, 166, 108, 20, COLUMN.darkened(0.35))
	v.rect(266, 166, 108, 2.5, DeskView.PAPER.darkened(0.2))
	for x in range(272, 368, 16):
		v.rect(x, 171, 12, 11, oak)
		v.rect(x + 1, 172, 10, 1, COLUMN)


static func _well(v: DeskView, t: float) -> void:
	# The well of the house: a green carpet before the dais, the clerks at
	# their table, the Table of the House with the mace, an usher pacing.
	# Everything stays above the innermost tier's floor (y ~235 at the centre,
	# rising toward the ends), so the members' heads have clear floor above them.
	var carpet := BAIZE
	v.poly(PackedVector2Array([Vector2(266, 186), Vector2(374, 186), Vector2(356, WELL_FOOT), Vector2(284, WELL_FOOT)]), carpet)
	v.poly(PackedVector2Array([Vector2(272, 189), Vector2(368, 189), Vector2(352, WELL_FOOT - 3), Vector2(288, WELL_FOOT - 3)]), carpet.darkened(0.3))
	# The clerks, wigged, behind their table.
	for i in 3:
		var x := 294.0 + i * 22.0
		var bob := 1.0 if sin(t * 0.5 + i * 2.2) > 0.9 else 0.0
		v.figure(x, 203 + bob, Color(0.10, 0.10, 0.11), "sit", t, 16.0, DeskView.SKIN)
		v.rect(x, 187 + bob, 4, 1.5, DeskView.PAPER)
	v.rect(282, 197, 76, 3.5, COLUMN)
	v.rect(282, 197, 76, 1.5, DeskView.PAPER.darkened(0.15))
	v.rect(285, 200.5, 70, 5, DARK_WOOD)
	# Papers on the clerks' table, one turned now and then.
	v.rect(288, 195, 8, 2, DeskView.PAPER)
	v.rect(344, 195, 8, 2, DeskView.PAPER)
	var turn := fmod(t * 0.25, 1.0)
	if turn < 0.15:
		v.line(Vector2(312, 196), Vector2(312 + 6 * cos(turn * PI / 0.15), 192), DeskView.PAPER, 1.5)
	else:
		v.rect(308, 195, 8, 2, DeskView.PAPER.darkened(0.1))
	# The Table of the House: dispatch boxes and the gilt mace.
	v.rect(294, 213, 52, 7, COLUMN.darkened(0.3))
	v.rect(294, 213, 52, 2, DESK_TOP)
	v.rect(298, 220, 3, 6, MAHOGANY)
	v.rect(339, 220, 3, 6, MAHOGANY)
	v.rect(300, 209, 8, 4, DeskView.PAPER.darkened(0.25))
	v.rect(332, 209, 8, 4, DeskView.PAPER.darkened(0.25))
	v.line(Vector2(309, 212), Vector2(331, 210.5), DeskView.LAMP, 2.0)
	v.rect(328, 207.5, 4, 4, DeskView.LAMP)
	# The usher paces the carpet in front of the Table.
	var pace := 0.5 - 0.5 * cos(t * 0.18)
	v.figure(290 + pace * 60.0, WELL_FOOT - 1, Color(0.12, 0.12, 0.13), "walk", t * 0.6, 16.0, DeskView.SKIN)


# --- the benches ----------------------------------------------------------

## Parties in chamber order, coloured exactly as the assembly strip does it
## (`SeatStrip.set_factions`): government first, then by size, through
## `UiPalette.party_colors`, so the room and the strip agree. [{color, seats}]
static func _parties(factions: Array) -> Array:
	var sorted := factions.duplicate()
	sorted.sort_custom(func(a, b):
		var ca := bool(a.get("in_coalition", false))
		var cb := bool(b.get("in_coalition", false))
		if ca != cb:
			return ca
		return int(a.get("seats", 0)) > int(b.get("seats", 0)))
	var hexes: Array = []
	for f in sorted:
		hexes.append(String(f.get("color", "")))
	var colours := UiPalette.party_colors(hexes)
	var out: Array = []
	for i in sorted.size():
		# Party coats, a little muted so the chamber reads by bloc.
		out.append({"color": colours[i].lerp(SUIT, 0.3), "seats": maxi(0, int(sorted[i].get("seats", 0))),
			"id": String(sorted[i].get("id", ""))})
	return out


## Largest-remainder apportionment of `n` drawn places among parties holding
## `seats`, so the room shows each party's true share however many places the
## benches hold. Sums to exactly `n` (all zeros when nobody holds a seat).
static func allocate_seats(seats: Array, n: int) -> Array[int]:
	var out: Array[int] = []
	out.resize(seats.size())
	out.fill(0)
	var total := 0
	for s in seats:
		total += maxi(0, int(s))
	if total <= 0 or n <= 0:
		return out
	var rest: Array = []
	var given := 0
	for i in seats.size():
		var quota := float(maxi(0, int(seats[i]))) * n / total
		out[i] = int(floorf(quota))
		given += out[i]
		rest.append([quota - out[i], int(seats[i]), i])
	# Biggest fraction first; a tie goes to the bigger party, then the earlier.
	rest.sort_custom(func(a, b):
		if a[0] != b[0]:
			return a[0] > b[0]
		if a[1] != b[1]:
			return a[1] > b[1]
		return a[2] < b[2])
	for k in n - given:
		out[rest[k][2]] += 1
	return out


## One coat colour per drawn place, in left-to-right chamber order.
static func _seat_colours(factions: Array, n: int) -> Array:
	var parties := _parties(factions)
	var seats: Array = []
	for p in parties:
		seats.append(p["seats"])
	var counts := allocate_seats(seats, n)
	var out: Array = []
	for i in parties.size():
		for _s in counts[i]:
			out.append(parties[i]["color"])
	while out.size() < n:
		out.append(DeskView.FIGURE)        # no assembly figures yet
	return out


## Every member's place as Vector2(row, angle), row by row, far to near.
static func _places() -> Array:
	var out: Array = []
	for r in ROWS:
		var radius := INNER + r * STEP
		var u := 1.2 + r / float(ROWS - 1) * 0.55
		var a := ARC_FROM + 0.004
		while a < ARC_TO:
			var past := _past_aisle(a, radius, u)
			if past > 0.0:
				a = past
				continue
			out.append(Vector2(r, a))
			a += (PITCH * u) / _speed(a, radius)
	return out


static func _on_arc(a: float, radius: float) -> Vector2:
	return CENTRE + Vector2(cos(a) * radius * WIDEN, sin(a) * radius * SQUASH)


## Screen distance per radian along the arc at angle `a`.
static func _speed(a: float, radius: float) -> float:
	return radius * Vector2(sin(a) * WIDEN, cos(a) * SQUASH).length()


## Where the bench goes on, if a member at `a` would sit on the stairs; 0 if not.
## The side stairs climb at a slant while a member sits upright, so on the side
## they lean to there is a place less.
static func _past_aisle(a: float, radius: float, u: float) -> float:
	for i in AISLES:
		var mid := _aisle_angle(i)
		var lean := cos(mid) * WIDEN / (sin(mid) * SQUASH) * 5.5 * u
		var per := _speed(mid, radius)
		var stairs := AISLE_GAP * 0.42 + 3.5 * u / per
		if a > mid - stairs - maxf(0.0, -lean) / per and a < mid + stairs + maxf(0.0, lean) / per:
			return mid + stairs + maxf(0.0, lean) / per
	return 0.0


static func _aisle_angle(i: int) -> float:
	return ARC_FROM + (ARC_TO - ARC_FROM) * (i + 1) / float(AISLES + 1)


## A band of constant screen height `h` hanging under the arc at `radius`.
static func _strip(v: DeskView, radius: float, a0: float, a1: float, h: float, c: Color) -> void:
	var pts := PackedVector2Array()
	var n := 24
	for k in n + 1:
		pts.append(_on_arc(lerpf(a0, a1, k / float(n)), radius))
	for k in n + 1:
		pts.append(_on_arc(lerpf(a1, a0, k / float(n)), radius) + Vector2(0, h))
	v.poly(pts, c)


static func _arc_line(v: DeskView, radius: float, a0: float, a1: float, c: Color, width: float, dy: float = 0.0) -> void:
	var prev := Vector2.ZERO
	for k in 25:
		var p := _on_arc(lerpf(a0, a1, k / 24.0), radius) + Vector2(0, dy)
		if k > 0:
			v.line(prev, p, c, width)
		prev = p


## The hemicycle as continuous tiers climbing toward us. Each tier is a row
## of members, shoulder to shoulder, behind one long curved desk; tiers are
## drawn far to near so each desk covers its own members' laps. Seats are
## coloured by party wedge, government on the left; aisles of steps cut the
## tiers into blocks.
static func _benches(v: DeskView, t: float, factions: Array, division: bool, ayes: float, rising: Array = []) -> void:
	# Parties are wedges: every place in every tier is ranked left to right
	# (by angle, the far tier first on a tie) and each party takes the next
	# run of places, so the government holds the left, each party is
	# contiguous, and each holds exactly its largest-remainder share.
	var places := _places()
	var n := places.size()
	var order: Array = range(n)
	order.sort_custom(func(i, j):
		if places[i].y != places[j].y:
			return places[i].y > places[j].y
		return places[i].x < places[j].x)
	var rank: Array[int] = []
	rank.resize(n)
	for k in n:
		rank[order[k]] = k
	var colours := _seat_colours(factions, n)
	var standing := int(round(ayes * n)) if division else 0
	# Floors and stairs go down first, under every member: the tier floors,
	# dark, so heads and shoulders stand out on them, and the aisle stairs
	# cut through every tier. Drawn after the members, the stairs used to
	# clip the coats of the members sitting beside them.
	for r in ROWS:
		_strip(v, INNER + r * STEP - STEP * 0.75, ARC_FROM - 0.02, ARC_TO + 0.02, STEP * 0.75 * SQUASH + 3.0, TIER)
	for i in AISLES:
		var a := _aisle_angle(i)
		var w := AISLE_GAP * 0.42
		var outer := INNER + (ROWS - 1) * STEP + 12
		v.poly(PackedVector2Array([_on_arc(a - w, INNER - 14), _on_arc(a + w, INNER - 14),
				_on_arc(a + w, outer), _on_arc(a - w, outer)]), CARPET.lightened(0.08))
		for s in ROWS * 2:
			var rad := INNER - 12 + s * STEP * 0.5
			v.line(_on_arc(a - w, rad), _on_arc(a + w, rad), BRASS if s % 2 == 0 else CARPET.darkened(0.3), 1.0)
	var index := 0
	for r in ROWS:
		var radius := INNER + r * STEP
		var near := r / float(ROWS - 1)
		var u := 1.2 + near * 0.55
		var desk_h := 5.0 + near * 3.0
		# Members along the arc, stepping by screen distance (see _places).
		var k := 0
		while index < n and int(places[index].x) == r:
			var seat := rank[index]
			var shift := 1.0 if sin(t * 0.6 + r * 3.1 + k * 1.7) > 0.97 else 0.0
			# `rising` names each place (the Division, bloc by bloc); else the first ayes stand.
			var up: bool = rising[seat] if seat < rising.size() else seat < standing
			_member(v, _on_arc(places[index].y, radius), u, colours[seat], up, shift, r * 131 + k)
			index += 1
			k += 1
		# The long desk of each block: a lit top edge over a panelled face.
		for block in AISLES + 1:
			var a0 := ARC_FROM if block == 0 else _aisle_angle(block - 1) + AISLE_GAP * 0.5
			var a1 := ARC_TO if block == AISLES else _aisle_angle(block) - AISLE_GAP * 0.5
			_strip(v, radius, a0, a1, desk_h, DESK_FACE)
			_strip(v, radius, a0, a1, 2.2 + near, DESK_TOP.darkened(0.2 * (1.0 - near)))
			_arc_line(v, radius, a0, a1, MAHOGANY, 1.0, desk_h)
			# Panel joints, papers and reading lamps along the desk.
			var steps := int((a1 - a0) * radius / 20.0)
			for s in range(1, steps):
				var q := _on_arc(lerpf(a0, a1, s / float(steps)), radius)
				v.line(q + Vector2(0, 3), q + Vector2(0, desk_h - 1), DESK_FACE.lightened(0.15), 1.0)
				match (s + r) % 4:
					0:
						v.rect(q.x - 2, q.y - 1.5, 4 + near * 2, 1.5, DeskView.PAPER)
					2:
						var glow := 0.85 + 0.15 * sin(t * 0.7 + s + r)
						v.rect(q.x, q.y - 3, 1.5 + near, 2 + near, DeskView.LAMP * Color(glow, glow, glow))


## One member: a face over a shoulder line in party colour, a head taller
## when standing for the ayes in a division.
static func _member(v: DeskView, p: Vector2, u: float, coat: Color, rise: bool, shift: float, n: int) -> void:
	var up := (5.0 * u if rise else 0.0) + shift
	var x := p.x - 2.0 * u
	var y := p.y - 11.0 * u - up
	v.rect(x, y, 4 * u, 4 * u, SKIN_LIT)
	if n % 7 != 0:                                   # one in seven bald
		v.rect(x, y, 4 * u, 1.4 * u, DeskView.HAIR[n % 3])
	v.rect(x - 1.5 * u, y + 5 * u, 7 * u, 6 * u + up, coat)
	v.rect(x + 1.2 * u, y + 5 * u, 1.6 * u, 1.6 * u, DeskView.PAPER.darkened(0.1))   # shirt front


# --- our side of the chamber ---------------------------------------------

static func _press_rail(v: DeskView, t: float) -> void:
	# Our vantage: the press gallery's parapet across the foot of the frame,
	# reporters at desks in the corners nearest us.
	v.rect(v.left, 392, v.right - v.left, 28, DARK_WOOD.darkened(0.25))
	v.rect(v.left, 392, v.right - v.left, 3, STONE.lightened(0.05))
	v.rect(v.left, 395, v.right - v.left, 1.5, MAHOGANY)
	for x in range(int(v.left) - 4, int(v.right) + 8, 9):
		v.rect(x, 398, 4, 13, STONE.darkened(0.35))
	v.rect(v.left, 411, v.right - v.left, 2.5, STONE.darkened(0.1))
	v.rect(v.left, 413, v.right - v.left, 7, MAHOGANY)
	for side in 2:
		var s := -1.0 if side == 0 else 1.0
		var base := 320.0 + s * 268.0
		var lean := 1.0 if sin(t * 0.3 + side * 2.0) > 0.5 else 0.0
		v.figure(base - s * 4.0 - 3.0, 394 + lean, Color(0.22, 0.24, 0.30) if side == 0 else Color(0.30, 0.26, 0.22), "sit", t, 40.0, DeskView.SKIN)
		v.rect(base - 46, 376, 92, 16, DESK_FACE)
		v.rect(base - 46, 376, 92, 2.5, DESK_TOP)
		var x := base - s * 26.0
		var typing := 1.0 if sin(t * 2.0 + side) > 0.0 else 0.0
		v.rect(x - 8, 368 - typing, 16, 8 + typing, DeskView.METAL.darkened(0.15))
		v.rect(x - 6, 362, 12, 6, DeskView.PAPER)
		var flick := 0.85 + 0.15 * sin(t * 0.5 + side)
		var lx := base + s * 30.0
		v.rect(lx - 3, 360, 8, 3, Color(0.22, 0.40, 0.27))
		v.rect(lx, 363, 2, 13, DeskView.METAL.darkened(0.3))
		v.rect(lx - 1, 363, 4, 2, DeskView.LAMP * Color(flick, flick, flick))
