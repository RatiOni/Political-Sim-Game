class_name RegionDecisions
extends RefCounted
## The two decisions that belong to the regions added in the twelve-region
## slice: which bank the crews hold when the lower Kesla floods, and what
## becomes of Haldovo's nearly worked-out pit. Each arrives as an ordinary
## situation about its region (EventsSim; its subject names the region, so the
## desk row selects it on the map). A choice:
## - moves the region's or a household group's targets for a stated number of
##   months (a strain row, read by RegionsSim and HouseholdsSim), so the
##   figures drift there and back instead of jumping;
## - books what it costs as a spending modifier, as a programme does;
## - writes a dated line for the region's dossier (`log_for`);
## - opens a commitment on the trail when it promises something that can
##   still fall short, judged at its horizon from what the game measured.
## Every number below is a first guess.

const EVENTS := ["kesla_spring_flood", "haldovo_pit_failing"]
const HANDLERS := ["kesla_freight_first", "kesla_villages_first", "kesla_resettle",
	"haldovo_winter", "haldovo_managed_closure", "haldovo_let_close"]
const CONDITIONS := ["kesla_spring_rising", "haldovo_seams_failing"]


## Whether taking this answer opens a promise on Records (letting a pit close promises nothing).
static func opens_record(handler_id: String) -> bool:
	return handler_id in HANDLERS and handler_id != "haldovo_let_close"

const KESLA := "lower_kesla"
const PORT := "kelvet"
const BASIN := "mining_basin"
const KESLA_TOWN := "Brodets"
const BASIN_TOWN := "Haldovo"
## Who does the emergency works (their delivery is how much of the chosen bank holds).
const WORKS_PORTFOLIO := "Interior"
const SPRING := [3, 4, 5]
const AUTUMN := [9, 10, 11]
## No pit question in a campaign's first months.
const PIT_EARLIEST_TURN := 6

## Flood. The unprotected side takes all of the damage; the protected side
## takes the share the works fail to deliver.
const FLOOD_MONTHS := 6
const FREIGHT_MONTHS := 4
const FREIGHT_JOBS := 0.03       # Lower Kesla's unemployment target while the line is cut
const PORT_JOBS := 0.006         # Kelvet's, from the cargo that does not reach Tavri
const FREIGHT_REACH := 0.03      # Lower Kesla's state reach, roads and rail under water
const VILLAGE_SERVICE := 0.12    # rural families' service access target
const VILLAGE_HARDSHIP := 0.08   # rural families' hardship target
const INSECURE_HARDSHIP := 0.05  # day labourers' hardship target
const RESETTLE_MONTHLY := 30.0   # M a month while families are paid to move
const RESETTLE_PAY_MONTHS := 6
const RESETTLE_MONTHS := 12      # how long the moved families feel it
const RESETTLE_SERVICE := 0.05
const RESETTLE_HARDSHIP := 0.05

## Pit. A winter of wages, or a closure with or without a scheme.
const WINTER_MONTHS := 6
const WINTER_MONTHLY := 25.0
const WINTER_WAGES := 0.03       # miners' hardship target while the wages are paid
const OBLIGATION_MONTHS := 24
const CLOSURE_MONTHLY := 20.0
const CLOSURE_JOBS := 0.05       # the Basin's unemployment target once the pit shuts
const RETRAIN_JOBS := 0.03       # what fully funded retraining takes back off it
const UNION_HARDSHIP := 0.05     # miners without retraining
const PENSION_GAP := 0.05        # pensioners when the fund carries early retirees unpaid
const PENSION_TOPUP := 0.02      # pensioners when the early pensions are paid in full
const TOWN_HARDSHIP := 0.03      # municipal staff: the town loses the pit's taxes, keeps its housing
## The budget lines that carry the closure scheme.
const PENSION_LINE := "pensions"
const RETRAIN_LINE := "industry_and_jobs"

const STRAIN_KEY := "region_strain"
const LOG_KEY := "region_decisions"
const PIT_KEY := "haldovo_pit"


# --- What the simulation reads -------------------------------------------

