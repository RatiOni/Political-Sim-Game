class_name RegionScene
extends RefCounted

## One region's picture as data: where everything stands (seeded from the
## region id, so a place keeps its streets all campaign) and how it is doing
## (read from the live figures, so the same town fills up, lights up, boards
## up or burns). `RegionBake` paints the still parts from this, `RegionLife`
## the moving ones. Coordinates are scene pixels.

## BACKCOUNTRY, CROSSING and SMALLHOLD are Anera, Karsen and Orvena: Ardenia
## is low forest and savanna country (DECISIONS 7b), so none of the twelve
## regions has mountains, a pass or foothills. `RegionLowland` paints them.
enum Land { BACKCOUNTRY, CROSSING, BASIN, INDUSTRY, FRONTIER, PLAIN, TRADE, SMALLHOLD, COAST, STEPPE }
## LOT is a plot the town has not built on yet: empty ground until a finished
## programme's building takes it (`RegionLegacy`).
enum Build { COTTAGE, TOWNHOUSE, SHOP, BLOCK, WAREHOUSE, CHURCH, BARN, CIVIC, PLANT, LOT }
## The same steps the map takes (`ArdeniaMap.PROTEST_PRESSURE`,
## `GrowthLayers.BARRICADE_TROUBLE`): a crowd with placards, then the road shut.
const PROTEST := 0.6
const BARRICADE := 0.7
## Development at which a place is neither run down nor done up, and how far
## either side of it the picture has to travel.
const KEPT := 0.60
const RUN_DOWN := 0.45
const DONE_UP := 0.25
## Back country and the lost coast: a main street of earth until it is developed.
const DIRT_ROADS := [Land.BACKCOUNTRY, Land.SMALLHOLD, Land.COAST]
const DIRT_BELOW := 0.45
## Unemployment at which the works stand idle, as the map's factories do.
const WORK_STOPS := ProgrammeSites.FACTORY_IDLE
## State reach under which the hall is shut: boarded up, no flag over it.
const HALL_OPEN := 0.4

## Terrain character per region, from `content/lore/ardenia_map_bible.md`.
const LAND_OF := {
	"anera": Land.BACKCOUNTRY, "karsen": Land.CROSSING, "vashtera": Land.BASIN,
	"zavost": Land.INDUSTRY, "darev": Land.FRONTIER, "sela": Land.PLAIN,
	"kelvet": Land.TRADE, "orvena": Land.SMALLHOLD, "vetrenka": Land.COAST, "kostrel": Land.STEPPE,
	"lower_kesla": Land.PLAIN, "mining_basin": Land.INDUSTRY,
}

var region: Dictionary
var id := ""
var land := Land.PLAIN
var rng := RandomNumberGenerator.new()

# Size and the horizontal bands of the picture, top to bottom.
var cols := 400
var h := 200
var horizon := 100   # where the sky meets the land
var ground := 140    # building line: the back of the pavement
var road_top := 146
var road_h := 22
var front := 172     # the near kerb; below it, water or verge

# Condition, 0..1.
var development := 0.5
var reach := 0.5
var pressure := 0.0
var unemployment := 0.1
var population := 0.5
var trouble := 0.0
## How much a troubled place dims its own daylight: smoke and haze over a
## town in revolt, a clear sky over a quiet one (read by the day grade).
var gloom := 0.0
## The state has left and the town is in revolt: the lighthouse lamp is out
## and its lantern scorched, the harbour mostly empty.
var abandoned := false
## Another authority runs the town (Vetrenka's Free Front), from the state's own hall.
var held := false
var works_running := true
var paved := true
## Upkeep, 0..1 each: how far the place has run down (flaking walls, holes in
## the road, dead lamps), and how far it has been done up (fresh paint, benches,
## flower tubs). Both read from development, so the street says which way it went.
var wear := 0.0
var polish := 0.0
## The road's own wear: a finished public-works programme leaves it remade.
var road_wear := 0.0
## What finished programmes left standing, first to last, one of a kind
## (`ProgrammeSites.BUILDING` names, so the map and the street show the same).
var legacies: Array[String] = []
## The building the running programme is putting up, and how far along it is.
var site := ""
var site_progress := 0.0
## Its left edge, -1 where the street has no plot for it.
var site_at := -1
## Lamp posts whose lamp is dead.
var dark_lamps: Array[int] = []
var programme := false
var program_id := ""
## The capital stands out: the largest skyline, towers, the busiest street.
var capital := false
## Set by the bake for a town painted in its own daylight (`RegionPaint`): the
## day picture, its open sky left clear. Null where the shader makes the day.
var day: Image
## Set by the bake: open sky per column, for the day grade.
var sky_mask: Image
var front_top := PackedInt32Array()   # per column, top of the street buildings
## Mid-ground high-rises: {x, w, h}. Their number grows with the city.
var towers: Array[Dictionary] = []

