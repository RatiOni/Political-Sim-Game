class_name RegionLocals
extends RefCounted

## What only one region has, drawn per frame, keyed by region id (an unknown
## id simply has none of these and keeps the shared life of `RegionExtras`):
##
##   vashtera  a guard pacing the Assembly steps; one drum window lit all
##             night with a minister pacing behind it
##   karsen    church bells swinging in their belfries on the hour (the
##             bridge traffic and the river barge are `RegionLife`'s)
##   zavost    the shift change pouring out of the works gate at 6, 14, 22;
##             a welder's arc flashing in the shed windows
##   darev     the sentry's cigarette in the tower cabin; the searchlight
##             sweep; a fox trotting along the border fence at night
##   orvena    a night watchman with a lantern between the tents and the
##             co-operative; by day a porter shuttling sacks from the dock
##             and a boy flying a kite
##   sela      a tractor crossing the far field; a crow landing on a scarecrow
##   anera     a monk with a lantern in the monastery yard and the herders'
##             fire on the far savanna by night; cattle grazing it by day
##   kelvet    harbour-crane lights blinking S-O-S in Morse
##   vetrenka  the lighthouse beam; its keeper on the gallery; a dark boat
##             flashing a smuggler's signal out on the water
##   kostrel   grape carts heaped purple in autumn (a barrel cart otherwise);
##             a barrel rolled out of the co-operative's cellar

const INK := Color(0.07, 0.07, 0.09)
const MORSE := "1010100011101110111000101010000000"   # S O S, then rest


static func draw(l: RegionLife, s: RegionScene, t: float) -> void:
	match s.id:
		"vashtera": _vashtera(l, s, t)
		"karsen": _bells(l, s, t)
		"zavost": _zavost(l, s, t)
		"darev": _darev(l, s, t)
		"orvena": _orvena(l, s, t)
		"sela": _sela(l, s, t)
		"anera": _anera(l, s, t)
		"kelvet": _kelvet(l, s, t)
		"vetrenka": _vetrenka(l, s, t)
		"kostrel": _kostrel(l, s, t)


## What goes along the kerb, further from us than the traffic.
static func kerbside(l: RegionLife, s: RegionScene, t: float) -> void:
	if s.id == "kostrel" and s.trouble <= RegionScene.BARRICADE:
		_cart(l, s, t)


static func _pingpong(t: float, period: float) -> float:
	var k := fposmod(t / period, 2.0)
	return k if k < 1.0 else 2.0 - k


static func _vashtera(l: RegionLife, s: RegionScene, t: float) -> void:
	var cx := float(s.landmark_x)
	var g := float(s.ground)
	var k := _pingpong(t, 18.0)
	RegionExtras.figure(l, cx - 30.0 + k * 60.0, g + 1, Color(0.16, 0.18, 0.14), int(t * 3.0))
	l._blk(cx - 30.0 + k * 60.0 + 1, g - 13, 1, 3, Color(0.3, 0.3, 0.3))   # rifle
	if l.night > 0.4:
		var wx := cx + 4.0
		l._blk(wx, g - 73, 3, 9, Color(1.0, 0.80, 0.45))
		var pace := fposmod(t, 14.0)
		if pace < 4.0:
			l._blk(wx + lerpf(-1.0, 3.0, pace / 4.0), g - 70, 1, 6, INK)


static func _bells(l: RegionLife, s: RegionScene, t: float) -> void:
	var ringing := fposmod(l.hour, 1.0) < 0.1
	for b in s.buildings:
		if int(b["kind"]) != RegionScene.Build.CHURCH:
			continue
		var sx := float(b["x"]) + float(b["w"]) / 2.0 - 4.0
		var top := float(s.ground) - float(b["h"])
		var swing := roundf(sin(t * 5.0)) if ringing else 0.0
		l._blk(sx + 3 + swing, top - 23, 2, 2, RegionBake.GOLD.darkened(0.1))


