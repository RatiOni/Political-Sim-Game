class_name TrailText
extends RefCounted
## Plain sentences from a commitment's own figures. Nothing is invented: every
## number printed here is read from the row. One short sentence per line.

const STATUS_LABELS := {"pending": "Waiting for the vote", "delivering": "Under way", "on_track": "On track",
	"lagging": "Behind", "kept": "Kept", "partly_kept": "Partly kept", "broken": "Broken", "abandoned": "Dropped"}
## Words that belong to the code, not the player.
const BANNED := ["ledger", "channel", "modifier", "authored", "payload", "delta", "snapshot", "claim", "record"]


static func status_label(status: String) -> String:
	return String(STATUS_LABELS.get(status, status.capitalize()))


static func share_text(share: float) -> String:
	return "Not yet" if share < 0.0 else "%.0f%%" % (share * 100.0)


static func review_text(state: GameState, row: Dictionary) -> String:
	if int(row.settled_turn) >= 0:
		return "Judged %s" % month_year(state, int(row.settled_turn))
	var review := int(row.claim.review_turn)
	if review < 0:
		return "After the vote" if String(row.kind) == "law" else "Not set yet"
	var months := review - state.turn
	if months <= 0:
		return "Review due now"
	return "Review in 1 month" if months == 1 else "Review in %d months" % months


static func claim_line(row: Dictionary) -> String:
	var text := String(row.claim.get("text", ""))
	var stop := text.find(". ")
	var line := text if stop < 0 else text.substr(0, stop + 1)
	var up_to := float(row.claim.get("up_to", -1.0))
	if up_to < 0.0:
		return line
	if String(row.get("kind", "law")) == "law":
		return "%s Up to %s can be reached." % [line, share_text(up_to)]
	return "%s At best it gets %s of the way." % [line, share_text(up_to)]


## "; 49% is the most it could reach": what this government could have reached
## ("kept" is measured against what is achievable).
static func _within(row: Dictionary) -> String:
	var most := float(row.get("reading", {}).get("ceiling", -1.0))
	return "" if most < 0.0 else "; %s is the most it could reach" % share_text(most)


static func region_name(id: String) -> String:
	var profiles: Dictionary = ContentRepository.load_all().get("catalogs", {}).get("regions_and_programs", {}).get("region_profiles", {})
	return String(profiles.get(id, {}).get("name", id.capitalize()))