## Added to the region's unemployment target this month.
static func unemployment_shift(state: GameState, region_id: String) -> float:
	return household_shift(state, region_id, "", "unemployment")


## Added to a group's target ("service" or "hardship"); group "" is the region.
static func household_shift(state: GameState, region_id: String, group_id: String, field: String) -> float:
	var total := 0.0
	for row: Dictionary in state.campaign_meta.get(STRAIN_KEY, []):
		if String(row.region_id) == region_id and String(row.group_id) == group_id \
				and String(row.field) == field and int(row.until_turn) >= state.turn:
			total += float(row.amount)
	return total


## What the map can show of a decision today, {} when nothing is live:
## Lower Kesla {"flood": "villages_flooded" | "line_cut"} while that loss runs;
## the Mining Basin {"pit": "working" | "paid_winter" | "closed"} once the question has come.
static func map_state(state: GameState, region_id: String) -> Dictionary:
	if region_id == KESLA:
		if household_shift(state, KESLA, "rural_households", "service") <= -VILLAGE_SERVICE * 0.5:
			return {"flood": "villages_flooded"}
		if household_shift(state, KESLA, "", "unemployment") >= FREIGHT_JOBS * 0.5:
			return {"flood": "line_cut"}
	elif region_id == BASIN:
		var pit: Dictionary = state.campaign_meta.get(PIT_KEY, {})
		if String(pit.get("status", "")) == "closed":
			return {"pit": "closed"}
		if household_shift(state, BASIN, "urban_workers", "hardship") < 0.0:
			return {"pit": "paid_winter"}
		if int(pit.get("winters", 0)) > 0:
			return {"pit": "working"}
	return {}


## The region's decisions, oldest first: [{turn, text}].
static func log_for(state: GameState, region_id: String) -> Array:
	var out: Array = []
	for row: Dictionary in state.campaign_meta.get(LOG_KEY, []):
		if String(row.region_id) == region_id:
			out.append({"turn": int(row.turn), "text": String(row.text)})
	return out


# --- How the situations arrive ---------------------------------------------

static func condition_met(state: GameState, rule_id: String) -> bool:
	if state.country == null or state.country.id != "ardenia" or not state.player.in_government:
		return false
	match rule_id:
		"kesla_spring_rising":
			return _governed(state, KESLA) and state.month in SPRING
		"haldovo_seams_failing":
			var pit: Dictionary = state.campaign_meta.get(PIT_KEY, {})
			return _governed(state, BASIN) and state.month in AUTUMN and state.turn >= PIT_EARLIEST_TURN \
				and String(pit.get("status", "")) == "" and int(pit.get("winters", 0)) == 0
	return false


static func subject(state: GameState, event_id: String) -> Dictionary:
	var id := KESLA if event_id == "kesla_spring_flood" else BASIN
	if not _governed(state, id):
		return {}
	return {"region_id": id, "region": TrailText.region_name(id), "town": KESLA_TOWN if id == KESLA else BASIN_TOWN}


static func _governed(state: GameState, id: String) -> bool:
	var region: RegionState = state.regions.get(id)
	return region != null and region.control != "separatist"


# --- Choices -------------------------------------------------------------

static func run(state: GameState, handler_id: String, subject_row: Dictionary) -> String:
	var id := String(subject_row.get("region_id", ""))
	if not _governed(state, id):
		return ""
	# A pit already shut has no second closure and no winter left to pay for.
	if handler_id.begins_with("haldovo_") and String(state.campaign_meta.get(PIT_KEY, {}).get("status", "")) == "closed":
		return ""
	match handler_id:
		"kesla_freight_first", "kesla_villages_first", "kesla_resettle":
			return _flood(state, handler_id, id)
		"haldovo_winter":
			return _winter(state, id)
		"haldovo_managed_closure":
			return _closure(state, id, true)
		"haldovo_let_close":
			return _closure(state, id, false)
	return ""


## How much of the chosen bank the crews hold: the works ministry's delivery
## today, as a programme's delivery is read (RegionsSim).
static func works_quality(state: GameState) -> float:
	return RegionsSim._delivery_quality(state, WORKS_PORTFOLIO)


