class_name MinisterTasks
extends RefCounted
## Ministers with a task (lesson L4). Each core minister may hold one standing
## task from its portfolio's list (catalogs/minister_tasks.json). While it runs
## it holds TASK_LOAD on the ministry and one bounded level, scaled by the
## minister's effective competence and the ministry's delivery; the level goes
## when the task stops. Government only: tasks end when the player leaves office.

const TASK_LOAD := 0.06
const SOURCE := "minister_task"
## The level each task holds at full strength (review revision 1). Signed: the
## direction the figure moves. Region and delivery levels shift a target the
## figure converges to; the event levels are the share of the weight removed.
const LEVELS := {
	"chase_arrears": 0.003,      # share of structural revenue
	"audit_ministry": 0.01,      # the target ministry's delivery
	"court_investors": 0.001,    # growth
	"jobs_drive": -0.006,        # the target region's unemployment
	"price_watch": -0.002,       # inflation
	"reach_region": 0.02,        # the target region's state reach
	"keep_order": -0.02,         # pressure in every region
	"interior_backlog": 0.01,    # Interior's delivery
	"anti_corruption": 0.5,      # corruption scandal weight removed
	"courts_backlog": 0.01,      # Justice's delivery
	"border_watch": 0.5,         # border incident weight removed
	"army_reform": 0.02,         # Defense capacity, once
	"vetrenka_line": -0.02,      # pressure in Vetrenka
	"trade_missions": 0.02,      # share added to every trade ceiling
}
## Tasks whose delivery level falls on their own ministry.
const OWN_DELIVERY := {"interior_backlog": "Interior", "courts_backlog": "Justice"}
const EVENT_TASKS := {"anti_corruption": ["cabinet_corruption_expose", "corruption_expose_media"],
	"border_watch": ["border_incident"]}
const VETRENKA := "vetrenka"
const ARMY_REFORM_MONTHS := 12
const CAPACITY_KEY := "ministry_capacity_bonus"
## Tend a relation: at most half a summit's step in all, reached over a year.
const TEND_SHARE := 0.5
const TEND_MONTHS := 12
## The Concert file adds at most this many qualifying months a calendar year
## (revision 2: below OrientationSim.QUALIFYING_SETBACK, never a milestone alone).
const CONCERT_EXTRA_PER_YEAR := 1
const CONCERT_YEAR_KEY := "concert_file_year"
## Catalogued but not built: no budget forecast band exists to narrow.
const NOT_BUILT := ["prepare_budget"]
const NO_LEVELS := {"jobs": 0.0, "reach": 0.0, "pressure": 0.0}


static func catalog() -> Array:
	return ContentRepository.load_all().get("catalogs", {}).get("minister_tasks", {}).get("minister_tasks", [])


static func entry(task_id: String) -> Dictionary:
	for e in catalog():
		if String(e.get("id", "")) == task_id and not NOT_BUILT.has(task_id):
			return e
	return {}


static func for_portfolio(portfolio: String) -> Array:
	var out: Array = []
	for e in catalog():
		if String(e.get("portfolio", "")) == portfolio and not NOT_BUILT.has(String(e.get("id", ""))):
			out.append(e)
	return out


## A line from minister_tasks.json (`refusals`, `labels`), or `fallback` while it is missing.
static func text(section: String, key: String, fallback: String) -> String:
	var table: Variant = ContentRepository.load_all().get("catalogs", {}).get("minister_tasks", {}).get(section, {})
	var line: Variant = (table as Dictionary).get(key, "") if table is Dictionary else ""
	return String(line) if String(line) != "" else fallback


static func tend_cap() -> float:
	return float(DiplomacyActions.FX["summit_relations"]) * TEND_SHARE


## How much of a task's level a minister delivers: competence times the ministry's delivery.
static func scale(state: GameState, minister: Minister) -> float:
	var ministry: MinistryState = state.ministries.get(minister.portfolio) as MinistryState
	return minister.effective_competence() * (1.0 if ministry == null else ministry.delivery)


static func _running(state: GameState) -> Array[Minister]:
	var out: Array[Minister] = []
	if state == null or state.player == null or not state.player.in_government:
		return out
	for m in state.ministers:
		if m != null and not m.task.is_empty():
			out.append(m)
	return out


## The scale of the running task `task_id` (with that target, when given), or 0.
static func strength(state: GameState, task_id: String, target := "") -> float:
	for m in _running(state):
		if String(m.task.get("id", "")) == task_id and (target == "" or String(m.task.get("target", "")) == target):
			return scale(state, m)
	return 0.0