static func _zavost(l: RegionLife, s: RegionScene, t: float) -> void:
	var gate := float(s.landmark_x) - 74.0
	var g := float(s.ground)
	for shift: float in [6.0, 14.0, 22.0]:
		var since := fposmod(l.hour - shift, 24.0)
		if since < 0.7 and s.works_running:
			for i in 10:
				var dir := -1.0 if i % 2 else 1.0
				var x := gate + dir * (since * 260.0 * (0.6 + s.roll(i, 500) * 0.4) - i * 2.0)
				RegionExtras.figure(l, x, g + 2 + (i % 3), RegionLife.COATS[i % RegionLife.COATS.size()], int(t * 5.0 + i))
	if s.works_running:
		for i in 3:
			var wx := float(s.landmark_x) - 66.0 + 7.0 * floorf(s.roll(i, 501) * 14.0)
			if sin(t * 17.0 + i * 5.0) > 0.6 and sin(t * 0.9 + i) > 0.2:
				l._blk(wx, g - 30, 4, 6, Color(0.75, 0.85, 1.0))


static func _darev(l: RegionLife, s: RegionScene, t: float) -> void:
	var cx := float(s.landmark_x)
	var top := float(s.searchlight_at.y)
	var g := float(s.ground)
	var drift := roundf(sin(t * 0.13) * 5.0)
	l._blk(cx - 2 + drift, top - 10, 2, 4, INK)
	var drag := fposmod(t, 6.5) < 1.0
	RegionExtras.ember(l, cx + 1 + drift, top - (9.0 if drag else 8.0), 1.0 if drag else 0.35)
	if l.night > 0.5:
		var head := Vector2(s.searchlight_at) + Vector2(3, -26)
		var angle := PI * 0.5 + sin(t * 0.35) * 1.0
		var dir := Vector2(cos(angle), -absf(sin(angle)))
		for k in 36:
			var p := head + dir * (k * 2.0)
			var w := 1.0 + k * 0.18
			l.canvas.draw_rect(Rect2(l.origin + (p - Vector2(w, w) * 0.5).round() * l.px, Vector2(w, w).round() * l.px), Color(1.0, 0.95, 0.7, 0.16 * (1.0 - k / 36.0)), true)
		var fox := fposmod(t + 20.0, 60.0)
		if fox < 16.0:
			var fx := lerpf(-10.0, s.cols + 10.0, fox / 16.0)
			var hop := 1.0 if fposmod(t * 6.0, 2.0) < 1.0 else 0.0
			l._blk(fx, g - 3 - hop, 4, 2, Color(0.70, 0.36, 0.12))
			l._blk(fx + 4, g - 4 - hop, 2, 2, Color(0.70, 0.36, 0.12))
			l._blk(fx - 3, g - 3, 3, 1, Color(0.80, 0.50, 0.25))


static func _orvena(l: RegionLife, s: RegionScene, t: float) -> void:
	var cx := float(s.landmark_x)
	var g := float(s.ground)
	if l.night > 0.4:
		var x := cx - 88.0 + _pingpong(t, 34.0) * 112.0
		RegionExtras.figure(l, x, g - 1, Color(0.16, 0.18, 0.14), int(t * 2.0))
		l._blk(x + 3, g - 7, 1, 2, Color(1.0, 0.8, 0.4))
		l.canvas.draw_rect(Rect2(l.origin + Vector2(x + 1, g - 9).round() * l.px, Vector2(5, 5) * l.px), Color(1.0, 0.8, 0.4, 0.15), true)
		return
	var porter := cx - 28.0 + _pingpong(t, 16.0) * 34.0
	RegionExtras.figure(l, porter, g - 1, Color(0.30, 0.34, 0.24), int(t * 4.0))
	if fposmod(t, 32.0) < 16.0:
		l._blk(porter - 1, g - 12, 4, 3, Color(0.50, 0.46, 0.38))   # a sack on the shoulder
	var boy := cx - 62.0
	RegionExtras.figure(l, boy, g - 1, Color(0.50, 0.30, 0.20), 0)
	var kite := Vector2(cx - 40.0 + sin(t * 0.5) * 10.0, s.horizon * 0.45 + sin(t * 0.8) * 4.0)
	var anchor := Vector2(boy + 1.0, g - 9.0)
	for k in 16:
		l._blk(lerpf(kite.x, anchor.x, k / 16.0), lerpf(kite.y + 3, anchor.y, k / 16.0) + sin(k * 0.6) * 1.5, 1, 1, Color(0.8, 0.8, 0.8, 0.5))
	l._blk(kite.x, kite.y - 1, 1, 1, Color(0.85, 0.25, 0.20))
	l._blk(kite.x - 1, kite.y, 3, 1, Color(0.85, 0.25, 0.20))
	l._blk(kite.x, kite.y + 1, 1, 2, Color(0.95, 0.75, 0.25))


