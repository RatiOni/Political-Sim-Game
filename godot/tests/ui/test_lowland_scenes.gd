extends SceneTree

## Anera, Karsen and Orvena are low country (DECISIONS 7b): Ardenia has no
## range, pass, crag or citadel. Anera is forest and savanna back country with
## a monastery on level ground, Karsen a river crossing with a long bridge,
## Orvena smallholdings around a co-operative yard. The other towns keep their
## own land, and the three keep nothing of the old relief.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const CONTROLS := ["sela", "kostrel", "vetrenka"]
const OLD_LANDMARKS := ["viaduct", "fortress"]


## Runs the life layer inside a real `_draw`, as `RegionView` and `FrontPageCut` do.
class Drawing extends Control:
	var life := RegionLife.new()
	var scene: RegionScene
	var clock := 3.0
	var night := 1.0
	var drawn := 0

	func _draw() -> void:
		life.canvas = self
		life.origin = Vector2.ZERO
		life.px = 1.0
		life.night = night
		life.hour = 21.5 if night > 0.5 else 12.0
		life.draw(scene, clock)
		drawn += 1


func _initialize() -> void:
	_run.call_deferred()


func _scene(id: String, pressure: float = 0.2, development: float = 0.45, width: int = 480) -> RegionScene:
	var s := RegionScene.new()
	s.month = 10
	s.setup({"id": id, "development": development, "state_reach": 0.6, "pressure": pressure, "unemployment": 0.1, "population_share": 0.1}, width, 180)
	return s


## No building of `s` stands in one of the openings it left in its street.
func _openings_clear(s: RegionScene) -> bool:
	return s.buildings.all(func(b: Dictionary) -> bool: return s.open_ground.all(func(z: Vector2i) -> bool: return b["x"] + b["w"] <= z.x or b["x"] >= z.y))


func _near(c: Color, want: Color) -> bool:
	return absf(c.r - want.r) < 0.012 and absf(c.g - want.g) < 0.012 and absf(c.b - want.b) < 0.012


## Pixels from row `y0` up to `y1` that `want` accepts.
func _count(img: Image, y0: int, y1: int, want: Callable) -> int:
	var n := 0
	for y in range(y0, y1):
		for x in img.get_width():
			if want.call(img.get_pixel(x, y)):
				n += 1
	return n


## Of every seventh column, how many hold `want` at row `y`.
func _row_matches(img: Image, s: RegionScene, y: int, want: Color) -> int:
	var n := 0
	for x in range(0, s.cols, 7):
		if _near(img.get_pixel(x, y), want):
			n += 1
	return n


func _draws(s: RegionScene, night: float) -> int:
	var d := Drawing.new()
	d.scene = s
	d.night = night
	d.size = Vector2(s.cols, s.h)
	root.add_child(d)
	await process_frame
	await process_frame
	var n := d.drawn
	d.queue_free()
	return n


