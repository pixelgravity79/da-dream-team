class_name Knockback
extends RefCounted
## Where a hit shoves a fighter. The hit pushes them away from the blow, and the wind
## pushes them along with it, harder than the blow does: a strong wind blowing toward
## the chasm tumbles a fighter toward their own cliff edge instead of away from it.
## Fighters stay where they stop. Going over an edge drops them into the chasm; they
## come back on their starting spot, FALL_DAMAGE hit points down.
##
## Everything here is pure maths on the terrain polyline, so both devices in an online
## match work out exactly the same spots.

## Push per point of damage, away from the blow (px).
const HIT_PUSH := 1.0
## Push per point of damage at full wind, in the wind's direction (px).
const WIND_PUSH := 5.0
## A knockout launches the loser this many times farther, KO_MIN_LAUNCH to KO_MAX_LAUNCH
## px (any farther and the winner screen would lose them off the edge).
const KO_LAUNCH_SCALE := 2.5
const KO_MIN_LAUNCH := 140.0
const KO_MAX_LAUNCH := 240.0
## How far from their starting spot a fighter can be pushed, either way (px).
const MAX_FROM_HOME := 320.0
## Fighters never get pushed closer together than this (matters on level ground).
const MIN_SEPARATION := 260.0
## Ground this far below the fighter's feet means they went over an edge (px). Cliff
## tops vary by about ±14 px, while the chasm is hundreds of px deep.
const FALL_DROP := 60.0
## Walking step when looking for an edge (px).
const PROBE_STEP := 8.0
## Hit points lost for falling off a cliff.
const FALL_DAMAGE := 20.0


## Signed push (px, + = right) for one hit. `away` is the direction of the blow (+1 or
## -1), `wind` is the wind as -1..1 of its maximum.
static func push_for_hit(damage: float, away: float, wind: float) -> float:
	if damage <= 0.0:
		return 0.0
	return damage * (HIT_PUSH * signf(away) + WIND_PUSH * clampf(wind, -1.0, 1.0))


## The bigger shove a knockout gets, in the same direction as `push`.
static func knockout_push(push: float, away: float) -> float:
	var direction := signf(push) if absf(push) > 0.001 else signf(away)
	return direction * clampf(absf(push) * KO_LAUNCH_SCALE, KO_MIN_LAUNCH, KO_MAX_LAUNCH)


## Where a fighter standing at `from_x` ends up after `push` px, never leaving
## [min_x, max_x]. Returns {"x": where they stop, "falls": true if they went over an edge
## (then "x" is the edge)}.
static func plan(surface: PackedVector2Array, from_x: float, push: float, min_x: float, max_x: float) -> Dictionary:
	var target := clampf(from_x + push, min_x, max_x)
	var feet := TerrainGenerator.surface_y(surface, from_x)
	var direction := signf(target - from_x)
	var x := from_x
	while absf(target - x) > 0.001:
		var next := x + direction * minf(PROBE_STEP, absf(target - x))
		if TerrainGenerator.surface_y(surface, next) - feet > FALL_DROP:
			return {"x": x, "falls": true}
		x = next
	return {"x": target, "falls": false}


## The range a fighter may be pushed within: near their starting spot, inside the world,
## and not too close to any of `others` (their x positions).
static func limits(home_x: float, from_x: float, others: Array[float]) -> Vector2:
	var low := maxf(home_x - MAX_FROM_HOME, TerrainGenerator.LEFT + 40.0)
	var high := minf(home_x + MAX_FROM_HOME, TerrainGenerator.RIGHT - 40.0)
	for other in others:
		if other > from_x:
			high = minf(high, other - MIN_SEPARATION)
		else:
			low = maxf(low, other + MIN_SEPARATION)
	# Never pull a fighter toward a limit they are already past.
	return Vector2(minf(low, from_x), maxf(high, from_x))