static func _flood(state: GameState, handler_id: String, id: String) -> String:
	var q := works_quality(state)
	var freight_first := handler_id == "kesla_freight_first"
	var freight_hit := 1.0 - q if freight_first else 1.0
	var village_hit := 1.0 if freight_first else 1.0 - q
	_strain(state, id, "", "unemployment", FREIGHT_JOBS * freight_hit, FREIGHT_MONTHS)
	_strain(state, PORT, "", "unemployment", PORT_JOBS * freight_hit, FREIGHT_MONTHS)
	var region: RegionState = state.regions[id]
	region.state_reach = clampf(region.state_reach - FREIGHT_REACH * freight_hit, 0.0, 1.0)
	_strain(state, id, "rural_households", "service", -VILLAGE_SERVICE * village_hit, FLOOD_MONTHS)
	_strain(state, id, "rural_households", "hardship", VILLAGE_HARDSHIP * village_hit, FLOOD_MONTHS)
	_strain(state, id, "insecure_households", "hardship", INSECURE_HARDSHIP * village_hit, FLOOD_MONTHS)
	var source := "kesla_flood:%d" % state.turn
	var months := FLOOD_MONTHS
	var paid := ""
	if handler_id == "kesla_resettle":
		months = RESETTLE_MONTHS
		_book(state, source, "Resettling the lowest farms (Lower Kesla)", RESETTLE_MONTHLY, RESETTLE_PAY_MONTHS)
		_strain(state, id, "rural_households", "service", RESETTLE_SERVICE * q, RESETTLE_MONTHS)
		_strain(state, id, "rural_households", "hardship", -RESETTLE_HARDSHIP * q, RESETTLE_MONTHS)
		_strain(state, id, "insecure_households", "hardship", -RESETTLE_HARDSHIP * q, RESETTLE_MONTHS)
		paid = " Moving the lowest farms up to the rises costs %.0f M." % (RESETTLE_MONTHLY * RESETTLE_PAY_MONTHS)
	var held := "the rail embankment into %s" % KESLA_TOWN if freight_first else "the village dykes"
	var lost := "the villages flood" if freight_first else "the line to Tavri is cut for %d months" % FREIGHT_MONTHS
	var line := "Spring flood: the crews hold %s (%.0f%% of it holds) and %s.%s" % [held, q * 100.0, lost, paid]
	_log(state, id, line)
	var title := "Freight embankment first at %s" % KESLA_TOWN if freight_first else (
		"Village dykes first in Lower Kesla" if handler_id == "kesla_villages_first" else "Village dykes and resettlement in Lower Kesla")
	var protected := "rural_households" if not freight_first else ""
	var who: Array = [{"kind": "region", "id": id}]
	who.append({"kind": "region", "id": PORT, "side": "gains" if freight_first else "loses"})
	who.append({"kind": "group", "id": "rural_households", "side": "loses" if freight_first else "gains"})
	var by_region := {id: q}
	if freight_first:
		by_region[PORT] = q
	var row := _open(state, source, title, line, months, who, preview_rows(state, handler_id, subject(state, "kesla_spring_flood")),
		RESETTLE_MONTHLY * RESETTLE_PAY_MONTHS if handler_id == "kesla_resettle" else 0.0)
	row["reading"] = {"turn": state.turn, "share": q, "by_region": by_region,
		"by_group": {} if protected == "" else {protected: q}, "months": 0}
	return line


static func _winter(state: GameState, id: String) -> String:
	var pit: Dictionary = state.campaign_meta.get(PIT_KEY, {})
	pit["winters"] = int(pit.get("winters", 0)) + 1
	state.campaign_meta[PIT_KEY] = pit
	var source := "haldovo_winter:%d" % state.turn
	_book(state, source, "Haldovo pit wages through the winter", WINTER_MONTHLY, WINTER_MONTHS)
	_strain(state, id, "urban_workers", "hardship", -WINTER_WAGES, WINTER_MONTHS)
	var line := "The %s pit gets money to work one more winter. That is %.0f M over %d months to keep the miners paid, and the question comes back next autumn." % [
		BASIN_TOWN, WINTER_MONTHLY * WINTER_MONTHS, WINTER_MONTHS]
	_log(state, id, line)
	var who: Array = [{"kind": "region", "id": id}, {"kind": "group", "id": "urban_workers", "side": "gains"}]
	var row := _open(state, source, "Wages at the %s pit through the winter" % BASIN_TOWN, line, WINTER_MONTHS, who,
		preview_rows(state, "haldovo_winter", subject(state, "haldovo_pit_failing")), WINTER_MONTHLY * WINTER_MONTHS)
	row["reading"] = {"turn": state.turn, "share": 0.0, "by_region": {id: 0.0}, "by_group": {"urban_workers": 0.0}, "months": 0}
	return line


