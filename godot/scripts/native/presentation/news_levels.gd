class_name NewsLevels
extends RefCounted

## Options > Gameplay: how much of the dashboard's two quiet lists the player
## wants (Early Access baseline: notification controls). A display filter only:
## NEEDS YOU is never filtered, and nothing here reaches the simulation. A level
## this file does not know shows everything.

## [id, words after "My figures: "].
const TOUCHES := [["all", "all changes"], ["big", "big changes only"], ["hidden", "hidden"]]
## [id, words after "World news: "].
const WORLD := [["shown", "shown"], ["hidden", "hidden"]]
## "Big": a figure moved at least this many times its own threshold (Relevance.THRESHOLDS).
const BIG := 2.0
const HIDDEN_TEXT := "Hidden in Options."
## What TOUCHES YOU's first row says when a level leaves it empty.
const EMPTY := {"big": "Nothing big this month.", "hidden": HIDDEN_TEXT}


## TOUCHES YOU's rows at `level`. A commitment that changed standing is always
## the player's own business, so it stays at "big".
static func touches(rows: Array, level: String) -> Array:
	if level == "hidden":
		return []
	if level != "big":
		return rows
	return rows.filter(func(row: Dictionary) -> bool: return String(row.get("source", "")) == "trail" or _big(row))


## The WORLD strip's lines at `level`; the strip says so when it is hidden.
static func world(titles: Array, level: String) -> Array:
	return [HIDDEN_TEXT] if level == "hidden" else titles


static func _big(row: Dictionary) -> bool:
	var effects: Dictionary = row.get("effects", {})
	for figure in effects:
		if absf(float(effects[figure])) >= BIG * float(Relevance.THRESHOLDS.get(figure, INF)):
			return true
	return false
