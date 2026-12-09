class_name Knockback
extends RefCounted
## How a hit throws a fighter around: a small physics simulation on the terrain.
##
## Each blow gives the body momentum along the throw's own direction (a steep lob drives
## them low into a skid, a flatter shot pops them up). In the air, gravity pulls them
## down and the wind pushes them; it pushes harder than the blow can, so a strong wind
## toward the chasm carries a fighter toward their own cliff edge. A hard landing
## bounces, then the body skids to a stop: friction slows it, slopes speed it up or slow
## it down, and the wind still pushes a little. Sliding off an edge, or flying past one,
## drops them into the chasm: they come back on their starting spot, FALL_DAMAGE hit
## points down.
##
## simulate() steps at a fixed rate with plain float maths, so both devices in an online
## match get exactly the same path. Fighter only plays the path back.

## Simulation step (s), and the longest knockback simulated.
const DT := 1.0 / 60.0
const MAX_STEPS := 360
const GRAVITY := 1500.0
## Launch speed along the blow, per point of damage (px/s).
const HIT_SPEED := 4.2
## Upward pop (px/s): POP_BASE + POP_PER_DAMAGE × damage, less for blows coming down
## steeply (they drive the body into the ground), more for rising ones.
const POP_BASE := 260.0
const POP_PER_DAMAGE := 7.0
const POP_FROM_ANGLE := 0.45
## Wind on a body at full wind (px/s²). On the ground it feels GROUND_WIND of that.
const WIND_ACCEL := 1300.0
const GROUND_WIND := 0.2
## Sliding friction (px/s²); always beats the ground wind plus the steepest cliff slope.
const FRICTION := 1150.0
## Landing faster than this (px/s, downward) bounces, keeping RESTITUTION of the speed.
const BOUNCE_SPEED := 430.0
const RESTITUTION := 0.3
## Share of the sideways speed a body keeps through a landing.
const LANDING_KEEP := 0.6
## A drop this big between two sliding steps is an edge: the body goes airborne (px).
const EDGE_STEP := 12.0
## Below the starting height by this much, with no ground near, they have fallen (px).
const FALL_DROP := 60.0
## Ground this far below the starting height is the chasm (px). Cliff tops differ by at
## most 280 px, so a lower cliff or ledge is never mistaken for the chasm: a body over
## it lands on it instead of falling through it.
const CHASM_DROP := 320.0
## How deep a fall is simulated for the picture (px below the start).
const FALL_DEPTH := 900.0
## Walls: the body is about this wide each side of its feet (px). Flying (or falling)
## sideways into ground that rises more than WALL_STEP above the feet is a wall: the body
## stops against it and slides down its face, bouncing off with WALL_BOUNCE of its speed,
## instead of passing through it or popping up onto the top.
const BODY_HALF_WIDTH := 16.0
const WALL_STEP := 14.0
const WALL_BOUNCE := 0.2
## A knockout launches harder: KO_SPEED_SCALE × the speed (at least KO_MIN_SPEED), and
## KO_POP_SCALE × the pop (up to KO_MAX_POP), but never lands more than KO_MAX_DISTANCE px
## away (the winner screen should still show them).
const KO_SPEED_SCALE := 2.2
const KO_MIN_SPEED := 300.0
const KO_POP_SCALE := 1.5
const KO_MAX_POP := 680.0
const KO_MAX_DISTANCE := 240.0
## How far from their starting spot a fighter can be pushed, either way (px).
const MAX_FROM_HOME := 320.0
## Fighters never get pushed closer together than this (matters on level ground).
const MIN_SEPARATION := 260.0
## Hit points lost for falling off a cliff.
const FALL_DAMAGE := 20.0
## Body spin (rad/s per point of damage) by hit zone: head hits snap them back hardest;
## leg hits sweep the feet out, so the body turns the other way.
## About enough to tip a solid hit onto its back; light hits stay on their feet.
const SPIN := {"head": 0.12, "torso": 0.08, "limb": -0.1, "splash": 0.06}
const MAX_SPIN := 7.0


## Launch velocity for the blows a fighter took this shot. `impulse` is the sum of
## damage × unit direction of each blow, `damage` the total.
static func launch_velocity(impulse: Vector2, damage: float) -> Vector2:
	if damage <= 0.0:
		return Vector2.ZERO
	var along := impulse / damage
	var pop := (POP_BASE + POP_PER_DAMAGE * damage) * clampf(1.0 - POP_FROM_ANGLE * along.y, 0.35, 1.6)
	return Vector2(along.x * damage * HIT_SPEED, -pop)


## A knockout's launch, from the ordinary one. `away` (+1/-1) breaks a tie when the blow
## had no sideways push at all.
static func knockout_velocity(velocity: Vector2, away: float) -> Vector2:
	var direction := signf(velocity.x) if absf(velocity.x) > 0.001 else (signf(away) if away != 0.0 else 1.0)
	var speed := maxf(absf(velocity.x) * KO_SPEED_SCALE, KO_MIN_SPEED)
	return Vector2(direction * speed, maxf(minf(velocity.y, -POP_BASE) * KO_POP_SCALE, -KO_MAX_POP))


## Spin (rad/s, + = clockwise) a blow gives the body. `direction` is the blow's sideways
## direction (+1 right, -1 left).
static func spin_for(zone: String, damage: float, direction: float) -> float:
	return clampf(float(SPIN.get(zone, 0.2)) * damage * signf(direction), -MAX_SPIN, MAX_SPIN)