static func _sela(l: RegionLife, s: RegionScene, t: float) -> void:
	var y := float(s.horizon + 10)
	if l.night < 0.5 and s.season() != "winter":
		var x := fposmod(t * 3.0 + s.roll(510) * s.cols, s.cols + 30.0) - 15.0
		l._behind(s, x, y - 3, 6, 3, Color(0.70, 0.22, 0.14))
		l._behind(s, x + 4, y - 6, 2, 3, Color(0.70, 0.22, 0.14))
		l._behind(s, x, y, 3, 2, INK)
		l._behind(s, x + 5, y, 2, 1, INK)
		var clear := s.front_top.is_empty() or s.front_top[clampi(int(x), 0, s.cols - 1)] > y
		for i in 4 if clear else 0:
			var age := fposmod(t * 0.6 + i / 4.0, 1.0)
			l.canvas.draw_circle(l.origin + Vector2(x - 2 - age * 12.0, y - age * 3.0) * l.px, (1.0 + age * 2.0) * l.px, Color(0.6, 0.5, 0.35, 0.25 * (1.0 - age)))
	# The scarecrow, in the nearest gap between the houses that shows him whole.
	var foot := float(s.horizon + 22)
	var sx := _clearing(s, "scarecrow", s.landmark_x - 110, foot, 4)
	l._behind(s, sx, foot - 9, 1, 9, Color(0.30, 0.22, 0.14))
	l._behind(s, sx - 3, foot - 7, 7, 1, Color(0.30, 0.22, 0.14))
	l._behind(s, sx - 1, foot - 11, 3, 2, Color(0.75, 0.62, 0.30))   # straw hat
	l._behind(s, sx - 1, foot - 6, 3, 3, Color(0.35, 0.30, 0.45))
	var crow := fposmod(t, 26.0)
	if crow < 6.0:
		var k := crow / 6.0
		l._blk(lerpf(sx - 40.0, sx + 3.0, k), lerpf(foot - 30.0, foot - 8.0, k), 2, 1, INK)
	elif crow < 18.0:
		l._blk(sx + 3, foot - 8, 2, 1, INK)
		l._blk(sx + (4.0 if sin(t * 3.0) > 0.0 else 3.0), foot - 9, 1, 1, INK)


## The nearest place to column `near` where the street's roofs leave row `foot` in
## view `wide` columns either side. Looked for once a picture.
static func _clearing(s: RegionScene, what: String, near: int, foot: float, wide: int) -> float:
	if not s.found.has(what):
		var best := near
		for step in 160:
			var at := near + (step / 2) * 4 * (1 if step % 2 else -1)
			if s.front_top.is_empty() or range(at - wide, at + wide + 1).all(func(col: int) -> bool: return col >= 0 and col < s.cols and s.front_top[col] > foot):
				best = at
				break
		s.found[what] = float(best)
	return s.found[what]


