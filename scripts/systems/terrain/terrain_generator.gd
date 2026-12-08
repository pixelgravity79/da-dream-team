class_name TerrainGenerator
extends RefCounted
## Random cliff terrain for a duel, deterministic for a given seed.
##
## Each fighter stands on their own cliff (a random height, so one side often has the high
## ground), with a deep chasm between them: a throw that misses falls away into it. The
## middle is an open gap, a rock spire rising out of the chasm, or a tall spire that has
## to be lobbed over. The surface is a polyline sampled every STEP px from LEFT to RIGHT;
## heights are px above BASE_Y (screen y grows downward, so surface y = BASE_Y - height).

## The ground line the arena was built around (fighters stood at y = 580).
const BASE_Y := 580.0
const LEFT := -600.0
const RIGHT := 3000.0
const STEP := 20.0
## The collision polygon closes this far down.
const BOTTOM_Y := 1300.0
## The chasm floor, far below the camera's view: misses vanish into it.
const CHASM_Y := 1250.0
## Half-width of the flat pad each fighter stands on.
const PAD_HALF_WIDTH := 56.0
## Cliff top heights (px above BASE_Y).
const MIN_PAD_HEIGHT := -60.0
const MAX_PAD_HEIGHT := 220.0
## How far each cliff reaches past its fighter toward the chasm.
const CLIFF_REACH_MIN := 70.0
const CLIFF_REACH_MAX := 160.0
## Height range of the whole surface (the chasm floor is the lowest point).
const MIN_HEIGHT := BASE_Y - CHASM_Y
const MAX_HEIGHT := 420.0
## Cliff tops climb gently away from the chasm toward the edges of the world.
const BACK_RISE := 0.12
## Small-scale bumpiness on cliff tops and spires (px).
const ROUGHNESS := 14.0


## A new random surface. `p1_x` and `p2_x` are where the fighters stand.
static func generate(seed: int, p1_x: float, p2_x: float) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed)
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.008
	noise.fractal_octaves = 2
	var a := minf(p1_x, p2_x)
	var b := maxf(p1_x, p2_x)
	var pad_a := rng.randf_range(MIN_PAD_HEIGHT, MAX_PAD_HEIGHT)
	var pad_b := rng.randf_range(MIN_PAD_HEIGHT, MAX_PAD_HEIGHT)
	var edge_a := a + rng.randf_range(CLIFF_REACH_MIN, CLIFF_REACH_MAX)
	var edge_b := b - rng.randf_range(CLIFF_REACH_MIN, CLIFF_REACH_MAX)
	var spire := pick_spire(rng, edge_a, edge_b, pad_a, pad_b)
	var chasm := BASE_Y - CHASM_Y

	var count := int(round((RIGHT - LEFT) / STEP)) + 1
	var surface := PackedVector2Array()
	surface.resize(count)
	for i in count:
		var x := LEFT + i * STEP
		var h := chasm
		if x <= edge_a:
			h = _cliff_top(x, a, pad_a, a - x, noise)
		elif x >= edge_b:
			h = _cliff_top(x, b, pad_b, x - b, noise)
		elif not spire.is_empty() and absf(x - float(spire["c"])) <= float(spire["w"]):
			# A rounded rock top: flat in the middle, falling away toward its edges.
			var across := absf(x - float(spire["c"])) / float(spire["w"])
			h = float(spire["h"]) - 26.0 * pow(across, 4.0) + noise.get_noise_1d(x * 3.0) * ROUGHNESS * 0.5
		surface[i] = Vector2(x, BASE_Y - clampf(h, MIN_HEIGHT, MAX_HEIGHT))
	return surface


## Boss mode: the challenger on a cliff at `player_x`, the boss on a tall rock pillar at
## `boss_x` rising out of the lava, with a chasm on both sides of it and another cliff
## beyond. The pillar stands higher than the challenger's cliff: his throne.
static func generate_boss(seed: int, player_x: float, boss_x: float) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed + 31)
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.008
	noise.fractal_octaves = 2
	var pad := rng.randf_range(-20.0, 120.0)
	var throne := pad + rng.randf_range(50.0, 110.0)
	var edge := player_x + rng.randf_range(CLIFF_REACH_MIN, CLIFF_REACH_MAX)
	var gap := boss_x - edge
	var far_edge := boss_x + gap
	var chasm := BASE_Y - CHASM_Y
	var count := int(round((RIGHT - LEFT) / STEP)) + 1
	var surface := PackedVector2Array()
	surface.resize(count)
	for i in count:
		var x := LEFT + i * STEP
		var h := chasm
		var from_boss := absf(x - boss_x)
		if x <= edge:
			h = _cliff_top(x, player_x, pad, player_x - x, noise)
		elif from_boss <= BOSS_PAD_HALF_WIDTH:
			h = throne
		elif from_boss <= BOSS_PAD_HALF_WIDTH + 40.0:
			# The pillar's shoulders round off before its sides drop into the lava.
			var across := (from_boss - BOSS_PAD_HALF_WIDTH) / 40.0
			h = throne - 50.0 * across * across + noise.get_noise_1d(x * 3.0) * ROUGHNESS * 0.5
		elif x >= far_edge:
			h = _cliff_top(x, far_edge + 120.0, pad + 30.0, x - far_edge, noise)
		surface[i] = Vector2(x, BASE_Y - clampf(h, MIN_HEIGHT, MAX_HEIGHT))
	return surface


