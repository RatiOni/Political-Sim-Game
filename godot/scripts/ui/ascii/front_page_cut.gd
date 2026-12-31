class_name FrontPageCut
extends Control

## The front page's picture: a night vignette of one Ardenian town, drawn by
## the same engine as the region views (`RegionScene` lays it out,
## `RegionBake` paints the still, `RegionLife` keeps it moving), with the
## lead story's props painted on top (`FrontPageProps`). The press key picks
## the motif; the motif picks the town, its condition and the props.
##
## The scene is laid out ROWS tall at one scene pixel per screen pixel and
## the top CROP rows of empty sky are cut, so the street band fills the slot.

const MOTIFS := ["ELECTION", "WAR", "INSURGENCY", "CROWD", "SCANDAL", "CABINET", "WORLD", "ECONOMY", "QUIET"]
## News from another country. Every town here is Ardenian, so none of them fits:
## the front page shows the flags of the countries named instead.
const ABROAD := "ABROAD"
const SIZE := Vector2i(320, 160)
const ROWS := 180
const CROP := 20
## WAR keeps the lighthouse lamp in frame, at the cost of some water.
const CROP_OF := {"WAR": 10}
const FLASH := Color(1, 1, 1)
const FLASH_HALO := Color(1, 1, 1, 0.35)

const EXACT := {
	"election": "ELECTION", "vote_passed": "ELECTION", "vote_failed": "ELECTION",
	"government_bill": "ELECTION",
	"protest": "CROWD", "situation": "CROWD", "situation_lapsed": "CROWD",
	"situation_resolved": "CROWD", "wing_takeover": "CROWD",
	"scandal": "SCANDAL", "minister_restless": "SCANDAL",
	# Appointments and dismissals are cabinet news, not a scandal.
	"minister_appointed": "CABINET", "minister_dismissed": "CABINET",
	"vetrenka_talks": "WORLD", "vetrenka_settled": "WORLD", "vetrenka_normalised": "WORLD",
	"economy_move": "ECONOMY", "quiet": "QUIET",
	# `leader_ousted` is a home party's leader, so these are named one by one.
	"leader_coup": ABROAD, "leader_death": ABROAD, "leader_election": ABROAD,
	"leader_presidency": ABROAD, "leader_statement": ABROAD,
	"defense_pact": ABROAD, "sanctions_imposed": ABROAD, "sanctions_lifted": ABROAD,
	"summit": ABROAD, "treaty_broken": ABROAD,
}
const PREFIXES := [
	["civil_war_", "WAR"], ["vetrenka_", "WAR"],
	["vasca_", "INSURGENCY"], ["schemer_", "SCANDAL"], ["world_", ABROAD], ["power_", ABROAD],
]
## The town each motif is set in, as a synthetic region dictionary.
const TOWNS := {
	"ELECTION": {"id": "vashtera", "development": 0.7, "state_reach": 0.8, "pressure": 0.2, "population_share": 0.22},
	"WAR": {"id": "vetrenka", "development": 0.45, "state_reach": 0.3, "pressure": 0.7, "insurgency": 0.8,
		"civil_war": true, "unemployment": 0.2, "population_share": 0.08},
	"INSURGENCY": {"id": "anera", "development": 0.4, "state_reach": 0.45, "pressure": 0.3, "insurgency": 0.6,
		"population_share": 0.07},
	"CROWD": {"id": "zavost", "development": 0.5, "state_reach": 0.6, "pressure": 0.8, "unemployment": 0.16,
		"population_share": 0.14},
	"SCANDAL": {"id": "vashtera", "development": 0.6, "state_reach": 0.8, "pressure": 0.25, "population_share": 0.22},
	"CABINET": {"id": "vashtera", "development": 0.65, "state_reach": 0.8, "pressure": 0.15, "population_share": 0.22},
	"WORLD": {"id": "kelvet", "development": 0.7, "state_reach": 0.7, "pressure": 0.15, "population_share": 0.12},
	"ECONOMY": {"id": "zavost", "development": 0.55, "state_reach": 0.6, "pressure": 0.3, "population_share": 0.14},
	"QUIET": {"id": "sela", "development": 0.45, "state_reach": 0.6, "pressure": 0.05, "unemployment": 0.08,
		"population_share": 0.08},
}

