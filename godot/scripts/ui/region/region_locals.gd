class_name RegionLocals
extends RefCounted

## What only one region has, drawn per frame, keyed by region id (an unknown
## id simply has none of these and keeps the shared life of `RegionExtras`):
##
##   vashtera  a guard pacing the Assembly steps; one drum window lit all
##             night with a minister pacing behind it
##   karsen    the conductor waving from the viaduct train (`RegionLife`);
##             church bells swinging in their belfries on the hour
##   zavost    the shift change pouring out of the works gate at 6, 14, 22;
##             a welder's arc flashing in the shed windows
##   darev     the sentry's cigarette in the tower cabin; the searchlight
##             sweep; a fox trotting along the border fence at night
##   orvena    a torch-bearing sentry walking the citadel wall; a kite by day
##   sela      a tractor crossing the far field; a crow landing on a scarecrow
##   anera     a monk climbing to the monastery with a lantern; goats by day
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
		var head := Vector2(s.searchlight_at) + Vector2(3, -16)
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
	var wall := float(s.ground - 68 - 24)
	if l.night > 0.4:
		var x := cx - 60.0 + _pingpong(t, 30.0) * 120.0
		l._blk(x, wall - 6, 2, 6, INK)
		var flame := 0.5 + 0.5 * sin(t * 11.0)
		l._blk(x + 2, wall - 8 - roundf(flame), 1, 2, Color(1.0, 0.6 + flame * 0.3, 0.2))
	else:
		var kite := Vector2(cx + 110.0 + sin(t * 0.5) * 8.0, s.horizon * 0.45 + sin(t * 0.8) * 4.0)
		var anchor := Vector2(cx + 80.0, float(s.ground - 34))
		for k in 16:
			l._blk(lerpf(kite.x, anchor.x, k / 16.0), lerpf(kite.y + 3, anchor.y, k / 16.0) + sin(k * 0.6) * 1.5, 1, 1, Color(0.8, 0.8, 0.8, 0.5))
		l._blk(kite.x, kite.y - 1, 1, 1, Color(0.85, 0.25, 0.20))
		l._blk(kite.x - 1, kite.y, 3, 1, Color(0.85, 0.25, 0.20))
		l._blk(kite.x, kite.y + 1, 1, 2, Color(0.95, 0.75, 0.25))


static func _sela(l: RegionLife, s: RegionScene, t: float) -> void:
	var y := float(s.horizon + 10)
	if l.night < 0.5:
		var x := fposmod(t * 3.0 + s.roll(510) * s.cols, s.cols + 30.0) - 15.0
		l._blk(x, y - 3, 6, 3, Color(0.70, 0.22, 0.14))
		l._blk(x + 4, y - 6, 2, 3, Color(0.70, 0.22, 0.14))
		l._blk(x, y, 3, 2, INK)
		l._blk(x + 5, y, 2, 1, INK)
		for i in 4:
			var age := fposmod(t * 0.6 + i / 4.0, 1.0)
			l.canvas.draw_circle(l.origin + Vector2(x - 2 - age * 12.0, y - age * 3.0) * l.px, (1.0 + age * 2.0) * l.px, Color(0.6, 0.5, 0.35, 0.25 * (1.0 - age)))
	var sx := float(s.landmark_x) - 110.0
	var foot := float(s.horizon + 22)
	l._blk(sx, foot - 9, 1, 9, Color(0.30, 0.22, 0.14))
	l._blk(sx - 3, foot - 7, 7, 1, Color(0.30, 0.22, 0.14))
	l._blk(sx - 1, foot - 11, 3, 2, Color(0.75, 0.62, 0.30))   # straw hat
	l._blk(sx - 1, foot - 6, 3, 3, Color(0.35, 0.30, 0.45))
	var crow := fposmod(t, 26.0)
	if crow < 6.0:
		var k := crow / 6.0
		l._blk(lerpf(sx - 40.0, sx + 3.0, k), lerpf(foot - 30.0, foot - 8.0, k), 2, 1, INK)
	elif crow < 18.0:
		l._blk(sx + 3, foot - 8, 2, 1, INK)
		l._blk(sx + (4.0 if sin(t * 3.0) > 0.0 else 3.0), foot - 9, 1, 1, INK)


static func _anera(l: RegionLife, s: RegionScene, t: float) -> void:
	var cx := float(s.landmark_x)
	var g := float(s.ground)
	if l.night > 0.5:
		var k := fposmod(t / 50.0, 1.0)
		var p := Vector2(cx - 90.0, g - 2).lerp(Vector2(cx - 36.0, g - 44), k)
		l._blk(p.x, p.y - 6, 2, 6, Color(0.20, 0.14, 0.10))
		l._blk(p.x + 2, p.y - 3, 1, 1, Color(1.0, 0.8, 0.4))
		l.canvas.draw_rect(Rect2(l.origin + (p + Vector2(1, -4)).round() * l.px, Vector2(3, 3) * l.px), Color(1.0, 0.8, 0.4, 0.15), true)
	else:
		for i in 4:
			var gx := cx + 30.0 + i * 9.0 + sin(t * 0.15 + i) * 4.0
			var gy := g - 30.0 - i * 3.0
			l._blk(gx, gy, 3, 2, Color(0.82, 0.80, 0.74))
			l._blk(gx + (3.0 if i % 2 else -1.0), gy - 1 + (1.0 if sin(t * 2.0 + i) > 0.7 else 0.0), 1, 1, Color(0.82, 0.80, 0.74))


static func _kelvet(l: RegionLife, s: RegionScene, t: float) -> void:
	for i in s.crane_tips.size():
		var tip := s.crane_tips[i]
		var step := int(t * 4.0) + i * 7
		if MORSE[step % MORSE.length()] == "1":
			l._blk(tip.x, tip.y, 2, 1, Color(1.0, 0.25, 0.2))
			if l.night > 0.4:
				l.canvas.draw_rect(Rect2(l.origin + Vector2(tip.x - 1, tip.y - 1) * l.px, Vector2(4, 3) * l.px), Color(1.0, 0.25, 0.2, 0.2), true)


static func _vetrenka(l: RegionLife, s: RegionScene, t: float) -> void:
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
			var bx := s.cols * 0.82
			var by := s.water_top + (s.h - s.water_top) * 0.75
			l._blk(bx, by, 8, 2, Color(0.05, 0.05, 0.06))
			if sig < 1.5 and fposmod(sig, 0.5) < 0.2:
				l._blk(bx + 3, by - 2, 1, 1, Color(1.0, 0.95, 0.7))
	var walk := sin(t * 0.4)
	if walk > -0.6:
		l._blk(cx + walk * 9.0, g - 115, 2, 4, INK)


static func _kostrel(l: RegionLife, s: RegionScene, t: float) -> void:
	var y := float(s.road_top + 3)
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
	var roll := fposmod(t, 30.0)
	if roll < 6.0:
		var door := float(s.landmark_x + 84 - 16)
		var bx := door - roll * 5.0
		l._blk(bx, s.ground - 5, 4, 5, Color(0.36, 0.22, 0.12))
		l._blk(bx, s.ground - 3 + (int(roll * 6.0) % 2), 4, 1, RegionBake.IRON)
