class_name Vegetation
extends RefCounted
## Simple plants (grass, algae, moss): a regrowing food amount per tile.
##
## They have no genes. Growth depends on the biome and on how close the
## tile's temperature is to the optimum; humidity also helps.
## Only a slice of the map is updated each tick to spread the cost.
##
## Grazed grass regrows faster (compensatory regrowth, as if from root
## reserves): the rate is multiplied by 1 + compensatory_regrowth * (1 - grass),
## so overgrazed tiles recover quickly instead of staying bare.

## Grass amount per tile, 0..1. Read freely; only this class writes it.
var grass := PackedFloat32Array()
## Regrowth speed per tile (fraction of full per day), precomputed.
var growth_rate := PackedFloat32Array()

var _world: WorldData
var _cursor := 0
var _per_tick: int
var _regrowth_per_day: float
var _compensation: float


func _init(world: WorldData, biomes: Biomes) -> void:
	_world = world
	var n := world.size()
	grass.resize(n)
	growth_rate.resize(n)
	_regrowth_per_day = Config.get_float("vegetation.grass_regrowth_per_day", 0.6)
	_compensation = maxf(Config.get_float("vegetation.compensatory_regrowth", 0.0), 0.0)
	var t_opt := Config.get_float("vegetation.optimal_temperature_c", 20.0)
	var t_tol := maxf(Config.get_float("vegetation.temperature_tolerance_c", 18.0), 0.1)
	var initial := Config.get_float("vegetation.initial_grass_fraction", 0.7)
	var fraction := clampf(Config.get_float("vegetation.tiles_updated_per_tick_fraction", 0.05), 0.001, 1.0)
	_per_tick = maxi(int(n * fraction), 1)

	for i in n:
		var base: float = biomes.grass_growth[world.biome[i]]
		var dt := (world.temperature[i] - t_opt) / t_tol
		var temp_factor := maxf(1.0 - dt * dt, 0.0)
		var hum_factor := 0.4 + 0.6 * world.humidity[i]
		var rate := base * temp_factor * hum_factor
		growth_rate[i] = rate
		grass[i] = initial * minf(rate * 2.0, 1.0)


## Advances regrowth for the next slice of tiles.
## [param day_fraction] is the fraction of a day that one tick represents.
func tick(day_fraction: float) -> void:
	var n := grass.size()
	# Each tile is visited once every (n / _per_tick) ticks, so it accumulates
	# that many ticks' worth of growth at once.
	var step := _regrowth_per_day * day_fraction * (float(n) / _per_tick)
	for k in _per_tick:
		var i := _cursor
		_cursor += 1
		if _cursor >= n:
			_cursor = 0
		var g := grass[i]
		if g < 1.0:
			grass[i] = minf(g + growth_rate[i] * step * (1.0 + _compensation * (1.0 - g)), 1.0)


## Eats up to [param amount] of grass from tile [param i]; returns what was eaten.
func eat(i: int, amount: float) -> float:
	var eaten := minf(grass[i], amount)
	grass[i] -= eaten
	return eaten


func total() -> float:
	var s := 0.0
	for g in grass:
		s += g
	return s
