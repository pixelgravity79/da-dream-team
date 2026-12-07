class_name MapTheme
extends RefCounted
## The arena's looks. Each theme is a palette for the sky gradient, clouds, distant peaks,
## the tree line, the cliffs (rock, strata, wall shading, the top layer and its lip) and
## the chasm haze, plus a tree style and something extra in the sky. Only the picture
## changes: the terrain, wind and physics are the same on every map.

enum Id { PEAKS, DESERT, SNOW, NIGHT, VOLCANO }

## Shown on the select screen; -1 there means "Random".
const NAMES: Array[String] = ["Sunny Peaks", "Desert Sunset", "Frozen Peaks", "Moonlit Night", "Lava Land"]
const RANDOM := -1


static func count() -> int:
	return NAMES.size()


static func display_name(id: int) -> String:
	return "Random" if id == RANDOM else NAMES[clampi(id, 0, count() - 1)]


## A concrete theme for a choice (a random one for RANDOM).
static func resolve(choice: int, rng: RandomNumberGenerator = null) -> int:
	if choice >= 0 and choice < count():
		return choice
	return rng.randi_range(0, count() - 1) if rng != null else randi_range(0, count() - 1)


## Colours and styles for a theme. Keys:
##   sky_top, sky_bottom, cloud, cloud_shade, peak, peak_shade, peak_cap,
##   forest_back, forest_front, tree, rock, strata, wall, top, lip, mist,
##   trees ("pine", "cactus", "snowpine", "dead"), sky ("", "sun", "stars", "snow", "embers")
static func palette(id: int) -> Dictionary:
	match id:
		Id.DESERT:
			return {
				"sky_top": Color(0.96, 0.52, 0.4), "sky_bottom": Color(1.0, 0.86, 0.58),
				"cloud": Color("#ffe2c4"), "cloud_shade": Color("#f2b893"),
				"peak": Color("#cf8a70"), "peak_shade": Color("#b06d5c"), "peak_cap": Color("#e9a97f"),
				"forest_back": Color("#dba374"), "forest_front": Color("#c48357"), "tree": Color("#5f8a4c"),
				"rock": Color("#d79a5e"), "strata": Color("#bd7b47"), "wall": Color("#a4643a"),
				"top": Color("#e2b86d"), "lip": Color("#f6dc9c"), "mist": Color("#f8cfa6"),
				"trees": "cactus", "sky": "sun",
			}
		Id.SNOW:
			return {
				"sky_top": Color(0.6, 0.77, 0.92), "sky_bottom": Color(0.93, 0.97, 1.0),
				"cloud": Color("#ffffff"), "cloud_shade": Color("#d5e3f0"),
				"peak": Color("#b4c7da"), "peak_shade": Color("#8fa6bd"), "peak_cap": Color("#ffffff"),
				"forest_back": Color("#a3bccc"), "forest_front": Color("#6f8ea0"), "tree": Color("#3f6a6a"),
				"rock": Color("#8b9aac"), "strata": Color("#74849a"), "wall": Color("#5f6e82"),
				"top": Color("#f1f6fb"), "lip": Color("#ffffff"), "mist": Color("#e9f2fa"),
				"trees": "snowpine", "sky": "snow",
			}
		Id.NIGHT:
			return {
				"sky_top": Color(0.04, 0.06, 0.18), "sky_bottom": Color(0.22, 0.24, 0.48),
				"cloud": Color("#56608c"), "cloud_shade": Color("#434b74"),
				"peak": Color("#323d6b"), "peak_shade": Color("#28315c"), "peak_cap": Color("#bcc8ec"),
				"forest_back": Color("#28375e"), "forest_front": Color("#1c2849"), "tree": Color("#16203b"),
				"rock": Color("#5e5072"), "strata": Color("#4d4161"), "wall": Color("#3f3354"),
				"top": Color("#2f6d5e"), "lip": Color("#63b392"), "mist": Color("#6d78ad"),
				"trees": "pine", "sky": "stars",
			}
		Id.VOLCANO:
			return {
				"sky_top": Color(0.22, 0.07, 0.1), "sky_bottom": Color(0.9, 0.38, 0.16),
				"cloud": Color("#6e4c4c"), "cloud_shade": Color("#523636"),
				"peak": Color("#4c2e2e"), "peak_shade": Color("#3b2121"), "peak_cap": Color("#ff7f2e"),
				"forest_back": Color("#5c3232"), "forest_front": Color("#311b1b"), "tree": Color("#241414"),
				"rock": Color("#5e423a"), "strata": Color("#ff6f2a"), "wall": Color("#3f2b27"),
				"top": Color("#3b3333"), "lip": Color("#ff8c3a"), "mist": Color("#ff6a2a"),
				"trees": "dead", "sky": "embers",
			}
		_:
			return {
				"sky_top": Color(0.4, 0.73, 0.89), "sky_bottom": Color(1.0, 0.91, 0.73),
				"cloud": Color("#fff7dd"), "cloud_shade": Color("#d3e7df"),
				"peak": Color("#92b8c6"), "peak_shade": Color("#739daf"), "peak_cap": Color("#edf2dd"),
				"forest_back": Color("#73a99b"), "forest_front": Color("#538c82"), "tree": Color("#538c82"),
				"rock": Color("#b98263"), "strata": Color("#9f684e"), "wall": Color("#875440"),
				"top": Color("#4d9268"), "lip": Color("#bce481"), "mist": Color("#d3e8ee"),
				"trees": "pine", "sky": "birds",
			}
