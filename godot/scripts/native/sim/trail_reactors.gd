class_name TrailReactors
extends RefCounted
## How the world answers the trail. Slice 2a brings forward only the partner
## demand reactor (S2-9); slice 3 adds the rest here.

## A pivotal partner's demand falls due this many months after the government forms.
const DEMAND_MONTHS := 12
## A partner that asks for a repair gives this many more months, once.
const REPAIR_MONTHS := 4
## Loyalty gained when a demand is met (bounded at 1).
const DEMAND_MET_LOYALTY := 0.05
## Unmet: a partner at least this loyal asks for a repair first.
const REPAIR_LOYALTY := 0.4
## Unmet: a partner below this walks out; between the two it withholds its votes.
const WALK_LOYALTY := 0.1
## A withholding party votes against the next government bill (its lobbying lean).
const WITHHOLD_LEAN := -2.0
## A coalition deal is judged this long after the government forms.
const DEAL_REVIEW_MONTHS := 24