# Layout.
var buildings: Array[Dictionary] = []
var lamps: Array[int] = []
var chimneys: Array[Dictionary] = []
var lit_windows: Array[Vector2i] = []
var tv_windows: Array[Vector2i] = []
var stars: Array[Vector3] = []
var clouds: Array[Dictionary] = []
var people: Array[Dictionary] = []
var cars: Array[Dictionary] = []
var boats: Array[Dictionary] = []
var fires: Array[Dictionary] = []
## Columns of black smoke over the roofs: trouble somewhere in town, as the map
## shows it from `GrowthLayers.TROUBLE_FLOOR` up. Each is the roof it rises from.
var plumes: Array[Vector2i] = []
## The road is a belt of slots going round the frame: every vehicle has a slot of
## its own and a lane moves as one (`RegionExtras.lane_x`), so nothing drives
## through anything else. The slots the buses hold in the far lane.
var bus_slots: Array[int] = []
## Stretches of the street with a name painted on them: no lamp, shelter or
## bench is put in front.
var signs: Array[Vector2i] = []
## What the near edge of the picture puts over the road (railings, bollards,
## wagons, a hut's roof), from `ground` to `front`, cut out so that it can be laid
## back over the traffic: set by the bake, one for each pass.
var fore_day: Image
var fore_night: Image
var fore_tex: Array[ImageTexture] = []
## Land nearer than the far railway, a byte per pixel over the `FAR_ROWS` rows
## above the horizon: a train there is hidden by the trees and heaps before it.
const FAR_ROWS := 8
var near_land := PackedByteArray()
var beacons: Array[Vector2i] = []
var flag_at := Vector2i(-1, -1)
var crane_at := -1
var searchlight_at := Vector2i(-1, -1)
var mill_at := Vector2i(-1, -1)
var water_top := -1
## Karsen's river behind the town: the far bank's row, and the bridge deck's
## (-1 where there is no river). Both are set from the horizon in `setup`.
var river_top := -1
var deck := -1
## The tone of roof tiles: thatch and tin out in the back country, slate on
## the river, the red tile of the older towns everywhere else.
var roof := RegionBake.ROOF
## The newsreel subject: one strong landmark at the centre of the frame.
var landmark := ""
var landmark_x := 0
## Stretches of the street kept clear of houses so that open country comes down
## to it (Orvena only; empty elsewhere).
var open_ground: Array[Vector2i] = []
var clock_at := Vector2i(-1, -1)
## The game date and the parties, set by `RegionView` before `setup`.
var month := 10
var day_index := 0
var parties: Array = []
## Wall posters and graffiti baked into facades: {x, y, kind, party}.
var posters: Array[Dictionary] = []
## Lit windows a figure can stand in (cat, smoker, telescope roof): Vector2i.
var sills: Array[Vector2i] = []
var washing: Array[Dictionary] = []
var telescope := Vector2i(-1, -1)
var balconies: Array[Vector2i] = []
var crane_tips: Array[Vector2i] = []
var stops: Array[int] = []
## Rows of sky a smaller picture cuts off the top (the front page): the moon
## keeps below them.
var sky_from := 0
## A ship or a bridge has the river to itself: no ferry.
var river_taken := false
## Places the life layer has looked for once and keeps (`RegionLocals`).
var found: Dictionary = {}