var motif := "QUIET"
var trend := ""  # "up" | "down" | "" (the key decides)
var _key := ""
var _scene: RegionScene
var _picture: Image
var _tex: ImageTexture
var _flashes: Array[Vector2i] = []
var _life := RegionLife.new()
var _clock := 0.0
var _crop := CROP


static func motif_for(key: String) -> String:
	if EXACT.has(key):
		return EXACT[key]
	for p in PREFIXES:
		if key.begins_with(p[0]):
			return p[1]
	return "QUIET"


func _init() -> void:
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	set_story("quiet")


func _ready() -> void:
	set_process(not Overlay.reduced_motion(self))


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_clock += delta
		queue_redraw()


func set_story(key: String) -> void:
	_key = key
	motif = motif_for(key)
	if motif == ABROAD:
		_picture = null
		_tex = null
		queue_redraw()
		return
	var town: Dictionary = TOWNS[motif].duplicate()
	var rising := trend == "up" if trend != "" else (hash(key) & 1) == 0
	if motif == "ECONOMY":
		town["unemployment"] = 0.08 if rising else 0.25
	_scene = RegionScene.new()
	_scene.month = 10
	_scene.day_index = 10   # a waxing moon
	_crop = CROP_OF.get(motif, CROP)
	_scene.sky_from = _crop
	_scene.river_taken = motif == "WORLD"   # the ship alongside
	_scene.setup(town, SIZE.x, ROWS)
	var full := RegionBake.bake(_scene)
	if motif in ["WAR", "CROWD", "INSURGENCY"]:
		_scene.cars.clear()   # the road belongs to the tank, the march or the patrol
		_scene.bus_slots.clear()
	if motif == "WAR":        # nobody holds a placard on a front line
		_scene.people.assign(_scene.people.filter(func(p: Dictionary) -> bool: return not p.get("protest", false)))
	if motif == "SCANDAL":    # the broadcast van is parked in the lane by the kerb
		_scene.cars.assign(_scene.cars.filter(func(car: Dictionary) -> bool: return int(car["lane"]) != 0))
		_scene.bus_slots.clear()
	if motif == "CROWD":
		_scene.fires.clear()  # a march, not a riot
	var bare := full.duplicate() as Image
	_flashes = FrontPageProps.paint(motif, full, _scene, rising)
	if motif != "SCANDAL":   # the van stands at the far kerb: a tram passes in front of it
		RegionTown.stand_near(_scene, bare, full)
	_picture = full.get_region(Rect2i(0, _crop, SIZE.x, SIZE.y))
	_tex = ImageTexture.create_from_image(_picture)
	queue_redraw()


## The baked still as shown, without the moving life layer.
func picture() -> Image:
	return _picture


## Direction of the ECONOMY step chart. Safe before the tree; redraws a set story.
func set_trend(t: String) -> void:
	trend = t
	if _key != "":
		set_story(_key)


func _draw() -> void:
	if _tex == null:
		return
	draw_texture(_tex, Vector2.ZERO)
	_life.canvas = self
	_life.origin = Vector2(0, -_crop)
	_life.px = 1.0
	_life.night = 1.0
	_life.hour = 21.5
	_life.draw(_scene, _clock)
	# Camera flashes: each lens fires for about one frame now and then.
	for i in _flashes.size():
		if fposmod(_clock * 0.9 + i * 0.37, 1.7) < 0.035:
			var p := Vector2(_flashes[i]) + _life.origin
			draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 3)), FLASH_HALO)
			draw_rect(Rect2(p, Vector2.ONE), FLASH)
