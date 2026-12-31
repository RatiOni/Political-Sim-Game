extends RefCounted
## The same crowds on Vashtera's region picture, in the road before the
## Assembly, drawn by RegionView after its own moving things.

const Square = preload("res://scripts/native/presentation/stage/square.gd")


static func draw(view: Control, life: RegionLife, s: RegionScene, t: float) -> void:
	var out: Array = blocks(rows_for(view), s.landmark_x, s.road_top, t, Overlay.reduced_motion(view)) if s.id == "vashtera" else []
	view.set_meta("square_blocks", out.size())  # what a test reads: the picture still draws the crowd
	for block in out:
		var at: Rect2 = block[0]
		life._blk(at.position.x, at.position.y, at.size.x, at.size.y, block[1])


## The live movements in the snapshot of whichever parent holds one (the app).
static func rows_for(view: Node) -> Array:
	var node := view.get_parent()
	while node != null:
		if "snapshot" in node and node.get("snapshot") is Dictionary:
			return (node.get("snapshot") as Dictionary).get("stage", {}).get("square", {}).get("movements", [])
		node = node.get_parent()
	return []


## Every block of the crowds as [Rect2 in scene pixels, Color]: the people (less
## those gone home) and one banner per movement. `still` (reduced motion) holds
## them all in place.
static func blocks(rows: Array, centre: int, road_top: int, t: float, still: bool) -> Array:
	var out: Array = []
	if rows.is_empty():
		return out
	var clock := 0.0 if still else t
	var there: Array[bool] = []  # one per figure, false once gone home
	for row: Dictionary in rows:
		var count := Square.heads(float(row.shown))
		for i in count:
			there.append(not (bool(row.get("spoken", false)) and Square.gone_home(i, count)))
	var heads := there.size()
	var half := minf(18.0 + heads * 1.3, centre - 6.0)
	for i in heads:
		if not there[i]:
			continue
		var k := absi(hash([i, 7]))
		var x := centre - half + fposmod(k / 97.0, 1.0) * 2.0 * half
		var foot := float(road_top + 6 + (i % 4) * 5) - (1.0 if sin(clock * 3.0 + k % 17) > 0.75 else 0.0)
		var coat: Color = RegionLife.COATS[k % RegionLife.COATS.size()]
		out.append([Rect2(x, foot - 10, 2, 2), RegionLife.SKIN.darkened(0.3)])
		out.append([Rect2(x - 0.5, foot - 8, 3, 4), coat])
		out.append([Rect2(x, foot - 4, 2, 4), Color(0.1, 0.1, 0.12)])
		if k % 9 == 0:
			out.append([Rect2(x + 1, foot - 17, 1, 7), Color(0.30, 0.22, 0.14)])
			out.append([Rect2(x - 2, foot - 21, 7, 4), Color(0.85, 0.82, 0.72) if k % 2 else Color(0.83, 0.30, 0.22)])
	# Two movements at most (MovementsSim.MAX_LIVE), banners side by side.
	for i in rows.size():
		var words := String(rows[i].banner)
		var width := RegionDetails.text_width(words)
		var shift := 0.0 if rows.size() == 1 else (i * 2 - 1) * maxf(half * 0.5, width * 0.5 + 4.0)
		var x := roundf(centre + shift - width * 0.5)
		var y := float(road_top - 18)
		out.append([Rect2(x - 4, y - 3, 1, 22), Color(0.30, 0.22, 0.14)])
		out.append([Rect2(x + width + 3, y - 3, 1, 22), Color(0.30, 0.22, 0.14)])
		out.append([Rect2(x - 3, y - 2, width + 6, 9), Color("#d8cfb4")])
		for c in words.length():
			var glyph: Array = RegionDetails.GLYPHS.get(words[c], RegionDetails.GLYPHS[" "])
			for r in 5:
				for b in 3:
					if int(glyph[r]) & (4 >> b):
						out.append([Rect2(x + c * 4 + b, y + r, 1, 1), Color("#7a2232")])
	return out