## 0 new, 0.5 full: a 29.5-day lunar month on the game calendar.
func moon_phase() -> float:
	return fposmod(day_index / 29.5, 1.0)


## Trams run in the capital and the port, on paved streets.
func tram() -> bool:
	return land in [Land.BASIN, Land.TRADE] and paved


## winter, spring, summer, autumn.
static func season_of(m: int) -> String:
	if m in [12, 1, 2]:
		return "winter"
	if m in [3, 4, 5]:
		return "spring"
	if m in [6, 7, 8]:
		return "summer"
	return "autumn"


func season() -> String:
	return season_of(month)

const LANDMARK_OF := {
	Land.BASIN: "parliament", Land.INDUSTRY: "works", Land.COAST: "lighthouse",
	Land.FRONTIER: "watchtower", Land.PLAIN: "silos", Land.BACKCOUNTRY: "monastery",
	Land.CROSSING: "bridge", Land.TRADE: "clocktower", Land.SMALLHOLD: "coop",
	Land.STEPPE: "market",
}
## Roof tone per land; a land not listed keeps the red tile.
const ROOF_OF := {
	Land.BACKCOUNTRY: Color(0.27, 0.20, 0.09), Land.CROSSING: Color(0.17, 0.18, 0.22),
	Land.SMALLHOLD: Color(0.27, 0.20, 0.17),
}


const SLOT := 40.0
const PATROL_SLOT := 2
const STOPS_APART := 160.0


## How far the road runs before it comes round again, the unseen part included.
func road_loop() -> float:
	return STOPS_APART * ceilf((cols + 80.0) / STOPS_APART)


## Whether traffic runs in a lane: not through a barricade, not past the far
## lane's customs queue, not over the near lane's roadworks.
func lane_open(lane: int) -> bool:
	return trouble <= BARRICADE and program_id != ("customs_enforcement" if lane == 0 else "public_works")


func trams_run() -> bool:
	return tram() and lane_open(1)


## A region's trouble, 0..1: its own unrest or the insurgency, and the war.
static func trouble_of(region_data: Dictionary) -> float:
	return clampf(maxf(f(region_data, "pressure"), f(region_data, "insurgency")) + (0.25 if bool(region_data.get("civil_war", false)) else 0.0), 0.0, 1.0)


static func f(region_data: Dictionary, key: String, fallback: float = 0.0) -> float:
	return clampf(float(region_data.get(key, fallback)), 0.0, 1.0)


## A stable per-feature roll: the same window stays boarded as long as the
## figures that board it hold, instead of re-rolling every bake.
func roll(a: int, b: int = 0, c: int = 0) -> float:
	return float(hash([id, a, b, c]) % 10007) / 10007.0


