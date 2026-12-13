class_name MonthlyTouches
extends RefCounted

## What the month did to the player's own figures, measured: a capture before
## and after, and one TOUCHES-candidate item per figure that moved. A change
## to a relation links back to the world line that last named that country
## (`campaign_meta["world_ids"]`), so a world story that reaches the player
## arrives as its own item without the story itself climbing a tier.


static func capture(state: GameState) -> Dictionary:
	var econ := state.country.economy
	var regions := {}
	for id in state.regions:
		regions[id] = float(state.regions[id].pressure)
	var factions := {}
	var polling := 0.0
	for f in state.country.factions:
		factions[f.id] = {"name": f.name, "loyalty": f.loyalty}
		if state.player != null and f.id == state.player.faction_id:
			polling = f.support
	var relations := {}
	for id in state.country.relations:
		relations[id] = float((state.country.relations[id] as Country.BilateralRelation).score)
	return {
		"pc": state.player.political_capital if state.player != null else 0.0,
		"treasury": econ.budget.balance() if econ.budget != null else 0.0,
		"approval": state.player.approval if state.player != null else 0.0,
		"stability": state.stability_value,
		"polling": polling,
		"credibility": state.opposition.credibility if state.opposition != null else 0.0,
		"regions": regions, "factions": factions, "relations": relations,
	}


static func diff(before: Dictionary, after: Dictionary, state: GameState) -> Array:
	var out: Array = []
	for figure in ["pc", "treasury", "approval", "stability", "polling", "credibility"]:
		var change := float(after.get(figure, 0.0)) - float(before.get(figure, 0.0))
		if not is_zero_approx(change):
			out.append(_item("t:%s" % figure, _title(figure), {figure: change}, {}, ""))
	var regions_before: Dictionary = before.get("regions", {})
	for id in after.get("regions", {}):
		var change := float(after["regions"][id]) - float(regions_before.get(id, after["regions"][id]))
		if not is_zero_approx(change):
			out.append(_item("t:region:%s" % id, "Pressure in %s" % _region_name(state, String(id)),
				{"region": change}, {"region_id": String(id)}, ""))
	var factions_before: Dictionary = before.get("factions", {})
	for id in after.get("factions", {}):
		var now: Dictionary = after["factions"][id]
		var was: Dictionary = factions_before.get(id, now)
		var change := float(now["loyalty"]) - float(was["loyalty"])
		if not is_zero_approx(change):
			out.append(_item("t:faction:%s" % id, "%s loyalty" % String(now["name"]), {"faction": change},
				{"desk": "legislation"}, ""))
	var relations_before: Dictionary = before.get("relations", {})
	var world_ids: Dictionary = state.campaign_meta.get("world_ids", {})
	for id in after.get("relations", {}):
		var change := float(after["relations"][id]) - float(relations_before.get(id, after["relations"][id]))
		if not is_zero_approx(change):
			var other := state.world_country(String(id))
			out.append(_item("t:relation:%s" % id, "Relations with %s" % (other.name if other != null else String(id)),
				{"relation": change}, {"desk": "diplomacy"}, String(world_ids.get(id, ""))))
	# A commitment whose standing changed this month (S2-7): opens on the Record desk.
	if state.trail != null:
		for id in state.campaign_meta.get("trail_changed", []):
			for r: Dictionary in state.trail.records:
				if int(r.id) == int(id):
					var item := _item("t:trail:%d" % int(id), String(r.title), {}, {"desk": "records", "trail_id": int(id)}, "")
					item["source"] = "trail"
					item["status_label"] = TrailText.status_label(String(r.status))
					out.append(item)
	return out


static func _item(id: String, title: String, effects: Dictionary, route: Dictionary, link: String) -> Dictionary:
	return {"id": id, "source": "touch", "title": title, "detail": "", "decision": false, "vote": false,
		"due_days": -1, "overdue": false, "effects": effects, "route": route, "link": link}


static func _title(figure: String) -> String:
	return {"pc": "Political capital", "treasury": "The treasury balance",
		"approval": "Public approval", "stability": "Government stability", "polling": "Your party's polling",
		"credibility": "Your credibility"}.get(figure, figure.capitalize())


static func _region_name(state: GameState, id: String) -> String:
	var profiles: Dictionary = ContentRepository.load_all().get("catalogs", {}).get("regions_and_programs", {}).get("region_profiles", {})
	return String(profiles.get(id, {}).get("name", id.capitalize()))