# --- the action -------------------------------------------------------------

## Why `task_id` cannot be set for the minister at `portfolio`, or "".
static func reason(state: GameState, portfolio: String, task_id: String, target := "") -> String:
	var why := CabinetActions._action_reason(state, portfolio)
	if why != "":
		return why
	var minister := CabinetActions._minister_for(state, portfolio)
	if minister == null:
		return text("refusals", "no_minister", "No minister holds this post.")
	if task_id == "":
		return ""
	var row := entry(task_id)
	if row.is_empty() or String(row.get("portfolio", "")) != portfolio:
		return text("refusals", "unknown_task", "Unknown task.")
	if not _target_ok(state, String(row.get("target", "")), target):
		return text("refusals", "needs_target", "Choose a target for this task.")
	if not minister.task.is_empty():
		return "" # a change keeps the load the ministry already carries
	return MinistryGate.reason(state, portfolio, TASK_LOAD)


static func _target_ok(state: GameState, kind: String, target: String) -> bool:
	match kind:
		"":
			return target == ""
		"region":
			return state.regions.has(target)
		"ministry":
			return MinistriesSim.CORE_PORTFOLIOS.has(target)
		"country":
			return state.world_country(target) != null and state.country.relations.has(target)
	return false


## Sets (or with "" clears) the standing task of the minister at `portfolio`.
## The effect starts at the month's close; the load is held from now.
static func set_task(state: GameState, portfolio: String, task_id: String, target := "") -> Dictionary:
	var why := reason(state, portfolio, task_id, target)
	if why != "":
		return {"ok": false, "error": why}
	var minister := CabinetActions._minister_for(state, portfolio)
	if task_id == "":
		minister.task = {}
		return {"ok": true, "message": ""}
	if String(minister.task.get("id", "")) == task_id and String(minister.task.get("target", "")) == target:
		return {"ok": true, "message": String(entry(task_id)["line"])}
	var fresh := minister.task.is_empty()
	minister.task = {"id": task_id, "target": target, "since": state.turn}
	if fresh:
		MinistryGate.commit(state, portfolio, TASK_LOAD, 1)
	return {"ok": true, "message": String(entry(task_id)["line"])}


# --- the month --------------------------------------------------------------

## At the close, before the ministries are worked out: renews each task's load
## and rebuilds the levels it holds. Out of office every task ends.
static func monthly(state: GameState) -> void:
	if state == null or state.player == null:
		return
	_strip(state)
	if not state.player.in_government:
		for m in state.ministers:
			if m != null and not m.task.is_empty():
				m.task = {}
		return
	for m in _running(state):
		var id := String(m.task.get("id", ""))
		var s := scale(state, m)
		if id == "army_reform" and state.turn - int(m.task.get("since", state.turn)) >= ARMY_REFORM_MONTHS:
			_reform_army(state, m, s)
			continue
		MinistryGate.commit(state, m.portfolio, TASK_LOAD, 1)
		match id:
			"chase_arrears":
				_hold(state, m, "budget_revenue", float(LEVELS[id]) * state.country.economy.structural_revenue * s)
			"court_investors":
				_hold(state, m, "gdp_growth", float(LEVELS[id]) * s)
			"price_watch":
				_hold(state, m, "inflation", float(LEVELS[id]) * s)
			"tend_relation":
				_tend(state, m, s)


static func _strip(state: GameState) -> void:
	if state.modifiers.any(func(x: Modifier) -> bool: return x.source_id == SOURCE):
		state.modifiers = state.modifiers.filter(func(x: Modifier) -> bool: return x.source_id != SOURCE)


static func _hold(state: GameState, m: Minister, target: String, value: float) -> void:
	var mod := Modifier.new()
	mod.id = "%s_%s" % [SOURCE, m.portfolio.to_lower().replace(" ", "_")]
	mod.source = String(entry(String(m.task["id"])).get("name", ""))
	mod.target = target
	mod.magnitude = value
	mod.source_id = SOURCE
	mod.institutional = false
	state.modifiers.append(mod)


static func _tend(state: GameState, m: Minister, s: float) -> void:
	var gained := float(m.task.get("gained", 0.0))
	var step := minf(tend_cap() / float(TEND_MONTHS) * s, tend_cap() - gained)
	if step <= 0.0:
		return
	DiplomacySim.shift(state, String(m.task["target"]), step)
	m.task["gained"] = gained + step