func setup(region_data: Dictionary, width: int, height: int) -> void:
	region = region_data
	id = String(region.get("id", "region"))
	land = LAND_OF.get(id, Land.PLAIN)
	cols = width
	h = height
	horizon = int(h * 0.50)
	ground = int(h * 0.70)
	road_top = ground + maxi(5, int(h * 0.035))
	road_h = maxi(14, int(h * 0.12))
	front = road_top + road_h
	var painter := RegionBake.painter(null, self, false)
	if painter != null:
		painter.bands()
	development = f(region, "development", 0.5)
	reach = f(region, "state_reach", 0.5)
	pressure = f(region, "pressure")
	unemployment = f(region, "unemployment", 0.1)
	capital = id == "vashtera"
	# Size is relative to the nation: a region's share of the population,
	# scaled so today's capital sits near 0.9. Growth (or decline) shows.
	if region.has("population_share"):
		population = clampf(float(region["population_share"]) / 0.22 * 0.9, 0.15, 1.3)
	else:
		population = clampf(float(region.get("population", 1000.0)) / 3000.0, 0.15, 1.0)
	trouble = trouble_of(region)
	gloom = smoothstep(0.4, 0.9, trouble) * 0.7
	abandoned = trouble > 0.72 and reach < 0.25
	held = String(region.get("control", "")) == "separatist"
	works_running = unemployment < WORK_STOPS
	wear = clampf((KEPT - development) / RUN_DOWN, 0.0, 1.0)
	polish = clampf((development - KEPT) / DONE_UP, 0.0, 1.0)
	paved = development >= 0.55 if painter == null else (development >= DIRT_BELOW or not land in DIRT_ROADS)
	for entry in region.get("programmes_done", []):
		var left := String(ProgrammeSites.BUILDING.get(String((entry as Dictionary).get("program_id", "")) if entry is Dictionary else "", ""))
		if left != "" and not legacies.has(left):
			legacies.append(left)
	road_wear = 0.0 if legacies.has("works") else wear
	programme = region.get("active_program") != null
	if programme and region["active_program"] is Dictionary:
		var running := region["active_program"] as Dictionary
		program_id = String(running.get("program_id", ""))
		site = String(ProgrammeSites.BUILDING.get(program_id, ""))
		if legacies.has(site):
			site = ""
		site_progress = clampf(float(running.get("months_active", 0)) / maxf(1.0, float(running.get("duration", 12))), 0.0, 1.0)
	water_top = front + 4 if land in [Land.COAST, Land.BASIN, Land.TRADE] else -1
	river_top = horizon - 10 if land == Land.CROSSING else -1
	deck = river_top + 8 if land == Land.CROSSING else -1
	roof = ROOF_OF.get(land, RegionBake.ROOF) as Color
	_layout()


func _layout() -> void:
	rng.seed = hash(id)
	_sky()
	_town()
	_street()
	_crowd()
	_traffic()
	if land == Land.COAST:
		# A harbour in revolt keeps one boat tied up, not three at work.
		for i in (1 if abandoned else 3):
			boats.append({"x": rng.randf_range(0.1, 0.9) * cols, "w": rng.randi_range(14, 26), "phase": rng.randf() * TAU})
	if trouble > GrowthLayers.TROUBLE_FLOOR:
		_smoulder(clampi(1 + int((trouble - GrowthLayers.TROUBLE_FLOOR) * 8.0), 1, 4))
	if trouble > 0.72:
		# The event at the heart of the frame: a great blaze, then smaller ones.
		fires.append({"x": landmark_x - 4, "size": 2.4})
		for i in 1 + int(trouble * 2.0):
			fires.append({"x": rng.randi_range(30, maxi(31, cols - 30)), "size": 0.6 + rng.randf() * 0.6})


## Something burning in `count` of the town's houses: never the hall, an empty
## plot or the landmark, whose tops are towers, cranes and chimneys.
func _smoulder(count: int) -> void:
	var houses := buildings.filter(func(b: Dictionary) -> bool: return not int(b["kind"]) in [Build.CIVIC, Build.LOT, Build.CHURCH, Build.PLANT])
	houses.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return roll(int(a["x"]), 764) < roll(int(b["x"]), 764))
	for b in houses.slice(0, count):
		plumes.append(Vector2i(int(b["x"]) + int(b["w"]) / 2, ground - int(b["h"]) - 5))


func _sky() -> void:
	var count := int(cols * 0.12 * (1.0 - trouble))
	for i in count:
		stars.append(Vector3(rng.randf() * cols, rng.randf() * horizon * 0.8, rng.randf() * TAU))
	for i in 4:
		clouds.append({"x": rng.randf() * cols, "y": 8.0 + rng.randf() * horizon * 0.4,
			"w": rng.randi_range(30, 70), "speed": 1.0 + rng.randf() * 2.0})