static func where_rows(_state: GameState, row: Dictionary) -> Array:
	var out: Array = []
	var by_region: Dictionary = row.reading.get("by_region", {})
	for id in by_region:
		var share := float(by_region[id])
		out.append({"id": String(id), "name": region_name(String(id)), "share": share,
			"text": "%s %s" % [region_name(String(id)), share_text(share)]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.share < b.share or (a.share == b.share and a.id < b.id))
	return out


static func sentences(state: GameState, row: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var title := String(row.title)
	var when := month_year(state, int(row.opened_turn))
	match String(row.kind):
		"law": out.append("You tabled %s in %s." % [the_law(row), when])
		"programme": out.append("You started %s in %s." % [title, when])
		"deal": out.append("You agreed %s in %s." % [title.to_lower() if title.begins_with("The ") else title, when])
		"movement": out.append("They raised it in %s." % when)  # asked of you; not always taken on
		_: out.append("You committed to %s in %s." % [title, when])
	var pc := float(row.cost.get("pc", 0.0))
	if pc > 0.0:
		out.append("It cost %.0f political capital." % pc)
	var share := float(row.reading.get("share", -1.0))
	var where := where_rows(state, row)
	var settled := int(row.settled_turn) >= 0
	var verdict := String(row.status)
	if int(row.claim.start_turn) < 0 and not settled:
		out.append("Parliament has not voted on it yet." if String(row.kind) == "law" else "It has not started yet.")
		return out
	if int(row.claim.start_turn) >= 0 and String(row.kind) != "movement":  # a demand takes no effect
		out.append("It took effect in %s." % month_year(state, int(row.claim.start_turn)))
	if share >= 0.0:
		out.append("So far it %s." % _reach(row, share, true))
	if where.size() >= 2 and (not settled or verdict in ["partly_kept", "broken"]):
		out.append("It does best in %s and worst in %s." % [where[-1].text, where[0].text])
	if not settled:
		out.append("%s." % review_text(state, row))
		return out
	match verdict:
		"kept":
			out.append("Kept." + verdict_basis(row))
		"partly_kept":
			out.append("Partly kept." + verdict_basis(row) + ("" if where.is_empty() else " The gap is in %s." % where[0].name))
		"broken":
			out.append(String(row.report) if String(row.report) != "" else "Broken. It fell too far short.")
		_:
			out.append(String(row.report) if String(row.report) != "" else "Dropped before it began.")
	return out


## What the verdict was measured on: what was promised,
## what reached people, and the benchmark the verdict used, saying so when the
## benchmark moved after the promise. Read from the last review,
## or from the claim and reading before any review exists.
static func verdict_basis(row: Dictionary) -> String:
	var reviews: Array = row.get("reviews", [])
	var last: Dictionary = reviews[-1] if not reviews.is_empty() and reviews[-1] is Dictionary else {}
	var promised := float(last.get("ceiling_at_opening", row.get("claim", {}).get("up_to", -1.0)))
	var reached := float(last.get("share", row.get("reading", {}).get("share", -1.0)))
	var benchmark := float(last.get("ceiling_at_review", row.get("reading", {}).get("ceiling", -1.0)))
	if promised < 0.0 or reached < 0.0 or benchmark < 0.0:
		return ""
	var out := " Promised up to %s; %s reached people, against %s that could be reached." % [share_text(promised), share_text(reached), share_text(benchmark)]
	if bool(last.get("benchmark_moved", false)):
		out += " That benchmark moved from %s since the promise." % share_text(promised)
	return out


## The monthly report line for a change worth hearing: a verdict, or falling behind.
static func note(state: GameState, row: Dictionary, before: String) -> String:
	var status := String(row.status)
	if status == before:
		return ""
	match status:
		"kept":
			return "%s: kept. It %s%s." % [row.title, _reach(row, float(row.reading.share), false), _within(row)]
		"partly_kept":
			return "%s: partly kept. It %s%s." % [row.title, _reach(row, float(row.reading.share), false), _within(row)]
		"broken":
			return "%s: broken. %s" % [row.title, String(row.report) if String(row.report) != "" else "It fell too far short."]
		"abandoned":
			return "%s: dropped. %s" % [row.title, String(row.report)]
		"lagging":
			return "%s is behind. So far it %s%s." % [the_law(row, true), _reach(row, float(row.reading.share), true), _within(row)]
	return ""


## How far it got, in words that fit the kind: a law reaches people, a
## programme or a deal gets part of the way.
static func _reach(row: Dictionary, share: float, now: bool) -> String:
	if String(row.kind) == "law":
		return ("reaches %s of the people it was meant for" if now else "reached %s of the people it was meant for") % share_text(share)
	return ("is %s of the way there" if now else "got %s of the way there") % share_text(share)


## Where a lever sends the player, as a button would say it.
static func lever_text(lever: Dictionary) -> String:
	var target := String(lever.get("target", ""))
	match String(lever.get("desk", "")):
		"budget": return "Fund it in the budget"
		"cabinet": return "Look at the %s minister" % target if target != "" else "Go to the cabinet"
		"legislation": return "Go to the law desk"
		"region": return "Open %s" % region_name(target) if target != "" else "Open the map"
		"diplomacy": return "Go to foreign affairs"
	return ""


## A law's name as it reads inside a sentence: "the Press Freedom Act". A name
## that already starts with "The" keeps its own article. Promises read as written.
static func the_law(row: Dictionary, sentence_start := false) -> String:
	var title := String(row.title).strip_edges()
	if String(row.kind) != "law":
		return title
	if title.to_lower().begins_with("the "):
		title = title.substr(4)
	return ("The " if sentence_start else "the ") + title


## The date `turn` fell in, counted back from today (state.turn is months).
static func month_year(state: GameState, turn: int) -> String:
	var index := state.year * 12 + (state.month - 1) - (state.turn - turn)
	return "%s %d" % [Press.MONTHS[posmod(index, 12)], int(floor(float(index) / 12.0))]
