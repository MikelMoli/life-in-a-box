class_name PlantGenome
extends RefCounted
## Gene layout and mutation rules for evolving plants.
##
## A genome is [constant COUNT] floats stored contiguously in a flat
## PackedFloat32Array (plant p's genes start at p * COUNT). Gene ranges come
## from the "plants.genes" section of the config.

enum {
	TOXICITY,
	SEED_WEIGHT,
	TEMP_OPTIMUM,
	TEMP_TOLERANCE,
	HUMIDITY_OPTIMUM,
	HUMIDITY_TOLERANCE,
	GROWTH_RATE,
	ADULT_SIZE,
	LIFESPAN_DAYS,
	SEED_COUNT,
	MUTATION_RATE,
}

const COUNT := 11

## Config key for each gene (same order as the enum).
const KEYS := [
	"toxicity",
	"seed_weight",
	"temp_optimum",
	"temp_tolerance",
	"humidity_optimum",
	"humidity_tolerance",
	"growth_rate",
	"adult_size",
	"lifespan_days",
	"seed_count",
	"mutation_rate",
]

var min_value := PackedFloat32Array()
var max_value := PackedFloat32Array()
## Standard deviation of a mutation, as a fraction of the gene's range.
var mutation_step: float


func _init() -> void:
	var cfg: Dictionary = Config.get_dict("plants.genes")
	min_value.resize(COUNT)
	max_value.resize(COUNT)
	for g in COUNT:
		var key: String = KEYS[g]
		var range_cfg: Dictionary = cfg.get(key, {})
		min_value[g] = float(range_cfg.get("min", 0.0))
		max_value[g] = float(range_cfg.get("max", 1.0))
	mutation_step = Config.get_float("plants.mutation_step", 0.08)


## Builds a genome from a dictionary of gene values (missing genes: mid-range).
func from_dict(values: Dictionary) -> PackedFloat32Array:
	var genome := PackedFloat32Array()
	genome.resize(COUNT)
	for g in COUNT:
		var mid := (min_value[g] + max_value[g]) * 0.5
		genome[g] = clampf(float(values.get(KEYS[g], mid)), min_value[g], max_value[g])
	return genome


## Returns a mutated copy of the genome stored at [param offset] in
## [param src]. The mutation rate is itself a gene, so it is inherited and
## evolves too. (Returns a small new array instead of writing into the
## caller's big array, which would trigger a full copy-on-write.)
func mutated(src: PackedFloat32Array, offset: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(COUNT)
	var rate := src[offset + MUTATION_RATE]
	for g in COUNT:
		var v := src[offset + g]
		if rng.randf() < rate:
			v += rng.randfn(0.0, mutation_step * (max_value[g] - min_value[g]))
			v = clampf(v, min_value[g], max_value[g])
		out[g] = v
	return out


## Normalizes a gene value to 0..1 within its range.
func normalized(g: int, value: float) -> float:
	return inverse_lerp(min_value[g], max_value[g], value)