static func _closure(state: GameState, id: String, scheme: bool) -> String:
	var pit: Dictionary = state.campaign_meta.get(PIT_KEY, {})
	pit["status"] = "closed"
	pit["closed_turn"] = state.turn
	state.campaign_meta[PIT_KEY] = pit
	var source := "haldovo_closure:%d" % state.turn
	var pensions := line_funding(state, PENSION_LINE) if scheme else 0.0
	var retraining := line_funding(state, RETRAIN_LINE) if scheme else 0.0
	_strain(state, id, "salaried_middle", "hardship", TOWN_HARDSHIP, OBLIGATION_MONTHS, source + ":town")
	_set_closure_strain(state, id, source, pensions, retraining)
	var line: String
	if scheme:
		_book(state, source, "Haldovo pit closure: early pensions and retraining", CLOSURE_MONTHLY, OBLIGATION_MONTHS)
		line = "A scheme closes the %s pit with early pensions and retraining for %d months, %.0f M in all. It only holds while the pensions and jobs lines stay funded." % [
			BASIN_TOWN, OBLIGATION_MONTHS, CLOSURE_MONTHLY * OBLIGATION_MONTHS]
		var who: Array = [{"kind": "region", "id": id}, {"kind": "group", "id": "pensioners", "side": "gains"},
			{"kind": "group", "id": "urban_workers", "side": "gains"}, {"kind": "group", "id": "salaried_middle", "side": "loses"}]
		var row := _open(state, source, "Early pensions and retraining for %s" % BASIN_TOWN, line, OBLIGATION_MONTHS, who,
			preview_rows(state, "haldovo_managed_closure", subject(state, "haldovo_pit_failing")), CLOSURE_MONTHLY * OBLIGATION_MONTHS)
		row["reading"] = {"turn": state.turn, "share": Trail.NO_READING, "by_region": {}, "by_group": {}, "months": 0,
			"pensions": 0.0, "retraining": 0.0}
	else:
		line = "The company is closing the %s pit with no scheme, and the cost falls on the miners, the pensioners and the town hall." % BASIN_TOWN
	_log(state, id, line)
	return line


## The closure's three strains that follow the scheme's funding; without a
## scheme both fundings are 0, which is the whole loss.
static func _set_closure_strain(state: GameState, id: String, source: String, pensions: float, retraining: float) -> void:
	var left := OBLIGATION_MONTHS
	for row: Dictionary in state.campaign_meta.get(STRAIN_KEY, []):
		if String(row.get("id", "")) == source + ":town":
			left = int(row.until_turn) - state.turn
	_strain(state, id, "", "unemployment", CLOSURE_JOBS - RETRAIN_JOBS * retraining, left, source + ":jobs")
	_strain(state, id, "urban_workers", "hardship", UNION_HARDSHIP * (1.0 - retraining), left, source + ":union")
	_strain(state, id, "pensioners", "hardship", PENSION_GAP * (1.0 - pensions) - PENSION_TOPUP * pensions, left, source + ":pensions")


## A line's money against what it drew at the opening at this size of
## economy (HouseholdsSim.line_ratio), capped at full: 1 is fully funded.
static func line_funding(state: GameState, line_id: String) -> float:
	return clampf(HouseholdsSim.line_ratio(state, line_id, HouseholdsSim._catalogs()), 0.0, 1.0)


# --- The trail's monthly reading ---------------------------------------------

