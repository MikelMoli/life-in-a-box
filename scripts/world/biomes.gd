class_name Biomes
extends RefCounted
## Biome identifiers and their properties.
##
## The ids below are used by the world generator's classification rules.
## Visual and gameplay properties (colour, movement cost, grass growth...)
## come from the "biomes" section of the config, keyed by [constant KEYS].

enum {
	DEEP_WATER,
	SHALLOW_WATER,
	RIVER,
	BEACH,
	GRASSLAND,
	FOREST,
	JUNGLE,
	DESERT,
	SWAMP,
	ROCK,
	TUNDRA,
	SNOW,
}

const COUNT := 12

## Config key for each biome id (same order as the enum).
const KEYS := [
	"deep_water",
	"shallow_water",
	"river",
	"beach",
	"grassland",
	"forest",
	"jungle",
	"desert",
	"swamp",
	"rock",
	"tundra",
	"snow",
]

var names: PackedStringArray = []
var colors: PackedColorArray = []
var move_cost: PackedFloat32Array = []
var grass_growth: PackedFloat32Array = []
var drinkable: PackedByteArray = []
var is_land: PackedByteArray = []


func _init() -> void:
	var cfg: Dictionary = Config.get_dict("biomes")
	names.resize(COUNT)
	colors.resize(COUNT)
	move_cost.resize(COUNT)
	grass_growth.resize(COUNT)
	drinkable.resize(COUNT)
	is_land.resize(COUNT)
	for id in COUNT:
		var key: String = KEYS[id]
		var b: Dictionary = cfg.get(key, {})
		names[id] = str(b.get("name", key.capitalize()))
		colors[id] = Color.from_string(str(b.get("color", "#ff00ff")), Color.MAGENTA)
		move_cost[id] = float(b.get("move_cost", 1.0))
		grass_growth[id] = float(b.get("grass_growth", 0.0))
		drinkable[id] = 1 if bool(b.get("drinkable", false)) else 0
		is_land[id] = 1 if bool(b.get("land", true)) else 0


static func is_water(id: int) -> bool:
	return id == DEEP_WATER or id == SHALLOW_WATER or id == RIVER
