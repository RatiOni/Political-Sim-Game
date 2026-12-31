class_name LedgerText
extends RefCounted

## The Treasury ledger in words (Awaiting 10a): snapshot["economy"]["figures"] as sections of
## rows, each row its cells and a hover. Every figure is read from those, or from the
## economy beside them; this formats them and works nothing out. [] when the economy carries
## none, so the desk keeps its tab hidden until the engine writes them.
##
## A section is {id, title, columns: [{text, width, align, hover}], rows: [{cells, hover}]}.
## A column of width 0 takes what is left and clips to an ellipsis; the others keep at least
## their width, so a figure of another size never moves the column beside it.

const NUMBER_WIDTH := 96.0
const VALUE_WIDTH := 280.0
## A growth, pull or gap smaller than this reads as none.
const STEADY := 0.0005


static func sections(economy: Dictionary, money: Callable) -> Array:
	var figures: Dictionary = economy.get("figures", {})
	if figures.is_empty():
		return []
	var delivery: Dictionary = figures.get("delivery", {})
	var out: Array = []
	for section: Dictionary in [
			_sectors(figures.get("sectors", [])),
			_debt(figures.get("debt", {}), money),
			_workforce(figures.get("workforce", {})),
			_underlying(figures.get("stance", {}), economy),
			_delivery(delivery),
			_ministries(delivery)]:
		if not (section["rows"] as Array).is_empty():
			out.append(section)
	return out


# ---- sectors ---------------------------------------------------------------

static func _sectors(sectors: Array) -> Dictionary:
	var rows: Array = []
	for sector: Dictionary in sectors:
		rows.append({"cells": [String(sector.get("name", "")), _pct(sector.get("share", 0.0)),
			_signed_pct(sector.get("growth", 0.0)), _pct(sector.get("jobs", 0.0)), _party_names(sector.get("parties", []))],
			"hover": _sector_hover(sector)})
	return {"id": "sectors", "title": "SECTORS", "rows": rows, "columns": [
		_col("SECTOR", 0.0, "left", ""),
		_col("SHARE", NUMBER_WIDTH, "right", "Its share of the economy's yearly output."),
		_col("GROWTH", NUMBER_WIDTH, "right", "Its underlying growth, a year."),
		_col("JOBS", NUMBER_WIDTH, "right", "Its share of all jobs."),
		_col("STRENGTHENS", 0.0, "left", "The parties whose power rises and falls with this sector.")]}


static func _party_names(parties: Array) -> String:
	var names: Array = parties.map(func(p: Dictionary) -> String: return String(p.get("short_name", p.get("name", ""))))
	return ", ".join(PackedStringArray(names)) if not names.is_empty() else "—"


static func _sector_hover(sector: Dictionary) -> String:
	var growth := float(sector.get("growth", 0.0))
	var trend := "holding steady"
	if growth > STEADY:
		trend = "growing %s a year" % _pct(growth)
	elif growth < -STEADY:
		trend = "shrinking %s a year" % _pct(-growth)
	var out := "%s is %s of the economy and %s of jobs, %s underneath.\nBudgets, laws and shocks move the headline figure, not this one." % [sector.get("name", ""),
		_pct(sector.get("share", 0.0)), _pct(sector.get("jobs", 0.0)), trend]
	var parties: Array = sector.get("parties", [])
	if parties.is_empty():
		return out + "\nNo party's power rides on it."
	if absf(growth) <= STEADY:
		return out + "\nAt no growth it moves no party's power."
	out += "\nEach month it %s the power of the parties it carries:" % ("adds to" if growth > 0.0 else "takes from")
	for party: Dictionary in parties:
		out += "\n%s points  %s (power now %s)" % [_signed_number(float(party.get("pull", 0.0)) * 100.0, 2),
			party.get("name", ""), _pct0(party.get("power", 0.0))]
	return out + "\nA party's power sets what it costs to lobby it and how heavily its loyalty\ncounts in public approval while you govern."


# ---- debt ------------------------------------------------------------------

static func _debt(debt: Dictionary, money: Callable) -> Dictionary:
	var rows: Array = []
	if not debt.is_empty():
		var market := float(debt.get("market_rate", 0.0))
		var paid := float(debt.get("paid_rate", 0.0))
		rows = [
			_pair("Owed", "%s M · %s of output" % [money.call(debt.get("amount", 0.0)), _pct0(debt.get("share", 0.0))],
				"The state owes %s M, %s of a year's output. Lenders charge a premium above %s of output." % [
					money.call(debt.get("amount", 0.0)), _pct0(debt.get("share", 0.0)), _pct0(debt.get("debt_line", 0.0))]),
			_pair("Market rate", _pct(market), _market_hover(debt)),
			_pair("Rate paid", _pct(paid), _paid_hover(market, paid)),
			_pair("Interest this year", "%s M" % money.call(debt.get("service", 0.0)),
				"The interest bill for a year, at the rate the state pays. It is paid before\nany department, so more debt leaves less for all of them.")]
	return _pair_section("debt", "DEBT", rows)