## Army reform pays once, at ARMY_REFORM_MONTHS, and the task is done.
static func _reform_army(state: GameState, m: Minister, s: float) -> void:
	var table: Dictionary = state.campaign_meta.get(CAPACITY_KEY, {})
	table[m.portfolio] = maxf(float(table.get(m.portfolio, 0.0)), float(LEVELS["army_reform"]) * s)
	state.campaign_meta[CAPACITY_KEY] = table
	m.task = {}


# --- hooks read by the simulation (all exact no-ops with no task) ------------

## Region target shifts: {jobs, reach, pressure}.
static func region_levels(state: GameState, region_id: String) -> Dictionary:
	if _running(state).is_empty():
		return NO_LEVELS
	var pressure := float(LEVELS["keep_order"]) * strength(state, "keep_order")
	if region_id == VETRENKA:
		pressure += float(LEVELS["vetrenka_line"]) * strength(state, "vetrenka_line")
	return {"jobs": float(LEVELS["jobs_drive"]) * strength(state, "jobs_drive", region_id),
		"reach": float(LEVELS["reach_region"]) * strength(state, "reach_region", region_id),
		"pressure": pressure}


## Added to a ministry's delivery.
static func delivery_bonus(state: GameState, portfolio: String) -> float:
	if _running(state).is_empty():
		return 0.0
	var bonus := float(LEVELS["audit_ministry"]) * strength(state, "audit_ministry", portfolio)
	for id in OWN_DELIVERY:
		if OWN_DELIVERY[id] == portfolio:
			bonus += float(LEVELS[id]) * strength(state, id)
	return bonus


## A ministry's capacity is multiplied by 1 + this (army reform, once).
static func capacity_bonus(state: GameState, portfolio: String) -> float:
	return float(state.campaign_meta.get(CAPACITY_KEY, {}).get(portfolio, 0.0))


## An event's draw weight is multiplied by this.
static func event_factor(state: GameState, event_id: String) -> float:
	var factor := 1.0
	for id in EVENT_TASKS:
		if event_id in EVENT_TASKS[id]:
			factor *= 1.0 - float(LEVELS[id]) * strength(state, id)
	return factor


## Every trade ceiling is multiplied by this.
static func trade_factor(state: GameState) -> float:
	return 1.0 + float(LEVELS["trade_missions"]) * strength(state, "trade_missions")


## After a qualifying Concert month: the file adds one more, once a calendar year.
static func after_qualifying_month(state: GameState) -> void:
	if strength(state, "concert_file") <= 0.0 or int(state.campaign_meta.get(CONCERT_YEAR_KEY, -1)) == state.year:
		return
	state.foreign.western_qualifying_months = mini(OrientationActions.QUALIFYING_MONTHS_FOR_AGREEMENT,
		state.foreign.western_qualifying_months + CONCERT_EXTRA_PER_YEAR)
	state.campaign_meta[CONCERT_YEAR_KEY] = state.year


# --- read model ---------------------------------------------------------------

## The incumbent's task for the cabinet row, or null.
static func task_row(minister: Minister) -> Variant:
	if minister == null or minister.task.is_empty():
		return null
	var e := entry(String(minister.task.get("id", "")))
	return {"id": String(minister.task["id"]), "name": String(e.get("name", "")),
		"target": String(minister.task.get("target", "")), "effect_line": String(e.get("line", "")),
		"load": TASK_LOAD}


static func available(state: GameState, portfolio: String) -> Array:
	var out: Array = []
	for e in for_portfolio(portfolio):
		var id := String(e["id"])
		var kind := String(e.get("target", ""))
		# A targeted task is checked against its kind only; the target is picked later.
		var why := reason(state, portfolio, id, _any_target(state, kind))
		out.append({"id": id, "name": String(e.get("name", "")), "target_kind": kind,
			"line": String(e.get("line", "")), "load": TASK_LOAD, "eligible": why == "", "reason": why})
	return out


static func _any_target(state: GameState, kind: String) -> String:
	match kind:
		"region":
			return "" if state.regions.is_empty() else String(state.regions.keys()[0])
		"ministry":
			return MinistriesSim.CORE_PORTFOLIOS[0]
		"country":
			for id in state.country.relations:
				if state.world_country(String(id)) != null:
					return String(id)
	return ""