func _run() -> void:
	var t = TestSupportScript.new()
	var anera := _scene("anera")
	var karsen := _scene("karsen")
	var orvena := _scene("orvena")
	var towns := {"anera": anera, "karsen": karsen, "orvena": orvena}

	# --- the land and the landmark each town stands on
	t.equal(anera.land, RegionScene.Land.BACKCOUNTRY, "Anera is forest and savanna back country")
	t.equal(karsen.land, RegionScene.Land.CROSSING, "Karsen is a river crossing")
	t.equal(orvena.land, RegionScene.Land.SMALLHOLD, "Orvena is smallholdings")
	t.equal([anera.landmark, karsen.landmark, orvena.landmark], ["monastery", "bridge", "coop"], "each stands under its own landmark")
	for id in CONTROLS:
		var c := _scene(id)
		t.equal([c.river_top, c.deck], [-1, -1], "%s has no river or bridge deck" % id)
	for old in OLD_LANDMARKS:
		t.truth(not RegionScene.LANDMARK_OF.values().has(old), "no town keeps the old %s" % old)
	t.truth(not RegionScene.LANDMARK_OF.values().has("monastery") or RegionScene.LANDMARK_OF[RegionScene.Land.BACKCOUNTRY] == "monastery", "the monastery is Anera's alone")
	t.equal([anera.river_top, orvena.river_top, anera.deck, orvena.deck], [-1, -1, -1, -1], "only Karsen has a river and a deck")
	t.equal([karsen.river_top, karsen.deck], [karsen.horizon - 10, karsen.horizon - 2], "Karsen's river starts above the horizon and its deck stands over the water")

	# --- what is painted, by day
	for id in towns:
		RegionBake.bake(towns[id])
	# Water behind the houses: more blue than red by a good step, and not leaf green.
	var wet := func(c: Color) -> bool: return c.b > c.r + 0.16 and c.b > c.g - 0.02
	var river := _count(karsen.day, karsen.horizon, karsen.ground - 8, wet)
	var parched := _count(anera.day, anera.horizon, anera.ground - 8, wet)
	t.truth(river > 3000, "Karsen's river shows behind the houses (%d)" % river)
	t.truth(parched < river / 6, "and the savanna is dry (%d)" % parched)
	var deck_tone := RegionKarsen.PIER.darkened(0.06)
	var across := int(ceil(karsen.cols / 7.0))
	t.truth(_row_matches(karsen.day, karsen, karsen.deck + 1, deck_tone) >= across * 8 / 10, "Karsen's deck runs the width of the frame")
	t.truth(_row_matches(anera.day, anera, karsen.deck + 1, deck_tone) < across / 10, "no other town has it")
	var lime := func(c: Color) -> bool: return _near(c, RegionAnera.LIME)
	var above := karsen.ground - 60
	t.truth(_count(anera.day, above - 14, above, lime) > 60, "Anera's whitewashed tower stands over the roofs")
	t.equal(_count(karsen.day, above - 14, above, lime), 0, "Karsen has no such tower")
	var tin := func(c: Color) -> bool: return _near(c, RegionOrvena.TIN)
	t.truth(_count(orvena.day, orvena.ground - 30, orvena.ground, tin) > 400, "Orvena's co-operative warehouse is corrugated tin")
	t.truth(_count(anera.day, anera.ground - 30, anera.ground, tin) < 20, "Anera has no such warehouse")
	# Orvena's fields have their own place: the street opens onto them (that the
	# houses stand clear of what is behind is test_lowland_contrast's business).
	t.truth(not orvena.open_ground.is_empty(), "Orvena's street opens onto its fields")
	t.truth(_openings_clear(orvena), "where no house stands")
	var narrow := _scene("orvena", 0.2, 0.45, 300)
	t.truth(narrow.open_ground.is_empty() and narrow.buildings.size() >= 3, "a narrow panel keeps its houses instead (%d)" % narrow.buildings.size())
	t.truth(orvena.buildings.filter(func(b: Dictionary) -> bool: return b["kind"] == RegionScene.Build.CHURCH).size() <= 1, "a village of smallholdings has one church at most")
	var piers := RegionKarsen.piers(karsen)
	t.equal(piers.size(), int(ceil((karsen.cols - piers[0]) / float(RegionKarsen.SPAN))), "a pier every span across the frame")
	t.truth(piers[0] >= 0 and piers[piers.size() - 1] < karsen.cols, "and every pier is in frame")

	# --- the bridge is open, or shut by trouble
	var calm := _scene("karsen", 0.1)
	var shut := _scene("karsen", 0.9)
	t.truth(shut.trouble > RegionLife.BRIDGE_SHUT and calm.trouble < RegionLife.BRIDGE_SHUT, "the two Karsens are one calm and one in trouble")
	t.equal(RegionLife.lorry_x(shut, 1.0), RegionLife.lorry_x(shut, 40.0), "a shut bridge keeps the lorry at its head")
	t.truth(RegionLife.lorry_x(calm, 1.0) != RegionLife.lorry_x(calm, 40.0), "an open one has it crossing")
	var span := karsen.cols + 120.0
	t.truth(RegionLife.lorry_x(calm, 1.0) >= -60.0 and RegionLife.lorry_x(calm, 1.0) <= span - 60.0, "and always within the loop it crosses")

	# --- the life layer draws without error by day, by night, and in revolt
	for id in towns:
		t.truth(await _draws(towns[id], 1.0) > 0, "%s moves by night" % id)
		t.truth(await _draws(towns[id], 0.0) > 0, "%s moves by day" % id)
	t.truth(await _draws(shut, 1.0) > 0, "Karsen moves with its bridge shut")
	quit(t.finish())