func _town() -> void:
	var painter := RegionBake.painter(null, self, false)
	if painter != null:
		painter.layout()
		for b in buildings:                          # a plot may come to carry a name: keep its front clear from the start
			if int(b["kind"]) == Build.LOT:
				signs.append(Vector2i(int(b["x"]) + 3, int(b["x"]) + 29))
		if programme and program_id in ["industrial_recovery", ""]:
			crane_at = 12
		for b in buildings:                          # the works go up on a plot of their own where there is one
			if int(b["kind"]) == Build.LOT and String(b.get("use", "")) == "site":
				site_at = int(b["x"])
				crane_at = -1                        # with their own crane (`RegionLegacy._site`)
		return
	var built := clampf(development * 0.65 + population * 0.35, 0.0, 1.0)
	# A civic hall in the middle where the state reaches; works on the right
	# in industrial country or anywhere rich enough.
	landmark = LANDMARK_OF.get(land, "")
	landmark_x = int(cols * 0.5)
	# The civic hall stands aside so the landmark owns the centre of frame.
	var civic_x := int(cols * 0.26) - 22
	var civic_done := reach <= 0.4
	var civic_end := 0
	var plant_x := cols + 1000
	if land == Land.INDUSTRY or development > 0.7:
		plant_x = cols - 96
	# Landmarks that would vanish behind a row of houses keep the street clear.
	var clear: int = {"market": 112, "watchtower": 22, "monastery": 62, "coop": 76}.get(landmark, 0)
	if land == Land.SMALLHOLD:
		open_ground = RegionLowland.clearings(cols, landmark_x, clear)
	var x := 4
	while x < cols - 20:
		if clear > 0 and x + 40 > landmark_x - clear and x < landmark_x + clear:
			x = landmark_x + clear
			continue
		var gap := _open_over(x, 1)
		if gap >= 0:
			x = open_ground[gap].y
			continue
		if not civic_done and x + 26 > civic_x:
			var cx := maxi(x, civic_x)
			gap = _open_over(cx, 44)
			if gap >= 0:
				x = open_ground[gap].y
				continue
			_add(cx, 44, Build.CIVIC, 3)
			flag_at = Vector2i(cx + 22, ground - 52 - 18)
			x = cx + 47
			civic_done = true
			civic_end = cx + 44
			continue
		# A narrow panel can push the hall into the works' slot: the hall stays.
		if x + 30 > plant_x and civic_end <= plant_x:
			_add(plant_x, 88, Build.PLANT, 1)
			# The works take their end of the street; the grove stands behind them.
			open_ground.assign(open_ground.filter(func(z: Vector2i) -> bool: return z.y <= plant_x or z.x >= plant_x + 88))
			for s in 3:
				chimneys.append({"x": plant_x + 14 + s * 24, "y": ground - 40 - 30, "kind": "stack"})
				beacons.append(Vector2i(plant_x + 16 + s * 24, ground - 40 - 31))
			break
		var kind := _pick(built)
		# A village of smallholdings has room for one church, not a row of them.
		if kind == Build.CHURCH and land == Land.SMALLHOLD \
				and buildings.any(func(b: Dictionary) -> bool: return b["kind"] == Build.CHURCH):
			kind = Build.COTTAGE
		var w := 0
		var storeys := 1
		match kind:
			Build.COTTAGE: w = rng.randi_range(16, 22)
			Build.TOWNHOUSE:
				w = rng.randi_range(18, 26)
				storeys = 2 + (1 if rng.randf() < development else 0)
			Build.SHOP:
				w = rng.randi_range(22, 30)
				storeys = 2
			Build.BLOCK:
				w = rng.randi_range(26, 38)
				storeys = 4 + int(rng.randf() * 3.5 * development)
			Build.WAREHOUSE: w = rng.randi_range(34, 50)
			Build.CHURCH:
				w = rng.randi_range(24, 30)
				storeys = 2
			Build.BARN: w = rng.randi_range(24, 32)
		gap = _open_over(x, w)
		if gap >= 0:
			x = open_ground[gap].y
			continue
		_add(x, w, kind, storeys)
		if kind in [Build.COTTAGE, Build.TOWNHOUSE] and rng.randf() < 0.7:
			var b: Dictionary = buildings[-1]
			chimneys.append({"x": x + w - 6, "y": ground - int(b["h"]) - int(w * 0.45) + 1, "kind": "house"})
		x += w + (rng.randi_range(10, 24) if rng.randf() < 0.2 else rng.randi_range(1, 4))
	if programme and program_id in ["industrial_recovery", ""]:
		crane_at = 12
	_towers()
	match land:
		Land.FRONTIER: searchlight_at = Vector2i(landmark_x - 3, ground - 48)
		Land.PLAIN: mill_at = Vector2i(landmark_x + 70, horizon + 8)
	if landmark == "works":
		for k in 3:
			chimneys.append({"x": landmark_x - 40 + k * 22 + 4, "y": ground - 114, "kind": "stack"})
			beacons.append(Vector2i(landmark_x - 40 + k * 22 + 3, ground - 112))