static func _market_hover(debt: Dictionary) -> String:
	var parts: Dictionary = debt.get("rate_parts", {})
	var base := float(parts.get("base", 0.0))
	var by_debt := float(parts.get("debt", 0.0))
	var by_inflation := float(parts.get("inflation", 0.0))
	var market := float(debt.get("market_rate", 0.0))
	var out := "What lenders ask of the state today, in three parts:\n%s  base rate\n%s  premium for debt above %s of output\n%s  premium for inflation above %s" % [
		_signed_pct(base), _signed_pct(by_debt), _pct0(debt.get("debt_line", 0.0)), _signed_pct(by_inflation), _pct0(debt.get("inflation_line", 0.0))]
	var sum := base + by_debt + by_inflation
	if absf(sum - market) > STEADY:
		return out + "\nTogether that is %s, and the rate is held at %s." % [_pct(sum), _pct(market)]
	return out + "\nTogether: %s." % _pct(market)


static func _paid_hover(market: float, paid: float) -> String:
	var out := "What the state pays on what it owes. It moves toward the market rate\na little each month, so a change in the market reaches the bill slowly."
	var gap := paid - market
	if absf(gap) <= STEADY:
		return out + "\nIt is at the market rate now."
	if gap < 0.0:
		return out + "\nIt is %.1f points below the market rate, and rising toward it." % (-gap * 100.0)
	return out + "\nIt is %.1f points above the market rate, and falling toward it." % (gap * 100.0)


# ---- workforce and what moves growth and jobs -------------------------------

static func _workforce(workforce: Dictionary) -> Dictionary:
	var rows: Array = []
	if not workforce.is_empty():
		var skill := float(workforce.get("skill", 0.0))
		var usual := float(workforce.get("baseline", 0.0))
		var relation := "at"
		if skill > usual + STEADY:
			relation = "above"
		elif skill < usual - STEADY:
			relation = "below"
		rows = [
			_pair("Skill", _pct0(skill), "How skilled the workforce is. It is %s the usual level of %s.\nLaws that train and educate people raise it,\nthough the gain comes years after the law." % [
				relation, _pct0(usual)]),
			_pair("Adds to yearly growth", _points(workforce.get("growth_effect", 0.0)),
				"A workforce more skilled than usual speeds growth; a less skilled one slows it."),
			_pair("Adds to natural unemployment", _points(workforce.get("rate_shift", 0.0)),
				"A skilled workforce finds work more easily, so above the usual level it lowers\nthe natural unemployment rate; below it, it raises it.")]
	return _pair_section("workforce", "WORKFORCE", rows)


static func _underlying(stance: Dictionary, economy: Dictionary) -> Dictionary:
	var rows: Array = []
	if not stance.is_empty():
		var natural := float(stance.get("natural_unemployment", 0.0))
		var hover := "Where unemployment settles when nothing pushes it either way."
		if economy.has("unemployment"):
			var gap := float(economy["unemployment"]) - natural
			hover += "\nIt is %s now, " % _pct(economy["unemployment"])
			hover += "at that level." if absf(gap) <= STEADY else "%.1f points %s it." % [absf(gap) * 100.0, "above" if gap > 0.0 else "below"]
		rows = [
			_pair("Fiscal impulse", _points(stance.get("fiscal_impulse", 0.0)),
				"How much the budget is pushing yearly growth. Spending above its recent trend\nadds to growth and spending below it holds growth back. The trend follows\nspending slowly, so a lift fades if spending stays where it is."),
			_pair("Natural unemployment", _pct(natural), hover)]
	return _pair_section("underlying", "UNDERLYING", rows)


# ---- delivery --------------------------------------------------------------

static func _delivery(delivery: Dictionary) -> Dictionary:
	var rows: Array = []
	if not delivery.is_empty():
		var ministers := int(delivery.get("ministers", 0))
		var threats := int(delivery.get("threats", 0))
		var drag := float(delivery.get("cabinet_risk_drag", 0.0))
		var risk_text := "%d of %d ministers" % [threats, ministers] if ministers > 0 else "no cabinet"
		rows = [
			_pair("State capacity", _pct0(delivery.get("capacity", 0.0)), "How able the state's administration is to carry out what it is told."),
			_pair("Cabinet risk", risk_text, _risk_hover(threats, ministers)),
			_pair("Drag on capacity", _points(-drag), "What the cabinet risk takes off the state's capacity before the institutions work with it."),
			_pair("Stability", _pct0(delivery.get("stability", 0.0)), "The government's stability. It counts toward how sound the institutions are."),
			_pair("Institutional health", _pct0(delivery.get("health", 0.0)), _health_hover(delivery, threats, ministers)),
			_pair("Institutions let through", _pct0(delivery.get("dampener", 0.0)),
				"How much of a law's effect the institutions let through.\nEach ministry then applies its own delivery.")]
	return _pair_section("delivery", "DELIVERY", rows)