## Trail._sync for the commitments opened here; anything else is left alone.
static func sync(state: GameState, row: Dictionary) -> void:
	var source := String(row.source_id)
	var claim: Dictionary = row.claim
	var reading: Dictionary = row.reading
	var horizon := int(claim.horizon_months)
	var months := mini(horizon, state.turn - int(claim.start_turn))
	var id := String(claim.get("region_id", ""))
	var region: RegionState = state.regions.get(id)
	if source.begins_with("haldovo_winter:"):
		var paid := int(reading.get("months", 0))
		if months > paid and region != null and region.control != "separatist":
			paid = months
		var share := float(paid) / float(maxi(1, horizon))
		row["reading"] = {"turn": state.turn, "share": share, "by_region": {id: share}, "by_group": {"urban_workers": share}, "months": paid}
	elif source.begins_with("haldovo_closure:"):
		var done := int(reading.get("months", 0))
		var pensions := float(reading.get("pensions", 0.0))
		var retraining := float(reading.get("retraining", 0.0))
		if months > done:
			var p := line_funding(state, PENSION_LINE)
			var r := line_funding(state, RETRAIN_LINE)
			pensions = (pensions * done + p * (months - done)) / months
			retraining = (retraining * done + r * (months - done)) / months
			done = months
			_set_closure_strain(state, id, source, p, r)
		var share := (pensions + retraining) / 2.0 if done > 0 else Trail.NO_READING
		row["reading"] = {"turn": state.turn, "share": share, "by_region": {id: share} if done > 0 else {},
			"by_group": {"pensioners": pensions, "urban_workers": retraining} if done > 0 else {},
			"months": done, "pensions": pensions, "retraining": retraining}
	elif source.begins_with("kesla_flood:"):
		reading["turn"] = state.turn
	else:
		return
	if months >= horizon and float(row.reading.share) >= 0.0:
		var share := float(row.reading.share)
		Trail.settle(state, row, Trail.verdict_for(share), _report(source, row.reading))


static func _report(source: String, reading: Dictionary) -> String:
	if source.begins_with("haldovo_closure:"):
		return "Pensions were paid at %s of the promise and retraining at %s." % [
			TrailText.share_text(float(reading.pensions)), TrailText.share_text(float(reading.retraining))]
	if source.begins_with("haldovo_winter:"):
		return "Wages were paid for %d of the %d months." % [int(reading.months), WINTER_MONTHS]
	return "The crews held %s of the bank they chose." % TrailText.share_text(float(reading.share))


# --- What each option will do, for its hover ------------------------------