## Half-width of the boss's flat pillar top: room for him (1.4x as big) and, in front of
## him, his three mini clones.
const BOSS_PAD_HALF_WIDTH := 125.0


## The original level ground.
static func flat() -> PackedVector2Array:
	return PackedVector2Array([Vector2(LEFT, BASE_Y), Vector2(RIGHT, BASE_Y)])


## The middle of the chasm: nothing (open gap), a spire a little above the higher cliff,
## or a tall spire to lob over. Returns {c, w, h} or {} for an open gap.
static func pick_spire(rng: RandomNumberGenerator, edge_a: float, edge_b: float, pad_a: float, pad_b: float) -> Dictionary:
	var roll := rng.randf()
	if roll < 0.4:
		return {}
	var center := lerpf(edge_a, edge_b, rng.randf_range(0.4, 0.6))
	var half_width := rng.randf_range(32.0, 64.0)
	# Its top always rises above the higher cliff (and 60 px above BASE_Y): the camera puts
	# the fighters' feet near the bottom of the screen, where the aim panel would hide a
	# lower top in the middle.
	var higher := maxf(maxf(pad_a, pad_b), 60.0)
	var height := higher + rng.randf_range(40.0, 100.0)
	if roll >= 0.8:
		height = higher + rng.randf_range(130.0, 220.0)
	return {"c": center, "w": half_width, "h": minf(height, MAX_HEIGHT)}


## A cliff top: flat under the fighter, then gently bumpy, climbing away from the chasm.
static func _cliff_top(x: float, fighter_x: float, pad: float, behind: float, noise: FastNoiseLite) -> float:
	if absf(x - fighter_x) <= PAD_HALF_WIDTH:
		return pad
	var blend := smoothstep(PAD_HALF_WIDTH, PAD_HALF_WIDTH + 60.0, absf(x - fighter_x))
	return pad + blend * (maxf(behind, 0.0) * BACK_RISE + noise.get_noise_1d(x) * ROUGHNESS)


## Ground y under `x` (linear between samples, clamped at the ends).
static func surface_y(surface: PackedVector2Array, x: float) -> float:
	if surface.is_empty():
		return BASE_Y
	var i := segment_index(surface, x)
	if i >= surface.size() - 1:
		return surface[surface.size() - 1].y
	var p := surface[i]
	var q := surface[i + 1]
	if q.x <= p.x:
		return p.y
	return lerpf(p.y, q.y, clampf((x - p.x) / (q.x - p.x), 0.0, 1.0))


## Index of the sample at or left of `x` (binary search; samples are sorted by x).
static func segment_index(surface: PackedVector2Array, x: float) -> int:
	var lo := 0
	var hi := surface.size() - 1
	if hi <= 0 or x <= surface[0].x:
		return 0
	if x >= surface[hi].x:
		return hi
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if surface[mid].x <= x:
			lo = mid
		else:
			hi = mid
	return lo


## True if the segment touches the ground: it crosses the surface or ends below it.
## Matches AimSolver.obstacle_check, so terrain can be tested without physics.
static func segment_hits(surface: PackedVector2Array, from: Vector2, to: Vector2) -> bool:
	if from.y >= surface_y(surface, from.x) or to.y >= surface_y(surface, to.x):
		return true
	var x_end := maxf(from.x, to.x)
	var i := segment_index(surface, minf(from.x, to.x))
	while i < surface.size() - 1 and surface[i].x <= x_end:
		if Geometry2D.segment_intersects_segment(from, to, surface[i], surface[i + 1]) != null:
			return true
		i += 1
	return false


## Solid ground polygon for CollisionPolygon2D: the surface closed off at BOTTOM_Y.
static func collision_polygon(surface: PackedVector2Array) -> PackedVector2Array:
	var polygon := surface.duplicate()
	polygon.append(Vector2(surface[surface.size() - 1].x, BOTTOM_Y))
	polygon.append(Vector2(surface[0].x, BOTTOM_Y))
	return polygon