static func _anera(l: RegionLife, s: RegionScene, t: float) -> void:
	var cx := float(s.landmark_x)
	var g := float(s.ground)
	var hz := float(s.horizon)
	if l.night > 0.5:
		# A monk walking the length of his monastery's wall on the pavement, a lantern at his side.
		var x := cx - 54.0 + _pingpong(t, 40.0) * 100.0
		RegionExtras.figure(l, x, g + 3, Color(0.13, 0.10, 0.08), int(t * 2.0))
		l._blk(x + 3, g - 3, 1, 2, Color(1.0, 0.8, 0.4))
		l.canvas.draw_rect(Rect2(l.origin + Vector2(x + 1, g - 5).round() * l.px, Vector2(5, 5) * l.px), Color(1.0, 0.8, 0.4, 0.15), true)
		# The herders' fire at the forest edge, a thread of smoke above it.
		var y := hz + 16.0
		var fx := _clearing(s, "fire", s.landmark_x - 96, y, 12)   # clear of the big acacia
		var flick := roundf(0.5 + 0.5 * sin(t * 9.0))
		for row in range(-4, 5):                                                    # on the grass about it, a flat round pool
			var wide := roundf(12.0 * sqrt(1.0 - row * row / 20.0))
			l._behind(s, fx - wide, y + row, wide * 2.0 + 1.0, 1, Color(1.0, 0.55, 0.18, 0.13))
			if absi(row) < 3:
				l._behind(s, fx - wide + 6.0, y + row, wide * 2.0 - 11.0, 1, Color(1.0, 0.55, 0.18, 0.16))
		l._behind(s, fx - 3, y, 7, 1, Color(0.16, 0.10, 0.08))                      # logs
		l._behind(s, fx - 1, y - 2, 3, 2, Color(1.0, 0.45, 0.12))
		l._behind(s, fx, y - 3 - flick, 1, 2 + flick, Color(1.0, 0.72, 0.30))
		for side: float in [-1.0, 1.0]:                                             # two of them, wrapped up
			l._behind(s, fx + side * 7.0 - 1.0, y - 3, 3, 4, Color(0.24, 0.17, 0.15))
			l._behind(s, fx + side * 7.0 - (0.0 if side < 0.0 else 1.0), y - 5, 2, 2, Color(0.72, 0.46, 0.30))
		for i in 5:
			var age := fposmod(t * 0.2 + i / 5.0, 1.0)
			l.canvas.draw_circle(l.origin + Vector2(fx + 1.0 + sin(age * 6.0 + i) * 2.0, y - 6.0 - age * 22.0) * l.px, (1.0 + age * 2.5) * l.px, Color(0.5, 0.5, 0.52, 0.22 * (1.0 - age)))
	else:
		# Cattle grazing the far savanna behind the roofs, heads down now and then.
		for i in 6:
			var cow := fposmod(s.roll(i, 530) * s.cols + t * 0.6 * (1.0 + float(i % 3) * 0.2), s.cols + 20.0) - 10.0
			var cy := hz + 8.0 + float(i % 3) * 2.0
			var dip := 2.0 if sin(t * 0.7 + i * 2.4) > 0.5 else 0.0
			var tone := Color(0.52, 0.42, 0.30) if i % 2 == 0 else Color(0.20, 0.17, 0.14)
			l._behind(s, cow, cy - 4, 5, 2, tone)
			l._behind(s, cow + 5, cy - 4 + dip, 2, 2, tone.darkened(0.2))
			l._behind(s, cow + 1, cy - 2, 1, 2, tone.darkened(0.35))
			l._behind(s, cow + 4, cy - 2, 1, 2, tone.darkened(0.35))


static func _kelvet(l: RegionLife, s: RegionScene, t: float) -> void:
	for i in s.crane_tips.size():
		var tip := s.crane_tips[i]
		var step := int(t * 4.0) + i * 7
		if MORSE[step % MORSE.length()] == "1":
			l._blk(tip.x, tip.y, 2, 1, Color(1.0, 0.25, 0.2))
			if l.night > 0.4:
				l.canvas.draw_rect(Rect2(l.origin + Vector2(tip.x - 1, tip.y - 1) * l.px, Vector2(4, 3) * l.px), Color(1.0, 0.25, 0.2, 0.2), true)