## Which stretch of open ground (if any) a building `w` wide standing at `x`
## would overlap: its index in `open_ground`, or -1.
func _open_over(x: int, w: int) -> int:
	for i in open_ground.size():
		if x + w > open_ground[i].x and x < open_ground[i].y:
			return i
	return -1


## Towers behind the street. A city earns them by size and modernisation;
## the capital always has a cluster around its centre.
func _towers() -> void:
	var count := int(population * development * 7.0) + (4 if capital else 0)
	var spread := cols * (0.42 if capital else 0.6)
	for i in count:
		var x := int(landmark_x + (rng.randf() - 0.5) * spread)
		if absi(x - landmark_x) < 34:
			x += 70 if x >= landmark_x else -70
		var tall := (40.0 + 60.0 * population * development) * (1.25 if capital else 1.0)
		towers.append({"x": x, "w": rng.randi_range(12, 22), "h": mini(int(tall * rng.randf_range(0.55, 1.0)), ground - 24),
			"crown": rng.randf() < 0.4})


func _add(x: int, w: int, kind: int, storeys: int) -> void:
	var height := 12 + storeys * 10 + rng.randi_range(-2, 5)
	match kind:
		Build.WAREHOUSE, Build.BARN: height = 20 + rng.randi_range(0, 6)
		Build.CIVIC: height = 52
		Build.PLANT: height = 40
	buildings.append({"x": x, "w": w, "h": height, "kind": kind, "storeys": storeys,
		"tint": rng.randi_range(0, 4), "flat": kind in [Build.BLOCK, Build.SHOP, Build.WAREHOUSE] or rng.randf() < 0.2})


func _pick(built: float) -> int:
	var r := rng.randf()
	match land:
		Land.INDUSTRY, Land.FRONTIER:
			if r < 0.32 * built: return Build.BLOCK
			if r < 0.5: return Build.WAREHOUSE
			if r < 0.72: return Build.TOWNHOUSE
			return Build.COTTAGE
		Land.PLAIN:
			if r < 0.28: return Build.BARN
			if r < 0.44 and built > 0.45: return Build.SHOP
			return Build.COTTAGE
		Land.TRADE:
			if r < 0.4: return Build.SHOP
			if r < 0.55: return Build.WAREHOUSE
			return Build.TOWNHOUSE
		Land.BASIN:
			if r < (0.4 + (0.25 if capital else 0.0)) * built: return Build.BLOCK
			if r < 0.62: return Build.TOWNHOUSE
			if r < 0.78: return Build.SHOP
			return Build.COTTAGE
		Land.BACKCOUNTRY, Land.SMALLHOLD:
			if r < 0.1: return Build.CHURCH
			if r < 0.32 and built > 0.55: return Build.TOWNHOUSE
			return Build.COTTAGE
		Land.CROSSING:
			# A river town keeps its depot and warehouses by the bridge.
			if r < 0.08: return Build.CHURCH
			if r < 0.26: return Build.WAREHOUSE
			if r < 0.46 and built > 0.45: return Build.TOWNHOUSE
			return Build.COTTAGE
	if r < 0.22: return Build.SHOP
	if r < 0.52: return Build.TOWNHOUSE
	return Build.COTTAGE


