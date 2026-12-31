class_name Relevance
extends RefCounted

## How much an item concerns the player, in three tiers, first match wins:
## NEEDS YOU (a decision, a vote, a deadline within 60 days, an overdue
## obligation); TOUCHES YOU (it moves one of the player's own figures past
## that figure's threshold); WORLD (everything else). An item with nothing
## measurable is WORLD, so a misclassification can never raise a false alarm.
## A world item never climbs; its later effect on the player is a separate
## TOUCHES YOU item that links back to it (MonthlyTouches).

const NEEDS := "needs"
const TOUCHES := "touches"
const WORLD := "world"
const DEADLINE_DAYS := 60
const DAYS_PER_MONTH := 30
const NEEDS_ROWS := 4
const TOUCHES_ROWS := 5
## One named threshold per figure: smaller changes are not the player's news.
const THRESHOLDS := {"pc": 1.0, "treasury": 50.0, "approval": 0.005, "stability": 0.005,
	"region": 0.02, "faction": 0.02, "relation": 0.02, "polling": 0.005, "credibility": 0.01}
const GOVERNMENT_FIGURES := ["pc", "treasury", "approval", "stability", "region", "faction", "relation"]
const OPPOSITION_FIGURES := ["polling", "credibility", "faction"]
## Words for tags: `loyalty −3`.
const TAG_WORDS := {"pc": "PC", "treasury": "treasury", "approval": "approval", "stability": "stability",
	"region": "pressure", "faction": "loyalty", "relation": "relations", "polling": "polling", "credibility": "credibility"}


static func tier(item: Dictionary, ctx: Dictionary) -> String:
	if bool(item.get("decision", false)) or bool(item.get("vote", false)) or bool(item.get("overdue", false)):
		return NEEDS
	# A commitment that changed standing is always the player's own business.
	if String(item.get("source", "")) == "trail":
		return TOUCHES
	var due := int(item.get("due_days", -1))
	if due >= 0 and due <= DEADLINE_DAYS:
		return NEEDS
	var effects: Dictionary = item.get("effects", {})
	for figure in effects:
		if _owned(String(figure), item, ctx) and absf(float(effects[figure])) > float(THRESHOLDS.get(figure, INF)):
			return TOUCHES
	return WORLD


## Opposition owns its polling, credibility and blocs, and a treasury change
## only where it hits one of its pledges.
static func _owned(figure: String, item: Dictionary, ctx: Dictionary) -> bool:
	if bool(ctx.get("in_government", true)):
		return GOVERNMENT_FIGURES.has(figure)
	if figure == "treasury":
		return (ctx.get("pledge_portfolios", []) as Array).has(String(item.get("portfolio", "")))
	return OPPOSITION_FIGURES.has(figure)


## The largest change against its own threshold, as `loyalty −3`. Shares read
## in points of a hundred, as the desks show them; money and capital as they are.
static func tag(item: Dictionary) -> String:
	var effects: Dictionary = item.get("effects", {})
	var best := ""
	var weight := 0.0
	for figure in effects:
		var w := absf(float(effects[figure])) / float(THRESHOLDS.get(figure, 1.0))
		if w > weight:
			weight = w
			best = String(figure)
	if best == "":
		return ""
	var value := float(effects[best])
	var sign := "+" if value >= 0.0 else "−"
	var magnitude := absf(value) * (1.0 if best in ["pc", "treasury"] else 100.0)
	var number := ("%.0f" % magnitude if magnitude >= 10.0 else "%.1f" % magnitude).trim_suffix(".0")
	return "%s %s%s%s" % [TAG_WORDS.get(best, best), sign, number, " M" if best == "treasury" else ""]


static func _weight(item: Dictionary) -> float:
	var effects: Dictionary = item.get("effects", {})
	var w := 0.0
	for figure in effects:
		w = maxf(w, absf(float(effects[figure])) / float(THRESHOLDS.get(figure, 1.0)))
	return w


