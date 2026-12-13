class_name MapModes
extends RefCounted

## The map's lenses over regional data, drawn on the highlight layer. Each
## mode has its own five-step colour scale. A region wears its step as a band
## of that colour inside its own border, wider with every step, over a light
## tint of the land within, so the measure reads at a glance and the towns,
## roads and relief stay in view. Steps, not a blend, so a region reads as one
## value. Separatist ground is left to its own dark wash in every mode.

const MODES: Array[String] = ["pressure", "parties", "jobs", "reach", "hardship", "political", "physical"]
const TITLES := {"pressure": "Regional pressure", "parties": "Leading party", "jobs": "Unemployment",
	"reach": "State reach", "hardship": "Household hardship", "political": "Political map", "physical": "Physical map"}

const FILL_ALPHA := 0.7
## The painted world is saturated already, so its views fill a step bolder.
const WORLD_ALPHA := 0.6
## Parties: alpha from a narrow lead to a commanding one.
const PARTY_ALPHA := [0.35, 0.65]
const LEAD_FOR_FULL := 0.30

const PRESSURE_RAMP: Array[Color] = [Color("#e8c45c"), Color("#e09a3c"), Color("#d86e2c"), Color("#c84024"), Color("#b01c1c")]
const JOBS_RAMP: Array[Color] = [Color("#b4d2f4"), Color("#8ca4ec"), Color("#7a78dc"), Color("#6a4cc4"), Color("#4a2490")]
const REACH_RAMP: Array[Color] = [Color("#a8a8a8"), Color("#889e80"), Color("#5c9454"), Color("#3c7c38"), Color("#1e5c22")]
const HARDSHIP_RAMP: Array[Color] = [Color("#e4d09c"), Color("#c8aa6c"), Color("#a6844a"), Color("#80602e"), Color("#5c4214")]
const RELATIONS_RAMP: Array[Color] = [Color("#3c6cd8"), Color("#7c94c0"), Color("#9a9a9a"), Color("#84b47c"), Color("#3cac4c")]
const TREATY_GOLD := Color("#e8b830")
const SANCTION_VIOLET := Color("#9c3cd0")
const TENSION_RAMP := PRESSURE_RAMP

## Value range each ramp spans: [low end, high end].
const RANGES := {"pressure": [0.15, 0.85], "jobs": [0.04, 0.28], "reach": [0.35, 0.95], "hardship": [0.20, 0.80]}
const RAMPS := {"pressure": PRESSURE_RAMP, "jobs": JOBS_RAMP, "reach": REACH_RAMP, "hardship": HARDSHIP_RAMP}
const FIELDS := {"pressure": "pressure", "jobs": "unemployment", "reach": "state_reach", "hardship": "hardship"}

const SCALES := {
	"pressure": ["Regional pressure", "CALM", "CRISIS"],
	"parties": ["Leading party", "NARROW LEAD", "COMMANDING LEAD"],
	"jobs": ["Unemployment", "LOW", "HIGH UNEMPLOYMENT"],
	"reach": ["State reach", "WEAK", "FULL STATE REACH"],
	"hardship": ["Household hardship", "COMFORTABLE", "HARDSHIP"],
	"political": ["Political map", "", ""],
	"physical": ["Physical map", "", ""],
	"relations": ["Relations", "HOSTILE", "FRIENDLY"],
	"treaties": ["Treaties", "NO TREATY", "TREATY PARTNER"],
	"sanctions": ["Sanctions", "OPEN", "SANCTIONED"],
	"tension": ["Tension", "CALM", "CLASH"],
}
const PHYSICAL := "physical"
## Ardenia and its neighbours each in their own colour.
const POLITICAL := "political"
## The view a map opens on: the ground itself, before any lens.
const DEFAULT := PHYSICAL
## The world map's political view and the balance bar (spec section 6).
const SPHERE_COLOURS := {"concert": Color("#3c78d8"), "columbria": Color("#2aa596"),
	"krasova": Color("#c83a30"), "hanlin": Color("#e0b030"), "non_aligned": Color("#8c8c8c")}
const NONE := {"colour": Color(0, 0, 0, 0), "density": 0.0}


static func next(mode: String) -> String:
	return MODES[(MODES.find(mode) + 1) % MODES.size()]


static func title(mode: String) -> String:
	return String(TITLES.get(mode, ""))


