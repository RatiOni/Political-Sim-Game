class_name CodexModel
extends RefCounted

## The codex's table of contents over the lore files: seven sections in
## reading order, then the glossary (Early Access baseline; a section whose
## lore file is absent is left out), each a list of {title, body}. Lore records come in three
## shapes — {name, body} records (alone or in lists), timeline rows
## [date, title, body], and id → prose maps (figures "Name — prose", party
## origins keyed by party id) — and all three flatten to entries here.

const SECTIONS := [
	["history", "History", "timeline"],
	["places", "Places", "geography"],
	["peoples", "Peoples", "society"],
	["institutions", "Institutions", "institutions"],
	["economy", "Economy", "economy"],
	["parties", "Parties", "parties"],
	["figures", "Figures", "figures"],
	["glossary", "Glossary", "glossary"],
]
## Records that are simulation profiles, not reading.
const SKIP_KEYS := ["bloc_profiles"]
const NAME_SEPARATOR := " — "


static func sections(lore: Dictionary, party_names: Dictionary = {}) -> Array:
	var out: Array = []
	for spec in SECTIONS:
		var file: Variant = lore.get(spec[2])
		if not file is Dictionary:
			continue
		var entries: Array = []
		for key in file:
			if String(key) in SKIP_KEYS:
				continue
			_collect(entries, file[key], String(key) == "party_origins", party_names)
		if not entries.is_empty():
			out.append({"id": spec[0], "name": spec[1], "entries": entries})
	return out


static func _collect(entries: Array, value: Variant, by_party: bool, party_names: Dictionary) -> void:
	if value is Array:
		for item in value:
			if item is Array and item.size() >= 3:
				entries.append({"title": "%s  %s" % [item[0], item[1]], "body": String(item[2])})
			else:
				_collect(entries, item, by_party, party_names)
	elif value is Dictionary:
		if value.has("body"):
			entries.append({"title": String(value.get("name", "")), "body": String(value["body"])})
			return
		for id in value:
			var prose: Variant = value[id]
			if not prose is String:
				_collect(entries, prose, by_party, party_names)
			elif by_party:
				entries.append({"title": String(party_names.get(id, String(id).capitalize())), "body": prose})
			elif (prose as String).contains(NAME_SEPARATOR):
				var parts := (prose as String).split(NAME_SEPARATOR, true, 1)
				entries.append({"title": parts[0], "body": parts[1].capitalize().left(1) + parts[1].substr(1)})
			else:
				entries.append({"title": String(id).capitalize(), "body": prose})
