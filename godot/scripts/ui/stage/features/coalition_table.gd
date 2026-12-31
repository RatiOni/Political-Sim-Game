extends RefCounted

## The morning after: a government to form brings the round table, and the
## politics desk (its list) opens only once the table is dismissed.

const View = preload("res://scripts/ui/stage/coalition_table_view.gd")

var _table: View
var _election := -1  # the history size the table was last set for


func on_snapshot(stage: Node, snapshot: Dictionary) -> void:
	var formation: Dictionary = snapshot.get("domestic", {}).get("formation", {})
	var election := (snapshot.get("history", {}).get("elections", []) as Array).size()
	if formation.is_empty() or election == _election:
		return
	_election = election
	var table := View.new()
	table.host = stage.host
	_table = table
	stage.show_moment(table)  # at once: election night is ahead of it, a ribbon behind


## True while the table stands between the player and the desk list.
func holds_formation() -> bool:
	return is_instance_valid(_table) and not _table.done


func reset() -> void:
	_table = null
	_election = -1