## The dashboard's three lists, from the engine's own outputs.
static func build(state: GameState) -> Dictionary:
	var ctx := {"in_government": state.player == null or state.player.in_government,
		"pledge_portfolios": _pledge_portfolios(state)}
	var needs: Array = []
	var touches: Array = []
	var world: Array = []
	var items: Array = []
	for row in Alerts.rows(state):
		var item := _from_alert(row)
		if String(row.get("event_id", "")) != "":
			item["effects_preview"] = EventsSim.lapse_rows(state, String(row["event_id"]), _target(state, String(row["event_id"])), _subject(state, String(row["event_id"])))
			item["lapse_cost"] = item["effects_preview"].map(func(x: Dictionary) -> String: return String(x["text"]))
			item["lapse_text"] = lapse_text(item["lapse_cost"])
		items.append(item)
	for touch in state.campaign_meta.get("touches", []):
		if touch is Dictionary:
			# A copy: the lists go into the snapshot, which must share nothing with the state.
			items.append((touch as Dictionary).duplicate(true))
	for line in world_lines(state):
		items.append({"id": world_id(String(line)), "source": "world", "title": line, "detail": "", "decision": false, "vote": false,
			"due_days": -1, "overdue": false, "effects": {}, "route": {}, "link": ""})
	for item in items:
		match tier(item, ctx):
			NEEDS:
				needs.append(item)
			TOUCHES:
				var tagged: Dictionary = item.duplicate()
				tagged["tag"] = String(item.get("status_label", "")) if String(item.get("source", "")) == "trail" else tag(item)
				touches.append(tagged)
			_:
				# A monthly touch too small to concern the player is nobody's news: it is
				# dropped, never shown in the world strip as a bare figure name.
				if String(item.get("source", "")) != "touch":
					world.append(item)
	needs.sort_custom(func(a, b) -> bool: return _due_key(a) < _due_key(b))
	touches.sort_custom(func(a, b) -> bool: return _weight(a) > _weight(b))
	return {"needs": needs.slice(0, NEEDS_ROWS), "needs_more": maxi(0, needs.size() - NEEDS_ROWS),
		"touches": touches.slice(0, TOUCHES_ROWS), "touches_all": touches, "world": world}


static func _due_key(item: Dictionary) -> int:
	var due := int(item.get("due_days", -1))
	return due if due >= 0 else 99999


static func _from_alert(row: Dictionary) -> Dictionary:
	var tag_name := String(row.get("tag", ""))
	var days := int(row.get("days_left", -1))
	var route := {}
	for key in ["event_id", "desk", "region_id"]:
		if String(row.get(key, "")) != "":
			route[key] = String(row[key])
	var is_situation := String(row.get("event_id", "")) != ""
	var out := {"id": "a:%s:%s" % [tag_name, String(row.get("title", ""))], "source": "alert",
		"title": String(row.get("title", "")), "detail": String(row.get("due_text", "")),
		"decision": is_situation, "vote": false,
		"due_days": days if days >= 0 and days < 90 * DAYS_PER_MONTH else -1,
		"overdue": tag_name == "Budget" and String(row.get("title", "")).begins_with("Emergency"),
		"effects": {}, "route": route, "link": "", "tag_name": tag_name}
	if is_situation:
		out["days_left"] = days
		out["portrait"] = row.get("portrait", {})
	return out


static func world_id(line: String) -> String:
	return "w:%d" % line.hash()


static func world_lines(state: GameState) -> Array:
	var page: Dictionary = state.front_page
	var out: Array = []
	for h in page.get("headlines", []):
		out.append(String(h))
	for b in page.get("briefs", []):
		out.append(String(b))
	out.append_array(Agenda.world_lines(state))
	return out


static func _pledge_portfolios(state: GameState) -> Array:
	var out: Array = []
	if state.opposition == null:
		return out
	var raw: Variant = ContentRepository.load_all().get("catalogs", {}).get("bills", [])
	var bills: Array = raw if raw is Array else (raw as Dictionary).get("bills", [])
	for pledge in state.opposition.pledges:
		for bill in bills:
			if bill is Dictionary and String(bill.get("id", "")) == String(pledge.get("bill_id", "")):
				out.append(String(bill.get("portfolio", "")))
	return out


static func _target(state: GameState, event_id: String) -> String:
	for s in state.pending_situations:
		if s.event_id == event_id:
			return s.target_country_id
	return ""


static func _subject(state: GameState, event_id: String) -> Dictionary:
	for s in state.pending_situations:
		if s.event_id == event_id:
			return s.subject
	return {}


## One dim line of at most 44 characters for the NEEDS YOU row; "" when lapsing costs nothing.
static func lapse_text(lines: Array) -> String:
	if lines.is_empty():
		return ""
	var whole := "Lapse: " + ", ".join(PackedStringArray(lines))
	if whole.length() <= 44:
		return whole
	# Drop whole items (W7), never cut a word; one over-long item is cut at a space.
	var shown: Array = []
	for line in lines:
		if ("Lapse: " + ", ".join(PackedStringArray(shown + [line]))).length() > 42:
			break
		shown.append(line)
	if shown.is_empty():
		var first := "Lapse: " + String(lines[0])
		var cut := first.substr(0, 42).rfind(" ")
		return first.substr(0, cut if cut > 6 else 42) + " …"
	return "Lapse: " + ", ".join(PackedStringArray(shown)) + " …"