static func preview_rows(state: GameState, handler_id: String, subject_row: Dictionary) -> Array:
	if subject_row.is_empty():
		return []
	var q := works_quality(state)
	match handler_id:
		"kesla_freight_first":
			return [
				{"text": "The Tavri line stays open, with %.0f%% of the embankment holding" % (q * 100.0), "tone": 1},
				{"text": "Rural families in Lower Kesla: services -%.0f, hardship +%.0f for %d months" % [VILLAGE_SERVICE * 100.0, VILLAGE_HARDSHIP * 100.0, FLOOD_MONTHS], "tone": -1}]
		"kesla_villages_first", "kesla_resettle":
			var out: Array = [
				{"text": "The villages are defended and %.0f%% of the dykes hold" % (q * 100.0), "tone": 1},
				{"text": "The line to Tavri is cut for %d months: unemployment +%.1f pts in Lower Kesla, +%.1f in Kelvet" % [FREIGHT_MONTHS, FREIGHT_JOBS * 100.0, PORT_JOBS * 100.0], "tone": -1}]
			if handler_id == "kesla_resettle":
				out.append({"text": "Costs %.0f M (%.0f M a month for %s)" % [RESETTLE_MONTHLY * RESETTLE_PAY_MONTHS, RESETTLE_MONTHLY, OptionPreview.months(RESETTLE_PAY_MONTHS)], "tone": -1})
				out.append({"text": "Moved families: services +%.0f, hardship -%.0f for %d months" % [RESETTLE_SERVICE * q * 100.0, RESETTLE_HARDSHIP * q * 100.0, RESETTLE_MONTHS], "tone": 1})
			return out
		"haldovo_winter":
			return [
				{"text": "Costs %.0f M (%.0f M a month for %s)" % [WINTER_MONTHLY * WINTER_MONTHS, WINTER_MONTHLY, OptionPreview.months(WINTER_MONTHS)], "tone": -1},
				{"text": "Miners keep their wages: hardship -%.0f for the winter" % (WINTER_WAGES * 100.0), "tone": 1},
				{"text": "The pit question comes back next autumn", "tone": 0}]
		"haldovo_managed_closure":
			var p := line_funding(state, PENSION_LINE)
			var r := line_funding(state, RETRAIN_LINE)
			return [
				{"text": "Costs %.0f M (%.0f M a month for %s)" % [CLOSURE_MONTHLY * OBLIGATION_MONTHS, CLOSURE_MONTHLY, OptionPreview.months(OBLIGATION_MONTHS)], "tone": -1},
				{"text": "Unemployment in the Basin +%.1f pts, less up to %.1f for retraining" % [CLOSURE_JOBS * 100.0, RETRAIN_JOBS * 100.0], "tone": -1},
				{"text": "Pensions and retraining are only paid as far as their lines are funded (today %.0f%% and %.0f%%)" % [p * 100.0, r * 100.0], "tone": 0},
				{"text": "Town hall staff: hardship +%.0f for %d months" % [TOWN_HARDSHIP * 100.0, OBLIGATION_MONTHS], "tone": -1}]
		"haldovo_let_close":
			return [
				{"text": "No cost. Unemployment in the Basin +%.1f pts for %d months" % [CLOSURE_JOBS * 100.0, OBLIGATION_MONTHS], "tone": -1},
				{"text": "Miners hardship +%.0f, pensioners +%.0f, town hall staff +%.0f" % [UNION_HARDSHIP * 100.0, PENSION_GAP * 100.0, TOWN_HARDSHIP * 100.0], "tone": -1}]
	return []


# --- Helpers ---------------------------------------------------------------

## A target shift for `months` closes from now. A row with an id replaces the
## one with the same id; expired rows are dropped as new ones arrive.
static func _strain(state: GameState, region_id: String, group_id: String, field: String, amount: float,
		months: int, id := "") -> void:
	var rows: Array = (state.campaign_meta.get(STRAIN_KEY, []) as Array).filter(func(r: Dictionary) -> bool:
		return int(r.until_turn) >= state.turn and (id == "" or String(r.get("id", "")) != id))
	if months > 0 and not is_zero_approx(amount):
		rows.append({"id": id, "region_id": region_id, "group_id": group_id, "field": field,
			"amount": amount, "until_turn": state.turn + months})
	state.campaign_meta[STRAIN_KEY] = rows


static func _book(state: GameState, source_id: String, label: String, monthly: float, months: int) -> void:
	var modifier := Modifier.new()
	modifier.id = "region_decision_%s" % source_id
	modifier.source = label
	modifier.source_id = source_id
	modifier.target = "budget_expenditure"
	modifier.magnitude = monthly * 12.0  # budget figures are annualised
	modifier.ramp_duration = 1
	modifier.hold_duration = months
	modifier.decay_duration = 0
	modifier.institutional = false
	state.modifiers.append(modifier)


static func _log(state: GameState, region_id: String, text: String) -> void:
	var rows: Array = state.campaign_meta.get(LOG_KEY, [])
	rows.append({"region_id": region_id, "turn": state.turn, "text": text})
	state.campaign_meta[LOG_KEY] = rows


static func _open(state: GameState, source: String, title: String, text: String, months: int, who: Array,
		preview: Array, money: float) -> Dictionary:
	var claim := {"text": text, "preview": preview, "start_turn": state.turn, "review_turn": state.turn + months,
		"horizon_months": months, "who": who, "up_to": -1.0, "region_id": String(who[0].id)}
	var row := Trail.open_record(state, "promise", source, title, claim, {"pc": 0.0, "money_m": money},
		{"portfolio": WORKS_PORTFOLIO})
	row["status"] = "delivering"
	return row