## Throws a body standing at `start` with `velocity`, under `wind_accel` (px/s², + = right),
## kept within [min_x, max_x] on the cliff tops. Returns:
##   path       PackedVector2Array: feet position every DT, start excluded
##   grounded   PackedByteArray: 1 where the body is on the ground at that step
##   landings   Array of {"index", "speed"}: each touchdown (speed = downward px/s)
##   x          where they come to rest (or the last point, for a fall)
##   falls      true if they went into the chasm; then fall_index is the first step of
##              the fall (-1 otherwise)
## True if moving the body (feet at `from`) to x = `to_x`, heading `side`, would run its
## front into ground rising more than WALL_STEP above the feet (a wall, not a slope it
## could land on).
static func _wall_ahead(surface: PackedVector2Array, from: Vector2, to_x: float, side: float) -> bool:
	if surface.size() < 2:
		return false
	var front := TerrainGenerator.surface_y(surface, to_x + side * BODY_HALF_WIDTH)
	return front < from.y - WALL_STEP


static func simulate(surface: PackedVector2Array, start: Vector2, velocity: Vector2, wind_accel: float, min_x: float, max_x: float) -> Dictionary:
	var path := PackedVector2Array()
	var grounded := PackedByteArray()
	var landings: Array[Dictionary] = []
	var pos := start
	var vel := velocity
	var airborne := vel.y < 0.0
	var falls := false
	var fall_index := -1
	for step in MAX_STEPS:
		if airborne:
			vel += Vector2(wind_accel, GRAVITY) * DT
			var next := pos + vel * DT
			var ground := TerrainGenerator.surface_y(surface, next.x)
			var over_chasm := ground > start.y + CHASM_DROP
			if not over_chasm and (next.x < min_x or next.x > max_x):
				# The edge of the play area: bump off it.
				next.x = clampf(next.x, min_x, max_x)
				vel.x *= -0.25
				ground = TerrainGenerator.surface_y(surface, next.x)
				over_chasm = false
			# A wall ahead (ground well above the feet where the body's front would be):
			# stop against it and drop down its face.
			# Falling bodies never land, so for them any ground at the new spot is a wall
			# (a cliff or spire corner): they stay in the chasm column and drop past it.
			var blocked := vel.x != 0.0 and _wall_ahead(surface, pos, next.x, signf(vel.x))
			if falls and vel.x != 0.0:
				var front_ground := TerrainGenerator.surface_y(surface, next.x + signf(vel.x) * BODY_HALF_WIDTH)
				# Once falling, they stay over the open chasm: never into ground at their
				# height, and never drifted (by the wind) over a ledge to drop onto it.
				if next.y >= front_ground - 2.0 or front_ground <= start.y + CHASM_DROP:
					blocked = true
			if blocked:
				var side := signf(vel.x)
				next.x = pos.x
				# Ease back out over open air, so the body drops clear of the rock.
				for back in range(0, 21):
					var x := pos.x - side * back * 2.0
					var clear_ahead := TerrainGenerator.surface_y(surface, x + side * BODY_HALF_WIDTH)
					var clear_below := TerrainGenerator.surface_y(surface, x)
					if clear_ahead > next.y + 2.0 and clear_below > next.y + 2.0 and (not falls or minf(clear_ahead, clear_below) > start.y + CHASM_DROP):
						next.x = x
						break
				vel.x *= -WALL_BOUNCE
				ground = TerrainGenerator.surface_y(surface, next.x)
				over_chasm = ground > start.y + CHASM_DROP
			if not falls and over_chasm and next.y > start.y + FALL_DROP:
				falls = true
				fall_index = path.size()
			if not falls and next.y >= ground:
				next.y = ground
				landings.append({"index": path.size(), "speed": vel.y})
				if vel.y > BOUNCE_SPEED:
					vel = Vector2(vel.x * LANDING_KEEP, -vel.y * RESTITUTION)
				else:
					vel = Vector2(vel.x * LANDING_KEEP, 0.0)
					airborne = false
			pos = next
		else:
			var slope := (TerrainGenerator.surface_y(surface, pos.x + 4.0) - TerrainGenerator.surface_y(surface, pos.x - 4.0)) / 8.0
			var drive := wind_accel * GROUND_WIND + GRAVITY * slope / sqrt(1.0 + slope * slope)
			if absf(vel.x) <= FRICTION * DT:
				# Friction always wins once they are this slow: they stop.
				path.append(pos)
				grounded.append(1)
				break
			vel.x += (drive - signf(vel.x) * FRICTION) * DT
			var next_x := clampf(pos.x + vel.x * DT, min_x, max_x)
			if next_x != pos.x + vel.x * DT:
				vel.x = 0.0
			var ground := TerrainGenerator.surface_y(surface, next_x)
			if ground - pos.y > EDGE_STEP:
				# Slid off an edge: off they go, with the speed they had.
				airborne = true
				vel.y = 0.0
				pos = Vector2(next_x, pos.y)
			else:
				pos = Vector2(next_x, ground)
		path.append(pos)
		grounded.append(0 if airborne else 1)
		if falls and pos.y > start.y + FALL_DEPTH:
			break
	if path.is_empty():
		path.append(start)
		grounded.append(1)
	return {"path": path, "grounded": grounded, "landings": landings, "x": pos.x, "falls": falls, "fall_index": fall_index}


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