static func _risk_hover(threats: int, ministers: int) -> String:
	if ministers <= 0:
		return "There is no cabinet to carry a risk."
	return "%d of %d ministers are a threat to the government: ambitious and not loyal.\nThat share is the cabinet risk, and it drags the state's capacity down." % [threats, ministers]


static func _health_hover(delivery: Dictionary, threats: int, ministers: int) -> String:
	var out := "How sound the institutions are. Three things set it:\n%s  state capacity\n%s  drag from ministers who are a threat" % [
		_pct0(delivery.get("capacity", 0.0)), _points(-float(delivery.get("cabinet_risk_drag", 0.0)))]
	if ministers > 0:
		out += " (%d of %d)" % [threats, ministers]
	return out + "\n%s  stability\nCapacity, less the drag, and stability together set how much of a law gets through." % _pct0(delivery.get("stability", 0.0))


static func _ministries(delivery: Dictionary) -> Dictionary:
	var rows: Array = []
	for ministry: Dictionary in delivery.get("ministries", []):
		var minister := String(ministry.get("minister", ""))
		rows.append({"cells": [String(ministry.get("name", "")), minister if minister != "" else "vacant",
			_pct0(ministry.get("ceiling", 0.0)), _pct0(ministry.get("delivered", 0.0))],
			"hover": _ministry_hover(ministry, float(delivery.get("dampener", 0.0)))})
	return {"id": "ministries", "title": "MINISTRIES", "rows": rows, "columns": [
		_col("MINISTRY", 0.0, "left", ""),
		_col("MINISTER", 0.0, "left", ""),
		_col("CEILING", NUMBER_WIDTH, "right", "The most this ministry can deliver of a law, with a perfect minister:\nwhat the institutions let through, times what the ministry can carry out."),
		_col("DELIVERED", NUMBER_WIDTH, "right", "What reaches people: the ceiling, times the minister's quality.")]}


static func _ministry_hover(ministry: Dictionary, dampener: float) -> String:
	var minister := String(ministry.get("minister", ""))
	var out := "Delivery at %s is %s, so it can carry out %s of what a law asks of it.\nThe institutions let %s of that through: at best %s of a law reaches people.\n" % [
		ministry.get("name", ""), _pct0(ministry.get("delivery", 0.0)), _pct0(ministry.get("factor", 0.0)), _pct0(dampener), _pct0(ministry.get("ceiling", 0.0))]
	if minister == "":
		return out + "No minister holds this post, and a vacant post delivers %s of the ceiling: %s reaches people." % [
			_pct0(ministry.get("minister_quality", 0.0)), _pct0(ministry.get("delivered", 0.0))]
	return out + "%s delivers %s of the ceiling (competence, weighted by loyalty): %s reaches people." % [
		minister, _pct0(ministry.get("minister_quality", 0.0)), _pct0(ministry.get("delivered", 0.0))]


# ---- shapes and formats -----------------------------------------------------

static func _pair_section(id: String, title: String, rows: Array) -> Dictionary:
	return {"id": id, "title": title, "rows": rows, "columns": [_col("", 0.0, "left", ""), _col("", VALUE_WIDTH, "right", "")]}


static func _pair(label: String, value: String, hover: String) -> Dictionary:
	return {"cells": [label, value], "hover": hover}


static func _col(text: String, width: float, align: String, hover: String) -> Dictionary:
	return {"text": text, "width": width, "align": align, "hover": hover}


static func _pct(value: Variant) -> String:
	return "%.1f%%" % (float(value) * 100.0)


static func _pct0(value: Variant) -> String:
	return "%.0f%%" % (float(value) * 100.0)


static func _signed_number(shown: float, digits: int) -> String:
	if absf(shown) < 0.5 * pow(10.0, -digits):
		return "0.%s" % "0".repeat(digits)
	return ("%%+.%df" % digits) % shown


static func _signed_pct(value: Variant) -> String:
	return "%s%%" % _signed_number(float(value) * 100.0, 1)


static func _points(value: Variant) -> String:
	return "%s points" % _signed_number(float(value) * 100.0, 1)
