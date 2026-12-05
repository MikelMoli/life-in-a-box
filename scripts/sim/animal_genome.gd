class_name AnimalGenome
extends RefCounted
## Gene layout, mutation, crossover and genetic distance for animals.
##
## A genome is [constant COUNT] floats stored contiguously in a flat
## PackedFloat32Array (animal a's genes start at a * COUNT). Gene ranges come
## from the "animals.genes" section of the config.
##
## Some genes (attack, defence, aggressiveness, sociability) only matter from
## milestone 4 on, but they are already inherited, mutated and paid for, so
## the genome layout stays stable.

enum {
	DIET,               ## 0 herbivore .. 100 carnivore.
	REPRODUCTION,       ## 0 always asexual .. 100 always sexual.
	SIZE,
	SPEED,              ## Tiles per second at full speed on easy terrain.
	DEFENSE,
	ATTACK,
	COLOR_HUE,
	SIGHT,              ## Sight range in tiles (daylight).
	NIGHT_VISION,       ## > 0.5: nocturnal; also reduces the night sight penalty.
	TEMP_OPTIMUM,
	TEMP_TOLERANCE,
	HABITAT,            ## 0 land .. 0.5 amphibious .. 1 aquatic.
	TOXIN_RESISTANCE,
	CARRION_TOLERANCE,
	LIFESPAN_DAYS,
	LITTER_SIZE,
	MATURITY_DAYS,
	AGGRESSIVENESS,
	SOCIABILITY,
	MUTATION_RATE,
}

const COUNT := 20

## Config key for each gene (same order as the enum).
const KEYS := [
	"diet",
	"reproduction",
	"size",
	"speed",
	"defense",
	"attack",
	"color_hue",
	"sight",
	"night_vision",
	"temp_optimum",
	"temp_tolerance",
	"habitat",
	"toxin_resistance",
	"carrion_tolerance",
	"lifespan_days",
	"litter_size",
	"maturity_days",
	"aggressiveness",
	"sociability",
	"mutation_rate",
]

var min_value := PackedFloat32Array()
var max_value := PackedFloat32Array()
var mutation_step: float


func _init() -> void:
	var cfg: Dictionary = Config.get_dict("animals.genes")
	min_value.resize(COUNT)
	max_value.resize(COUNT)
	for g in COUNT:
		var key: String = KEYS[g]
		var range_cfg: Dictionary = cfg.get(key, {})
		min_value[g] = float(range_cfg.get("min", 0.0))
		max_value[g] = float(range_cfg.get("max", 1.0))
	mutation_step = Config.get_float("animals.mutation_step", 0.06)


## Builds a genome from a dictionary of gene values (missing genes: mid-range).
func from_dict(values: Dictionary) -> PackedFloat32Array:
	var genome := PackedFloat32Array()
	genome.resize(COUNT)
	for g in COUNT:
		var mid := (min_value[g] + max_value[g]) * 0.5
		genome[g] = clampf(float(values.get(KEYS[g], mid)), min_value[g], max_value[g])
	return genome


## Asexual offspring: a mutated copy of the parent's genome.
func mutated(src: PackedFloat32Array, offset: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(COUNT)
	for g in COUNT:
		out[g] = src[offset + g]
	return _mutate(out, rng)


## Sexual offspring: each gene comes from one parent or is a blend of both,
## then mutations are applied (with the child's own inherited mutation rate).
func crossover(src: PackedFloat32Array, offset_a: int, offset_b: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(COUNT)
	for g in COUNT:
		var a := src[offset_a + g]
		var b := src[offset_b + g]
		var r := rng.randf()
		if r < 0.4:
			out[g] = a
		elif r < 0.8:
			out[g] = b
		else:
			out[g] = lerpf(a, b, rng.randf())
	return _mutate(out, rng)


func _mutate(genome: PackedFloat32Array, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var rate := genome[MUTATION_RATE]
	for g in COUNT:
		if rng.randf() < rate:
			var span := max_value[g] - min_value[g]
			var v := genome[g] + rng.randfn(0.0, mutation_step * span)
			if g == COLOR_HUE:
				v = fposmod(v, 1.0)  # Hue wraps around.
			genome[g] = clampf(v, min_value[g], max_value[g])
	return genome


## Mean absolute difference of normalized genes, 0..1. Used to decide if two
## animals can breed (and, later, to group them into species).
func distance(src: PackedFloat32Array, offset_a: int, offset_b: int) -> float:
	var sum := 0.0
	for g in COUNT:
		var span := max_value[g] - min_value[g]
		if span <= 0.0:
			continue
		var d := absf(src[offset_a + g] - src[offset_b + g]) / span
		if g == COLOR_HUE:
			d = minf(d, 1.0 - d)
		sum += d
	return sum / COUNT


func normalized(g: int, value: float) -> float:
	return inverse_lerp(min_value[g], max_value[g], value)