## {title, low_label, high_label, stops} for the map header's scale strip.
static func scale(mode: String) -> Dictionary:
	var names: Array = SCALES.get(mode, ["", "", ""])
	var stops: Array[Color] = []
	match mode:
		"parties":
			var ink := UiPalette.TEXT
			for i in 5:
				stops.append(Color(ink, lerpf(PARTY_ALPHA[0], PARTY_ALPHA[1], i / 4.0)))
		"relations":
			stops = RELATIONS_RAMP
		"treaties":
			stops = [Color(TREATY_GOLD, 0.0), Color(TREATY_GOLD, 0.0), Color(TREATY_GOLD, 0.0), TREATY_GOLD, TREATY_GOLD]
		"sanctions":
			stops = [Color(SANCTION_VIOLET, 0.0), Color(SANCTION_VIOLET, 0.0), Color(SANCTION_VIOLET, 0.0), SANCTION_VIOLET, SANCTION_VIOLET]
		"tension":
			stops = TENSION_RAMP
		PHYSICAL, POLITICAL:
			pass
		_:
			stops = RAMPS.get(mode, PRESSURE_RAMP)
	return {"title": names[0], "low_label": names[1], "high_label": names[2], "stops": stops}


## The ramp stop for `t` in 0..1, as a flat fill.
static func step(ramp: Array[Color], t: float) -> Color:
	return Color(ramp[clampi(int(clampf(t, 0.0, 1.0) * ramp.size()), 0, ramp.size() - 1)], FILL_ALPHA)


## {colour, density} for one region in `mode`; density 0 means unmarked.
## "physical" is the ground alone and "political" colours
## whole countries: neither washes regions.
static func mark(mode: String, row: Dictionary, factions: Array) -> Dictionary:
	if plain(mode):
		return NONE
	if String(row.get("control", "")) == "separatist":
		return NONE
	if mode == "parties":
		return _party_mark(row, factions)
	if not RAMPS.has(mode):
		return NONE
	var bounds: Array = RANGES[mode]
	var value := float(row.get(FIELDS[mode], bounds[0]))
	var t := inverse_lerp(float(bounds[0]), float(bounds[1]), value)
	var ramp: Array[Color] = RAMPS[mode]
	return {"colour": step(ramp, t), "density": 1.0, "step": step_index(ramp, t)}


## Which ramp stop `t` falls in, 0 (low end) to ramp size - 1.
static func step_index(ramp: Array, t: float) -> int:
	return clampi(int(clampf(t, 0.0, 1.0) * ramp.size()), 0, ramp.size() - 1)


## A second channel beside the colour (V3, U5): the band a region wears inside
## its border is a tile wider with every step, none at the calm end, so the
## steps read in greyscale by width alone, without a legend. It replaces a
## hatch over the whole region that hid the map.
const BAND_TILES: Array[int] = [0, 1, 2, 3, 4]
## How much of a mark's own alpha the band carries, and the land within it.
const BAND_SHARE := 0.9
const FIELD_SHARE := 0.3


## Tiles of border band a marked region wears at `ramp_step`.
static func band_tiles(ramp_step: int) -> int:
	return BAND_TILES[clampi(ramp_step, 0, BAND_TILES.size() - 1)]


## The colour a region is marked in (alpha 0 = unmarked).
static func wash(mode: String, row: Dictionary, factions: Array) -> Color:
	var m := mark(mode, row, factions)
	return m["colour"] if float(m["density"]) > 0.0 else Color(0, 0, 0, 0)


static func _party_mark(row: Dictionary, factions: Array) -> Dictionary:
	var support: Dictionary = row.get("party_support", {})
	if support.is_empty():
		return NONE
	var shares := support.values()
	shares.sort()
	shares.reverse()
	var leader := ""
	for id in support:
		if float(support[id]) == float(shares[0]):
			leader = String(id)
	var lead := float(shares[0]) - (float(shares[1]) if shares.size() > 1 else 0.0)
	var hexes: Array = []
	var index := -1
	for i in factions.size():
		hexes.append(String(factions[i].get("color", "")))
		if String(factions[i].get("id", "")) == leader:
			index = i
	if index < 0:
		return NONE
	var colour: Color = UiPalette.party_colors(hexes)[index]
	colour.a = lerpf(PARTY_ALPHA[0], PARTY_ALPHA[1], clampf(lead / LEAD_FOR_FULL, 0.0, 1.0))
	return {"colour": colour, "density": 1.0, "step": step_index(BAND_TILES, lead / LEAD_FOR_FULL)}


## Modes that wash no region: the ground alone, or whole countries.
static func plain(mode: String) -> bool:
	return mode == PHYSICAL or mode == POLITICAL
