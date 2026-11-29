class_name TerrainGenerator
extends RefCounted
## Random hilly ground for a duel, deterministic for a given seed.
##
## The surface is a polyline sampled every STEP px from LEFT to RIGHT. Each fighter
## stands on a flat pad at a random height, and the ground between them always rises
## into an obstacle (one big hill, twin hills, a mesa, or a tall ridge with a dip).
## Heights are px above BASE_Y; screen y grows downward, so surface y = BASE_Y - height.

enum Feature { HILL, TWIN_HILLS, MESA, RIDGE_AND_DIP }

## The flat ground line the arena was built around (fighters stood at y = 580).
const BASE_Y := 580.0
const LEFT := -600.0
const RIGHT := 3000.0
const STEP := 20.0
## The collision polygon closes this far down.
const BOTTOM_Y := 1300.0
## Half-width of the flat pad each fighter stands on, and its blend into the hills.
const PAD_HALF_WIDTH := 56.0
const PAD_BLEND := 90.0
const MAX_PAD_HEIGHT := 150.0
const MIN_HEIGHT := -40.0
const MAX_HEIGHT := 420.0
## Ground behind each fighter climbs gently toward the edges of the world.
const BACK_RISE := 0.18
## Small-scale bumpiness everywhere (px).
const ROUGHNESS := 18.0
## Steepest rise allowed between samples (height / run).
const MAX_SLOPE := 1.6


## A new random surface. `p1_x` and `p2_x` are where the fighters stand.
static func generate(seed: int, p1_x: float, p2_x: float) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed)
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.006
	noise.fractal_octaves = 3
	var a := minf(p1_x, p2_x)
	var b := maxf(p1_x, p2_x)
	var pad_a := rng.randf_range(0.0, MAX_PAD_HEIGHT)
	var pad_b := rng.randf_range(0.0, MAX_PAD_HEIGHT)
	var features := pick_features(rng, a + PAD_HALF_WIDTH + PAD_BLEND * 0.6, b - PAD_HALF_WIDTH - PAD_BLEND * 0.6)

	var count := int(round((RIGHT - LEFT) / STEP)) + 1
	var heights := PackedFloat32Array()
	var pinned := PackedByteArray()
	heights.resize(count)
	pinned.resize(count)
	for i in count:
		var x := LEFT + i * STEP
		var h: float
		if x <= a:
			h = pad_a + (a - x) * BACK_RISE
		elif x >= b:
			h = pad_b + (x - b) * BACK_RISE
		else:
			h = lerpf(pad_a, pad_b, smoothstep(a, b, x))
			for feature: Dictionary in features:
				h += feature_height(x, feature)
		h += noise.get_noise_1d(x) * ROUGHNESS
		var mask_a := pad_mask(x, a)
		var mask_b := pad_mask(x, b)
		h = lerpf(h, pad_a, mask_a)
		h = lerpf(h, pad_b, mask_b)
		heights[i] = clampf(h, MIN_HEIGHT, MAX_HEIGHT)
		pinned[i] = 1 if maxf(mask_a, mask_b) >= 0.999 else 0
	limit_slopes(heights, pinned, MAX_SLOPE * STEP)

	var surface := PackedVector2Array()
	surface.resize(count)
	for i in count:
		surface[i] = Vector2(LEFT + i * STEP, BASE_Y - heights[i])
	return surface


## The original level ground.
static func flat() -> PackedVector2Array:
	return PackedVector2Array([Vector2(LEFT, BASE_Y), Vector2(RIGHT, BASE_Y)])


## The obstacle layout between the pads (`lo`..`hi`), as {c, w, h, flat} bumps.
static func pick_features(rng: RandomNumberGenerator, lo: float, hi: float) -> Array[Dictionary]:
	var span := maxf(hi - lo, 1.0)
	var at := func(t: float) -> float: return lo + span * t
	var features: Array[Dictionary] = []
	match rng.randi_range(0, Feature.size() - 1):
		Feature.HILL:
			features.append({"c": at.call(rng.randf_range(0.3, 0.7)), "w": rng.randf_range(130.0, 210.0), "h": rng.randf_range(230.0, 350.0), "flat": false})
		Feature.TWIN_HILLS:
			for t in [rng.randf_range(0.15, 0.35), rng.randf_range(0.65, 0.85)]:
				features.append({"c": at.call(t), "w": rng.randf_range(80.0, 140.0), "h": rng.randf_range(160.0, 270.0), "flat": false})
		Feature.MESA:
			features.append({"c": at.call(rng.randf_range(0.4, 0.6)), "w": rng.randf_range(110.0, 180.0), "h": rng.randf_range(180.0, 270.0), "flat": true})
		Feature.RIDGE_AND_DIP:
			var ridge := rng.randf_range(0.3, 0.7)
			features.append({"c": at.call(ridge), "w": rng.randf_range(80.0, 120.0), "h": rng.randf_range(270.0, 370.0), "flat": false})
			var dip := ridge + (0.3 if ridge < 0.5 else -0.3)
			features.append({"c": at.call(dip), "w": 90.0, "h": -rng.randf_range(40.0, 80.0), "flat": false})
	return features


## Cosine bump; a mesa keeps a flat top over the middle 55% of its width.
static func feature_height(x: float, feature: Dictionary) -> float:
	var width: float = feature["w"]
	var core := width * (0.55 if feature["flat"] else 0.0)
	var d := absf(x - float(feature["c"]))
	if d <= core:
		return feature["h"]
	var t := (d - core) / maxf(width - core, 1.0)
	if t >= 1.0:
		return 0.0
	return float(feature["h"]) * 0.5 * (1.0 + cos(PI * t))


## 1 on a fighter's flat pad, easing to 0 across PAD_BLEND.
static func pad_mask(x: float, center: float) -> float:
	var d := absf(x - center)
	if d <= PAD_HALF_WIDTH:
		return 1.0
	return 1.0 - smoothstep(0.0, 1.0, (d - PAD_HALF_WIDTH) / PAD_BLEND)


## Lowers any sample that rises more than `max_rise` above a neighbour, so peaks stay
## climbable-looking. Pinned samples (the pads) never move.
static func limit_slopes(heights: PackedFloat32Array, pinned: PackedByteArray, max_rise: float) -> void:
	for i in range(1, heights.size()):
		if pinned[i] == 0:
			heights[i] = minf(heights[i], heights[i - 1] + max_rise)
	for i in range(heights.size() - 2, -1, -1):
		if pinned[i] == 0:
			heights[i] = minf(heights[i], heights[i + 1] + max_rise)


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