func _street() -> void:
	# By roll and not by `rng`: how many stars are out must not move the lamp posts.
	var x := 10 + int(roll(0, 762) * 11.0)
	var i := 0
	while x < cols - 6:
		for sign in signs:
			if x + 5 >= sign.x and x <= sign.y:
				x = sign.y + 2
		lamps.append(x)
		if roll(x, 761) < wear * 0.75 and not legacies.has("pylon"):
			dark_lamps.append(x)
		i += 1
		x += (78 if RegionBake.painter(null, self, false) != null else 42) + int(roll(i, 762) * 17.0) - 8


## People on the pavement: more where there is life, a crowd where there is
## anger. Walkers keep their own pace and direction; idlers stand and shift.
func _crowd() -> void:
	var count := int(4 + population * 14 + development * 8) + (10 if capital else 0)
	for i in count:
		var dir := 1.0 if rng.randf() < 0.5 else -1.0
		people.append({"x": rng.randf() * cols, "speed": dir * rng.randf_range(6.0, 11.0),
			"lane": rng.randi_range(0, 2), "coat": rng.randi_range(0, 5), "idle": rng.randf() < 0.2,
			"phase": rng.randf() * TAU,
			"period": rng.randf_range(7.0, 18.0) if rng.randf() < 0.45 else 0.0, "pause": rng.randf_range(1.5, 4.5),
			"dog": rng.randf() < 0.07})
	# People stopped to talk: pairs facing each other, fewer in a tense town.
	for i in int(1 + population * 3.0 * (1.0 - trouble)):
		var cx := rng.randf() * cols
		for side in [-1, 1]:
			people.append({"x": cx + side * 2.5, "speed": -side * 0.001, "lane": 1, "coat": rng.randi_range(0, 5),
				"idle": true, "chat": side, "phase": rng.randf() * TAU})
	if trouble > PROTEST:
		var centre := cols * (0.3 + rng.randf() * 0.4)
		for i in int(8 + trouble * 22):
			people.append({"x": centre + rng.randf_range(-40, 40), "speed": 0.0, "lane": rng.randi_range(0, 2),
				"coat": rng.randi_range(0, 5), "idle": true, "protest": true,
				"placard": rng.randf() < 0.35, "phase": rng.randf() * TAU})


func _traffic() -> void:
	var count := 1 + int((1.0 - unemployment) * development * 5.0 * maxf(population, 0.5)) + (3 if capital else 0)
	var blocks := int(road_loop() / STOPS_APART)
	var free: Array = [range(blocks * 4) if lane_open(0) else [], range(blocks * 4) if lane_open(1) else []]
	# A bus to every so many stops: all of them pull in together, each at its own.
	var buses := mini(1 + int(population * development * 2.0), blocks) if paved and lane_open(0) else 0
	for i in buses:
		bus_slots.append(i * blocks / buses * 4)
		free[0].erase(bus_slots[i])
	if trams_run():                                # two cars long
		free[1].erase(0)
		free[1].erase(blocks * 4 - 1)
	if program_id == "security_stabilisation":     # the patrol's (`RegionProjects`)
		for lane in 2:
			free[lane].erase(PATROL_SLOT)
	for i in count:
		var lane := i % 2 if not (free[i % 2] as Array).is_empty() else 1 - i % 2
		var slots: Array = free[lane]
		if slots.is_empty():
			return
		var bus := development > 0.45 and rng.randf() < 0.18
		cars.append({"lane": lane, "slot": slots.pop_at(rng.randi_range(0, slots.size() - 1)),
			"tone": rng.randi_range(0, 4), "len": 30 if bus else rng.randi_range(14, 18), "bus": bus})