static func _vetrenka(l: RegionLife, s: RegionScene, t: float) -> void:
	if s.abandoned:                              # the lamp is out and its keeper gone
		return
	var cx := float(s.landmark_x)
	var g := float(s.ground)
	var lamp := Vector2(cx, g - 102)
	if l.night > 0.4:
		var side := cos(t * 0.6)
		for k in 40:
			var p := lamp + Vector2(side * k * 4.0, -k * 0.15)
			var w := 1.0 + k * 0.4
			l.canvas.draw_rect(Rect2(l.origin + (p - Vector2(2, w * 0.5)).round() * l.px, Vector2(4, maxf(1.0, roundf(w))) * l.px), Color(1.0, 0.95, 0.8, 0.12 * absf(side) * (1.0 - k / 40.0)), true)
		if s.water_top >= 0:
			var sig := fposmod(t, 20.0)
			var bx := s.cols * 0.66
			var by := s.water_top + (s.h - s.water_top) * 0.75
			l._blk(bx, by, 13, 1, Color(0.21, 0.22, 0.27))         # a skiff without lights, two men low in it
			l._blk(bx + 1, by + 1, 11, 1, Color(0.09, 0.09, 0.12))
			l._blk(bx + 2, by + 2, 8, 1, Color(0.06, 0.06, 0.08))
			for man: float in [3.0, 8.0]:
				l._blk(bx + man, by - 2, 2, 2, Color(0.10, 0.10, 0.13))
				l._blk(bx + man, by - 3, 1, 1, Color(0.30, 0.24, 0.20))
			if sig < 1.5 and fposmod(sig, 0.5) < 0.2:
				l._blk(bx + 5, by - 2, 1, 1, Color(1.0, 0.95, 0.7))
	var walk := sin(t * 0.4)
	if walk > -0.6:
		l._blk(cx + walk * 9.0, g - (100 if s.day != null else 115), 2, 4, INK)


static func _cart(l: RegionLife, s: RegionScene, t: float) -> void:
	var y := float(s.road_top - 2)
	var x := fposmod(t * 6.0 + s.roll(520) * s.cols, s.cols + 60.0) - 30.0
	var autumn := s.season() == "autumn"
	l._blk(x + 16, y - 5, 7, 4, Color(0.40, 0.28, 0.20))      # the horse
	l._blk(x + 22, y - 7, 2, 3, Color(0.40, 0.28, 0.20))
	var trot := int(t * 4.0) % 2
	l._blk(x + 16 + trot, y - 1, 1, 3, Color(0.30, 0.20, 0.14))
	l._blk(x + 21 - trot, y - 1, 1, 3, Color(0.30, 0.20, 0.14))
	l._blk(x, y - 4, 14, 4, Color(0.36, 0.24, 0.14))
	l._blk(x + 2, y, 3, 3, INK)
	l._blk(x + 9, y, 3, 3, INK)
	if autumn:
		for gx in range(0, 14, 2):
			l._blk(x + gx, y - 6 - (gx % 4) * 0.5, 2, 2, Color(0.36, 0.12, 0.26))
	else:
		for bx in [x + 1.0, x + 7.0]:
			l._blk(bx, y - 8, 5, 4, Color(0.42, 0.26, 0.14))
	RegionExtras.figure(l, x + 4, y - 4, Color(0.30, 0.34, 0.22))


static func _kostrel(l: RegionLife, s: RegionScene, t: float) -> void:
	var roll := fposmod(t, 30.0)
	if roll < 6.0:
		var door := float(s.landmark_x + 84 - 16)
		var bx := door - roll * 5.0
		l._blk(bx, s.ground - 5, 4, 5, Color(0.36, 0.22, 0.12))
		l._blk(bx, s.ground - 3 + (int(roll * 6.0) % 2), 4, 1, RegionBake.IRON)
