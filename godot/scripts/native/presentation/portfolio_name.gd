class_name PortfolioName
extends RefCounted

## The ministry as the player reads it. Portfolio ids are sim keys ("Defense");
## the screen spells them as the rest of the game does (review 18 Nov, U9).
const SHOWN := {"Defense": "Defence"}


static func of(portfolio: Variant) -> String:
	var id := String(portfolio)
	return String(SHOWN.get(id, id))
