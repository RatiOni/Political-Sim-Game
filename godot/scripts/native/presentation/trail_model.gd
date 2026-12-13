class_name TrailModel
extends RefCounted
## The commitment trail as the desks read it. Pure: builds from the ledger,
## changes nothing, draws no random numbers.



static func build(state: GameState) -> Dictionary:
	var open: Array = []
	var settled: Array = []
	for i in range(state.trail.records.size() - 1, -1, -1):
		var r: Dictionary = state.trail.records[i]
		(settled if int(r.settled_turn) >= 0 else open).append(_row(state, r))
	var changed: Array = []
	for id in state.campaign_meta.get("trail_changed", []):
		changed.append(int(id))
	return {"open": open, "settled": settled, "open_count": Trail.open_count(state), "limit": Trail.OPEN_LIMIT,
		"changed": changed, "in_government": state.player.in_government}


static func _row(state: GameState, r: Dictionary) -> Dictionary:
	var share := float(r.reading.get("share", Trail.NO_READING))
	var where := TrailText.where_rows(state, r)
	return {
		"id": int(r.id), "kind": String(r.kind), "title": String(r.title),
		"status": String(r.status), "status_label": TrailText.status_label(String(r.status)),
		"claim": TrailText.claim_line(r), "share": share, "share_text": TrailText.share_text(share),
		"review_turn": int(r.claim.review_turn), "review_text": TrailText.review_text(state, r),
		"opened_text": TrailText.month_year(state, int(r.opened_turn)),
		"who": _who(state, r), "where": where, "groups": [],
		"sentences": TrailText.sentences(state, r), "obstacles": TrailObstacles.for_row(state, r), "reactions": [],
		"hover": {"share": _share_hover(share, float(r.reading.get("ceiling", -1.0)), where), "claim": (r.claim.get("preview", []) as Array).duplicate(true)},
		"settled_turn": int(r.settled_turn),
		# A deal's partner demands (S2-9), for the desk to list; [] for other kinds.
		"demands": (r.claim.get("demands", []) as Array).duplicate(true),
	}


static func _who(state: GameState, r: Dictionary) -> Array:
	var out: Array = []
	for w in r.claim.get("who", []):
		var id := String(w.get("id", ""))
		var name := id
		match String(w.get("kind", "")):
			"party":
				for f in state.country.factions:
					if f.id == id:
						name = f.name
			"nation":
				name = "The whole country"
			"group":
				name = id.replace("_", " ").capitalize()
		out.append({"kind": String(w.get("kind", "")), "id": id, "name": name})
	return out


static func _share_hover(share: float, most: float, where: Array) -> Array:
	var rows: Array = [{"text": "Reaching the people it names: %s" % TrailText.share_text(share), "tone": 0}]
	if most >= 0.0:
		rows.append({"text": "The most this government can reach: %s." % TrailText.share_text(most), "tone": 0})
	rows.append({"text": "How strongly the law is working, times how far the state reaches in each region.", "tone": 0})
	rows.append({"text": "Kept at %.0f%%%s. Partly kept at %.0f%%. Below that, broken." % [Trail.KEPT_AT * 100.0, " of that" if most >= 0.0 else "", Trail.PARTLY_AT * 100.0], "tone": 0})
	for w in where:
		var of_reach := LawDelivery.of_ceiling(float(w.share), most) if most >= 0.0 else float(w.share)
		var tone := 1 if of_reach >= Trail.KEPT_AT else (0 if of_reach >= Trail.PARTLY_AT else -1)
		rows.append({"text": String(w.text), "tone": tone})
	return rows
