class_name Animals
extends RefCounted
## Animals: needs, behaviour, movement, eating, reproduction and death.
##
## Every tick each animal updates its needs (energy, hydration, fatigue,
## health) and keeps doing its current action (moving, eating, drinking...).
## Every [code]decision_interval_ticks[/code] (staggered between animals) it
## re-decides what to do from its needs. Decisions are rule-based with
## genetic weights for now; milestone 5 adds a small evolving neural network.
##
## Diet (gene 0..100) sets how much energy it gets from plants vs meat;
## generalists get less from each (see [method _plant_efficiency]).
## Reproduction (gene 0..100) is the probability of looking for a mate
## instead of reproducing asexually; partners must be genetically close.
##
## Dead animals leave a corpse ([Corpses]).
##
## Storage: structure of arrays with a fixed capacity and a free list.
## A uniform spatial grid (rebuilt every tick) answers "who is near me".

enum Action { WANDER, SEEK_FOOD, EAT, SEEK_WATER, DRINK, SLEEP, SEEK_MATE }
const ACTION_NAMES := ["Wandering", "Looking for food", "Eating", "Going to water", "Drinking", "Sleeping", "Looking for a mate"]

enum Food { NONE, GRASS, PLANT, MEAT }

const G := AnimalGenome.COUNT
## Genes whose value costs energy every day.
const UPKEEP_GENES := [AnimalGenome.SPEED, AnimalGenome.SIGHT, AnimalGenome.NIGHT_VISION, AnimalGenome.DEFENSE, AnimalGenome.ATTACK]
enum Move { MOVING, ARRIVED, BLOCKED }
const NEIGHBORS_8 := [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(-1, 0), Vector2i(1, 0),
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]

signal animal_born(a: int)
signal animal_died(a: int, cause: String)

var genome_def: AnimalGenome
var species_keys: PackedStringArray = []
var species_names: PackedStringArray = []

# --- Per-animal state (index = slot) -----------------------------------------------
var capacity: int
var count := 0
var high_water := 0                       ## Slots >= this are all free.
var alive := PackedByteArray()
var uid := PackedInt64Array()             ## Unique id (never reused).
var species := PackedInt32Array()         ## Lineage: starting species it descends from.
var generation := PackedInt32Array()
var parent_a := PackedInt64Array()        ## uid of parents (-1 = none).
var parent_b := PackedInt64Array()
var children := PackedInt32Array()
var pos_x := PackedFloat32Array()
var pos_y := PackedFloat32Array()
var dir_x := PackedFloat32Array()
var dir_y := PackedFloat32Array()
var action := PackedByteArray()
var target_x := PackedFloat32Array()
var target_y := PackedFloat32Array()
var target_food := PackedByteArray()
var target_id := PackedInt32Array()       ## Mate slot when seeking a mate.
var energy := PackedFloat32Array()
var hydration := PackedFloat32Array()     ## 0..1
var fatigue := PackedFloat32Array()       ## 0..1+
var health := PackedFloat32Array()        ## 0..1
var sickness := PackedFloat32Array()      ## 0..1+
var age_days := PackedFloat32Array()
var cooldown_days := PackedFloat32Array()
var genes := PackedFloat32Array()         ## capacity * G floats.
## Daily upkeep of expensive traits per unit of size (cached at birth).
var upkeep := PackedFloat32Array()

# --- Stats ---------------------------------------------------------------------
var births := 0
var deaths := 0
var deaths_by_cause := {}

# --- Spatial grid ------------------------------------------------------------------
var _cell := 8
var _grid_w := 0
var _grid_h := 0
var _cell_start := PackedInt32Array()     ## Size grid cells + 1.
var _cell_items := PackedInt32Array()     ## Animal slots sorted by cell.
var _animal_cell := PackedInt32Array()

var _world: WorldData
var _biomes: Biomes
var _vegetation: Vegetation
var _plants: Plants
var _corpses: Corpses
var _rng := RandomNumberGenerator.new()
var _free := PackedInt32Array()
var _next_uid := 1
var _tick := 0
## Tiles to the nearest drinkable water tile (BFS over all tiles).
var _drink_distance := PackedInt32Array()

# Parameters (from config).
var _interval: int
var _basal: float
var _move_cost: float
var _wander_speed: float
var _reach: float
var _stop_eating: float
var _trait_cost := PackedFloat32Array()   ## Indexed by gene (0 = no cost).
var _cap_per_size: float
var _thirst: float
var _drink_rate: float
var _fatigue_rate: float
var _rest_rate: float
var _starve_dmg: float
var _dehyd_dmg: float
var _temp_dmg: float
var _sick_dmg: float
var _sick_recovery: float
var _heal: float
var _grass_bite: float
var _grass_energy: float
var _plant_bite: float
var _plant_energy: float
var _meat_bite: float
var _meat_energy: float
var _toxin_sickness: float
var _carrion_sickness: float
var _diet_exp: float
var _night_penalty: float
var _mating_fraction: float
var _offspring_cost: float
var _mating_cooldown: float
var _compat: float
var _newborn: float


func _init(world: WorldData, biomes: Biomes, vegetation: Vegetation, plants: Plants, corpses: Corpses) -> void:
	_world = world
	_biomes = biomes
	_vegetation = vegetation
	_plants = plants
	_corpses = corpses
	_rng.seed = world.world_seed + 606
	genome_def = AnimalGenome.new()
	_read_config()

	capacity = maxi(Config.get_int("animals.max_animals", 5000), 1)
	alive.resize(capacity)
	uid.resize(capacity)
	species.resize(capacity)
	generation.resize(capacity)
	parent_a.resize(capacity)
	parent_b.resize(capacity)
	children.resize(capacity)
	pos_x.resize(capacity)
	pos_y.resize(capacity)
	dir_x.resize(capacity)
	dir_y.resize(capacity)
	action.resize(capacity)
	target_x.resize(capacity)
	target_y.resize(capacity)
	target_food.resize(capacity)
	target_id.resize(capacity)
	energy.resize(capacity)
	hydration.resize(capacity)
	fatigue.resize(capacity)
	health.resize(capacity)
	sickness.resize(capacity)
	age_days.resize(capacity)
	cooldown_days.resize(capacity)
	genes.resize(capacity * G)
	upkeep.resize(capacity)
	_animal_cell.resize(capacity)
	_cell_items.resize(capacity)
	_free.resize(capacity)
	for k in capacity:
		_free[k] = capacity - 1 - k  # Pop from the end -> lowest slots first.

	_cell = maxi(Config.get_int("animals.grid_cell_tiles", 8), 1)
	_grid_w = int(ceil(float(world.width) / _cell))
	_grid_h = int(ceil(float(world.height) / _cell))
	_cell_start.resize(_grid_w * _grid_h + 1)
	_compute_drink_distance()


func _read_config() -> void:
	_interval = maxi(Config.get_int("animals.decision_interval_ticks", 10), 1)
	_basal = Config.get_float("animals.basal_metabolism_per_day", 0.25)
	_move_cost = Config.get_float("animals.move_cost_per_tile", 0.002)
	_wander_speed = Config.get_float("animals.wander_speed_fraction", 0.25)
	_reach = Config.get_float("animals.plant_reach_factor", 1.2)
	_stop_eating = Config.get_float("animals.stop_eating_bite_fraction", 0.25)
	_trait_cost.resize(G)
	var tc: Dictionary = Config.get_dict("animals.trait_cost_per_day")
	_trait_cost[AnimalGenome.SPEED] = float(tc.get("speed", 0.12))
	_trait_cost[AnimalGenome.SIGHT] = float(tc.get("sight", 0.06))
	_trait_cost[AnimalGenome.NIGHT_VISION] = float(tc.get("night_vision", 0.06))
	_trait_cost[AnimalGenome.DEFENSE] = float(tc.get("defense", 0.1))
	_trait_cost[AnimalGenome.ATTACK] = float(tc.get("attack", 0.1))
	_cap_per_size = Config.get_float("animals.energy_capacity_per_size", 2.0)
	_thirst = Config.get_float("animals.thirst_per_day", 1.5)
	_drink_rate = Config.get_float("animals.drink_per_second", 0.5)
	_fatigue_rate = Config.get_float("animals.fatigue_per_day", 1.3)
	_rest_rate = Config.get_float("animals.rest_per_day", 3.0)
	_starve_dmg = Config.get_float("animals.starvation_damage_per_day", 0.8)
	_dehyd_dmg = Config.get_float("animals.dehydration_damage_per_day", 1.2)
	_temp_dmg = Config.get_float("animals.temperature_damage_per_day", 0.5)
	_sick_dmg = Config.get_float("animals.sickness_damage_per_day", 0.6)
	_sick_recovery = Config.get_float("animals.sickness_recovery_per_day", 0.5)
	_heal = Config.get_float("animals.heal_per_day", 0.3)
	_grass_bite = Config.get_float("animals.grass_bite_per_second", 0.3)
	_grass_energy = Config.get_float("animals.grass_energy", 0.6)
	_plant_bite = Config.get_float("animals.plant_bite_per_second", 0.3)
	_plant_energy = Config.get_float("animals.plant_energy", 1.0)
	_meat_bite = Config.get_float("animals.meat_bite_per_second", 0.4)
	_meat_energy = Config.get_float("animals.meat_energy", 1.5)
	_toxin_sickness = Config.get_float("animals.toxin_sickness", 1.0)
	_carrion_sickness = Config.get_float("animals.carrion_sickness", 1.0)
	_diet_exp = Config.get_float("animals.diet_specialization_exponent", 0.8)
	_night_penalty = Config.get_float("animals.night_sight_penalty", 0.6)
	_mating_fraction = Config.get_float("animals.mating_energy_fraction", 0.6)
	_offspring_cost = Config.get_float("animals.offspring_cost_fraction", 0.4)
	_mating_cooldown = Config.get_float("animals.mating_cooldown_days", 2.0)
	_compat = Config.get_float("animals.compatibility_threshold", 0.18)
	_newborn = Config.get_float("animals.newborn_size_fraction", 0.4)


# ==== Setup ==========================================================================

## Places the starting species defined in the config.
func populate() -> void:
	var defs: Dictionary = Config.get_dict("animals.species")
	var s_index := 0
	for key in defs:
		var sd: Dictionary = defs[key]
		species_keys.append(str(key))
		species_names.append(str(sd.get("name", str(key).capitalize())))
		var genome := genome_def.from_dict(sd.get("genes", {}))
		var wanted := int(sd.get("count", 0))
		# Each species starts in a few herds around suitable spots.
		var placed := 0
		var attempts := 0
		var herd_center := Vector2(-1, -1)
		var herd_left := 0
		var fails := 0
		while placed < wanted and attempts < wanted * 60:
			attempts += 1
			if herd_left <= 0 or fails > 30:
				herd_center = _random_suitable_spot(genome)
				if herd_center.x < 0:
					break
				herd_left = 12
				fails = 0
			var p := herd_center + Vector2(_rng.randf_range(-4, 4), _rng.randf_range(-4, 4))
			if not _walkable_at(genome, 0, p):
				fails += 1
				continue
			herd_left -= 1
			var a := spawn(p, s_index, genome, 0, 0, -1, -1, 0.0)
			if a < 0:
				break
			var cap := _capacity_of(a)
			energy[a] = cap * _rng.randf_range(0.5, 0.9)
			age_days[a] = genome[AnimalGenome.MATURITY_DAYS] * _rng.randf_range(0.8, 3.0)
			cooldown_days[a] = _rng.randf_range(0.0, _mating_cooldown)
			placed += 1
		s_index += 1


func _random_suitable_spot(genome: PackedFloat32Array) -> Vector2:
	for _i in 400:
		var t := _rng.randi_range(0, _world.size() - 1)
		var p := Vector2(t % _world.width + 0.5, t / _world.width + 0.5)
		if not _walkable_at(genome, 0, p):
			continue
		var dt := absf(_world.temperature[t] - genome[AnimalGenome.TEMP_OPTIMUM])
		if dt > genome[AnimalGenome.TEMP_TOLERANCE] * 0.7:
			continue
		if _drink_distance[t] > 12:
			continue
		return p
	return Vector2(-1, -1)


## Creates an animal. Returns its slot or -1 if the population is full.
func spawn(p: Vector2, species_id: int, src: PackedFloat32Array, offset: int, gen: int, pa: int, pb: int, start_energy: float) -> int:
	if _free.is_empty():
		return -1
	var a := _free[_free.size() - 1]
	_free.resize(_free.size() - 1)
	high_water = maxi(high_water, a + 1)
	alive[a] = 1
	uid[a] = _next_uid
	_next_uid += 1
	species[a] = species_id
	generation[a] = gen
	parent_a[a] = pa
	parent_b[a] = pb
	children[a] = 0
	pos_x[a] = p.x
	pos_y[a] = p.y
	var ang := _rng.randf() * TAU
	dir_x[a] = cos(ang)
	dir_y[a] = sin(ang)
	action[a] = Action.WANDER
	target_food[a] = Food.NONE
	target_id[a] = -1
	var base := a * G
	for g in G:
		genes[base + g] = src[offset + g]
	var cost := 0.0
	for g in UPKEEP_GENES:
		cost += _trait_cost[g] * genome_def.normalized(g, genes[base + g])
	upkeep[a] = cost
	energy[a] = start_energy
	hydration[a] = 1.0
	fatigue[a] = 0.2
	health[a] = 1.0
	sickness[a] = 0.0
	age_days[a] = 0.0
	cooldown_days[a] = _mating_cooldown
	count += 1
	births += 1
	animal_born.emit(a)
	return a


func kill(a: int, cause: String) -> void:
	if alive[a] == 0:
		return
	alive[a] = 0
	_corpses.add(_world.index_at(Vector2(pos_x[a], pos_y[a])), size_of(a))
	_free.append(a)
	count -= 1
	deaths += 1
	deaths_by_cause[cause] = int(deaths_by_cause.get(cause, 0)) + 1
	animal_died.emit(a, cause)


## Removes an animal without leaving a corpse (user "delete" action).
func remove(a: int) -> void:
	if alive[a] == 0:
		return
	alive[a] = 0
	_free.append(a)
	count -= 1
	animal_died.emit(a, "removed")


# ==== Derived values =====================================================================

## Current body size: newborns start small and grow until maturity.
func size_of(a: int) -> float:
	var base := a * G
	var mat := maxf(genes[base + AnimalGenome.MATURITY_DAYS], 0.01)
	var grow := clampf(age_days[a] / mat, 0.0, 1.0)
	return genes[base + AnimalGenome.SIZE] * lerpf(_newborn, 1.0, grow)


func _capacity_of(a: int) -> float:
	return _cap_per_size * size_of(a)


func is_mature(a: int) -> bool:
	return age_days[a] >= genes[a * G + AnimalGenome.MATURITY_DAYS]


func is_nocturnal(a: int) -> bool:
	return genes[a * G + AnimalGenome.NIGHT_VISION] > 0.5


## Energy obtained per unit of plant food: 1 for a pure herbivore, falling
## for omnivores and carnivores (specialists beat generalists).
func _plant_efficiency(base: int) -> float:
	var d := genes[base + AnimalGenome.DIET] / 100.0
	return pow(1.0 - d, _diet_exp)


func _meat_efficiency(base: int) -> float:
	var d := genes[base + AnimalGenome.DIET] / 100.0
	return pow(d, _diet_exp)


## Fraction of plant [param p]'s biomass that animal [param a] can reach:
## small animals cannot browse tall trees, which gives big herbivores a niche.
func _reach_fraction(a: int, p: int) -> float:
	var plant_size := _plants.growth[p] * _plants.gene(p, PlantGenome.ADULT_SIZE)
	return clampf(size_of(a) / maxf(plant_size * _reach, 0.01), 0.1, 1.0)


## Food an animal can take per second: bigger mouths eat faster.
func _bite(a: int, base_rate: float) -> float:
	return base_rate * pow(size_of(a), 0.75)


func _sight(a: int, daylight: float) -> float:
	var base := a * G
	var night := 1.0 - daylight
	var penalty := _night_penalty * night * (1.0 - genes[base + AnimalGenome.NIGHT_VISION])
	return genes[base + AnimalGenome.SIGHT] * (1.0 - penalty)


## Can an animal with this genome stand on position [param p]?
func _walkable_at(src: PackedFloat32Array, offset: int, p: Vector2) -> bool:
	if p.x < 0.0 or p.y < 0.0 or p.x >= _world.width or p.y >= _world.height:
		return false
	var b := _world.biome[_world.index_at(p)]
	var habitat := src[offset + AnimalGenome.HABITAT]
	if b == Biomes.DEEP_WATER:
		return habitat > 0.6
	if _biomes.is_land[b] == 1:
		return habitat < 0.85
	return true  # Shallow water and rivers: everyone can wade or swim.


## Speed multiplier for the terrain at [param t] for animal [param a].
func _terrain_factor(base: int, t: int) -> float:
	var b := _world.biome[t]
	var habitat := genes[base + AnimalGenome.HABITAT]
	if _biomes.is_land[b] == 1:
		return lerpf(1.0, 0.3, clampf((habitat - 0.5) * 2.0, 0.0, 1.0)) / _biomes.move_cost[b]
	# Water: aquatic animals swim fast, land animals wade slowly.
	return lerpf(0.35, 1.5, habitat)


# ==== Simulation ========================================================================

func tick(dt_s: float, day_fraction: float, daylight: float) -> void:
	_tick += 1
	_rebuild_grid()
	var slot := _tick % _interval
	for a in high_water:
		if alive[a] == 0:
			continue
		if not _update_needs(a, day_fraction, daylight):
			continue
		if a % _interval == slot:
			_decide(a, daylight)
		_act(a, dt_s)
	# Shrink high_water past trailing free slots.
	while high_water > 0 and alive[high_water - 1] == 0:
		high_water -= 1


## Updates needs and health. Returns false if the animal died.
func _update_needs(a: int, dt: float, daylight: float) -> bool:
	var base := a * G
	var size := size_of(a)
	var cap := _cap_per_size * size

	# Metabolism: basal (grows sub-linearly with size) plus the upkeep of
	# expensive traits (normalized gene value * cost).
	energy[a] -= (_basal * pow(size, 0.75) + upkeep[a] * size) * dt
	hydration[a] -= _thirst * dt
	if action[a] == Action.SLEEP:
		fatigue[a] = maxf(fatigue[a] - _rest_rate * dt, 0.0)
	else:
		fatigue[a] += _fatigue_rate * dt

	# Temperature stress outside the tolerance range.
	var t := _world.index_at(Vector2(pos_x[a], pos_y[a]))
	var excess := absf(_world.temperature[t] - genes[base + AnimalGenome.TEMP_OPTIMUM]) - genes[base + AnimalGenome.TEMP_TOLERANCE]
	if excess > 0.0:
		health[a] -= _temp_dmg * (excess / 10.0) * dt

	if energy[a] <= 0.0:
		energy[a] = 0.0
		health[a] -= _starve_dmg * dt
	if hydration[a] <= 0.0:
		hydration[a] = 0.0
		health[a] -= _dehyd_dmg * dt
	if sickness[a] > 0.0:
		health[a] -= _sick_dmg * minf(sickness[a], 1.0) * dt
		sickness[a] = maxf(sickness[a] - _sick_recovery * (0.5 + genes[base + AnimalGenome.TOXIN_RESISTANCE]) * dt, 0.0)
	elif energy[a] > cap * 0.3 and hydration[a] > 0.3:
		health[a] = minf(health[a] + _heal * dt, 1.0)

	age_days[a] += dt
	cooldown_days[a] -= dt

	if health[a] <= 0.0:
		var cause := "starvation" if energy[a] <= 0.0 else ("thirst" if hydration[a] <= 0.0 else ("sickness" if sickness[a] > 0.0 else "climate"))
		kill(a, cause)
		return false
	if age_days[a] >= genes[base + AnimalGenome.LIFESPAN_DAYS]:
		kill(a, "old age")
		return false
	return true


func _decide(a: int, daylight: float) -> void:
	var cap := _capacity_of(a)
	var hunger := 1.0 - energy[a] / maxf(cap, 0.001)
	var thirst := 1.0 - hydration[a]
	var rest_time := (daylight > 0.5) if is_nocturnal(a) else (daylight < 0.3)
	var sleepy := fatigue[a] + (0.35 if rest_time else 0.0)

	# Keep sleeping unless something is urgent.
	if action[a] == Action.SLEEP and fatigue[a] > 0.05 and hunger < 0.85 and thirst < 0.85:
		return
	# Do not interrupt eating/drinking/courting that is going fine.
	if action[a] == Action.EAT and hunger > 0.05 and thirst < 0.7:
		return
	if action[a] == Action.DRINK and thirst > 0.02:
		return

	var wants_mate := is_mature(a) and cooldown_days[a] <= 0.0 and energy[a] >= _mating_fraction * cap and hydration[a] > 0.4 and health[a] > 0.6
	var best := Action.WANDER
	var best_score := 0.15
	if thirst > 0.35 and thirst * 1.2 > best_score:
		best = Action.SEEK_WATER
		best_score = thirst * 1.2
	if hunger > 0.3 and hunger > best_score:
		best = Action.SEEK_FOOD
		best_score = hunger
	if sleepy > 0.8 and sleepy * 0.9 > best_score:
		best = Action.SLEEP
		best_score = sleepy * 0.9
	if wants_mate and 0.55 > best_score:
		best = Action.SEEK_MATE
		best_score = 0.55

	match best:
		Action.SEEK_WATER:
			action[a] = Action.SEEK_WATER
		Action.SEEK_FOOD:
			if not _find_food(a, daylight):
				_start_wander(a)
		Action.SLEEP:
			action[a] = Action.SLEEP
		Action.SEEK_MATE:
			_try_reproduce(a, daylight)
		_:
			if action[a] != Action.WANDER:
				_start_wander(a)


func _start_wander(a: int) -> void:
	action[a] = Action.WANDER
	var ang := _rng.randf() * TAU
	dir_x[a] = cos(ang)
	dir_y[a] = sin(ang)


## Looks for the most rewarding food within sight. Sets the target and
## returns true if something was found.
func _find_food(a: int, daylight: float) -> bool:
	var base := a * G
	var eff_p := _plant_efficiency(base)
	var eff_m := _meat_efficiency(base)
	var tox_res := genes[base + AnimalGenome.TOXIN_RESISTANCE]
	var carrion := genes[base + AnimalGenome.CARRION_TOLERANCE]
	var r := int(_sight(a, daylight))
	var stride := 2 if r > 6 else 1
	var cx := int(pos_x[a])
	var cy := int(pos_y[a])
	var w := _world.width
	var grass := _vegetation.grass
	var tile_plant := _plants.tile_plant
	var tile_corpse := _corpses.tile_corpse
	var biome := _world.biome

	var best_score := 0.0
	var best_t := -1
	var best_food := Food.NONE
	var offset_y := _rng.randi_range(0, stride - 1)
	var offset_x := _rng.randi_range(0, stride - 1)
	for dy in range(-r + offset_y, r + 1, stride):
		var y := cy + dy
		if y < 0 or y >= _world.height:
			continue
		for dx in range(-r + offset_x, r + 1, stride):
			var x := cx + dx
			if x < 0 or x >= w:
				continue
			var t := y * w + x
			if biome[t] == Biomes.DEEP_WATER and genes[base + AnimalGenome.HABITAT] <= 0.6:
				continue
			var dist := sqrt(float(dx * dx + dy * dy))
			if dist > r:
				continue
			var falloff := 1.0 / (1.0 + dist * 0.3)
			if eff_p > 0.05:
				var g := grass[t]
				if g > 0.25:
					var s := g * _grass_energy * eff_p * falloff
					if s > best_score:
						best_score = s
						best_t = t
						best_food = Food.GRASS
				var p := tile_plant[t]
				if p >= 0:
					var tox := _plants.gene(p, PlantGenome.TOXICITY)
					var biomass := _plants.growth[p] * _plants.gene(p, PlantGenome.ADULT_SIZE)
					var s2 := biomass * _reach_fraction(a, p) * _plant_energy * eff_p * (1.0 - tox * (1.0 - tox_res)) * falloff
					if s2 > best_score:
						best_score = s2
						best_t = t
						best_food = Food.PLANT
			if eff_m > 0.05:
				var c := tile_corpse[t]
				if c >= 0:
					var rot_factor := carrion if _corpses.is_rotten(c) else 1.0
					var s3 := minf(_corpses.meat[c], 1.0) * _meat_energy * eff_m * rot_factor * falloff * 1.5
					if s3 > best_score:
						best_score = s3
						best_t = t
						best_food = Food.MEAT
	if best_t < 0:
		return false
	action[a] = Action.SEEK_FOOD
	target_food[a] = best_food
	target_x[a] = best_t % w + 0.5
	target_y[a] = best_t / w + 0.5
	return true


func _try_reproduce(a: int, daylight: float) -> void:
	var base := a * G
	var sexual_prob := genes[base + AnimalGenome.REPRODUCTION] / 100.0
	if _rng.randf() < sexual_prob:
		var mate := _find_mate(a, daylight)
		if mate >= 0:
			action[a] = Action.SEEK_MATE
			target_id[a] = mate
			return
		# No partner around: mostly-sexual animals rarely clone themselves.
		if _rng.randf() < sexual_prob:
			_start_wander(a)
			return
	_reproduce(a, -1)


func _find_mate(a: int, daylight: float) -> int:
	var r := _sight(a, daylight)
	var best := -1
	var best_d := INF
	var p := Vector2(pos_x[a], pos_y[a])
	for b in query(p, r):
		if b == a or not _wants_mate_passive(b):
			continue
		if genome_def.distance(genes, a * G, b * G) > _compat:
			continue
		var d := p.distance_squared_to(Vector2(pos_x[b], pos_y[b]))
		if d < best_d:
			best_d = d
			best = b
	return best


## Would animal [param b] accept mating right now?
func _wants_mate_passive(b: int) -> bool:
	return is_mature(b) and cooldown_days[b] <= 0.0 and energy[b] >= _mating_fraction * 0.8 * _capacity_of(b) and action[b] != Action.SLEEP


## Produces offspring of [param a] (and [param b] if >= 0, sexual).
func _reproduce(a: int, b: int) -> void:
	var base := a * G
	var litter := maxi(int(round(genes[base + AnimalGenome.LITTER_SIZE])), 1)
	var cost := _offspring_cost * _capacity_of(a)
	if b >= 0:
		cost *= 0.5
		energy[b] -= _offspring_cost * _capacity_of(b) * 0.5
		cooldown_days[b] = _mating_cooldown
		children[b] += litter
	energy[a] -= cost
	cooldown_days[a] = _mating_cooldown
	children[a] += litter
	var total := cost * (2.0 if b >= 0 else 1.0) * 0.9
	var gen := generation[a] + 1
	if b >= 0:
		gen = maxi(generation[a], generation[b]) + 1
	var p := Vector2(pos_x[a], pos_y[a])
	for _k in litter:
		var child: PackedFloat32Array
		if b >= 0:
			child = genome_def.crossover(genes, base, b * G, _rng)
		else:
			child = genome_def.mutated(genes, base, _rng)
		var cp := p + Vector2(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.6, 0.6))
		if not _walkable_at(child, 0, cp):
			cp = p
		var c := spawn(cp, species[a], child, 0, gen, uid[a], uid[b] if b >= 0 else -1, total / litter)
		if c < 0:
			break
	_start_wander(a)


# ---- Acting ---------------------------------------------------------------------------

func _act(a: int, dt_s: float) -> void:
	match action[a]:
		Action.WANDER:
			_wander(a, dt_s)
		Action.SEEK_FOOD:
			if _move_towards(a, Vector2(target_x[a], target_y[a]), dt_s, 0.5) == Move.ARRIVED:
				action[a] = Action.EAT
		Action.EAT:
			_eat(a, dt_s)
		Action.SEEK_WATER:
			_seek_water(a, dt_s)
		Action.DRINK:
			hydration[a] = minf(hydration[a] + _drink_rate * dt_s, 1.0)
			if hydration[a] >= 0.98:
				_start_wander(a)
		Action.SLEEP:
			pass
		Action.SEEK_MATE:
			_seek_mate(a, dt_s)


func _wander(a: int, dt_s: float) -> void:
	# Smooth random walk: small random turns.
	var ang := atan2(dir_y[a], dir_x[a]) + _rng.randfn(0.0, 0.6) * dt_s * 3.0
	dir_x[a] = cos(ang)
	dir_y[a] = sin(ang)
	var target := Vector2(pos_x[a], pos_y[a]) + Vector2(dir_x[a], dir_y[a])
	if _move_towards(a, target, dt_s * _wander_speed, 0.0, true) == Move.BLOCKED:
		_start_wander(a)


## Moves towards [param target] and reports whether it is still moving, has
## arrived (within [param arrive] tiles) or is blocked by terrain.
## [param keep_dir]: when false, the facing direction follows the movement.
func _move_towards(a: int, target: Vector2, dt_s: float, arrive: float, keep_dir: bool = false) -> Move:
	var base := a * G
	var p := Vector2(pos_x[a], pos_y[a])
	var to := target - p
	var dist := to.length()
	if dist <= arrive:
		return Move.ARRIVED
	var t := _world.index_at(p)
	var speed := genes[base + AnimalGenome.SPEED] * _terrain_factor(base, t) * (0.5 + 0.5 * health[a])
	var step := minf(speed * dt_s, dist)
	var dir := to / dist
	var np := p + dir * step
	if not _walkable_at(genes, base, np):
		# Try sliding along one axis.
		var alt := Vector2(p.x + dir.x * step, p.y)
		if not _walkable_at(genes, base, alt):
			alt = Vector2(p.x, p.y + dir.y * step)
			if not _walkable_at(genes, base, alt):
				if action[a] != Action.WANDER:
					_start_wander(a)
				return Move.BLOCKED
		np = alt
	pos_x[a] = np.x
	pos_y[a] = np.y
	if not keep_dir:
		dir_x[a] = dir.x
		dir_y[a] = dir.y
	energy[a] -= _move_cost * step * size_of(a)
	return Move.ARRIVED if (target - np).length() <= arrive else Move.MOVING


func _eat(a: int, dt_s: float) -> void:
	var base := a * G
	var t := _world.index_at(Vector2(pos_x[a], pos_y[a]))
	var cap := _capacity_of(a)
	var gained := 0.0
	var wanted := 0.0
	var eaten := 0.0
	match target_food[a]:
		Food.GRASS:
			wanted = _bite(a, _grass_bite) * dt_s
			eaten = _vegetation.eat(t, wanted)
			gained = eaten * _grass_energy * _plant_efficiency(base)
		Food.PLANT:
			var p := _plants.tile_plant[t]
			if p >= 0:
				var tox := _plants.gene(p, PlantGenome.TOXICITY)
				wanted = _bite(a, _plant_bite) * dt_s
				# Only the reachable part of the plant can be eaten.
				var reachable := _plants.growth[p] * _plants.gene(p, PlantGenome.ADULT_SIZE) * _reach_fraction(a, p)
				eaten = _plants.graze(p, minf(wanted, reachable))
				gained = eaten * _plant_energy * _plant_efficiency(base)
				sickness[a] += eaten * tox * (1.0 - genes[base + AnimalGenome.TOXIN_RESISTANCE]) * _toxin_sickness
		Food.MEAT:
			var c := _corpses.tile_corpse[t]
			if c >= 0:
				var rotten := _corpses.is_rotten(c)
				wanted = _bite(a, _meat_bite) * dt_s
				eaten = _corpses.eat(c, wanted)
				gained = eaten * _meat_energy * _meat_efficiency(base)
				if rotten:
					sickness[a] += eaten * (1.0 - genes[base + AnimalGenome.CARRION_TOLERANCE]) * _carrion_sickness
	energy[a] = minf(energy[a] + gained, cap)
	# Done when full, or when the food is running out: without this check an
	# animal would stay forever on an empty tile nibbling the regrowth.
	if energy[a] >= cap * 0.95 or wanted <= 0.0 or eaten < wanted * _stop_eating:
		_start_wander(a)


func _seek_water(a: int, dt_s: float) -> void:
	var p := Vector2(pos_x[a], pos_y[a])
	var t := _world.index_at(p)
	if _drink_distance[t] <= 1:
		action[a] = Action.DRINK
		return
	# Walk down the distance-to-drinkable-water field.
	var x := t % _world.width
	var y := t / _world.width
	var best := Vector2i(-1, -1)
	var best_d := _drink_distance[t]
	for off: Vector2i in NEIGHBORS_8:
		var nx := x + off.x
		var ny := y + off.y
		if not _world.in_bounds(nx, ny):
			continue
		var d := _drink_distance[ny * _world.width + nx]
		if d >= 0 and d < best_d:
			best_d = d
			best = Vector2i(nx, ny)
	if best.x < 0:
		_start_wander(a)
		return
	_move_towards(a, Vector2(best.x + 0.5, best.y + 0.5), dt_s, 0.1)


func _seek_mate(a: int, dt_s: float) -> void:
	var b := target_id[a]
	if b < 0 or alive[b] == 0 or not _wants_mate_passive(b):
		_start_wander(a)
		return
	var bp := Vector2(pos_x[b], pos_y[b])
	if _move_towards(a, bp, dt_s, 0.8) == Move.ARRIVED:
		_reproduce(a, b)


# ==== Spatial grid ======================================================================

func _rebuild_grid() -> void:
	var cells := _grid_w * _grid_h
	_cell_start.fill(0)
	for a in high_water:
		if alive[a] == 0:
			_animal_cell[a] = -1
			continue
		var cx := clampi(int(pos_x[a]) / _cell, 0, _grid_w - 1)
		var cy := clampi(int(pos_y[a]) / _cell, 0, _grid_h - 1)
		var c := cy * _grid_w + cx
		_animal_cell[a] = c
		_cell_start[c + 1] += 1
	for c in cells:
		_cell_start[c + 1] += _cell_start[c]
	var fill := _cell_start.duplicate()
	for a in high_water:
		var c := _animal_cell[a]
		if c < 0:
			continue
		_cell_items[fill[c]] = a
		fill[c] += 1


## Slots of the animals within [param radius] tiles of [param p].
func query(p: Vector2, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var r2 := radius * radius
	var x0 := clampi(int((p.x - radius) / _cell), 0, _grid_w - 1)
	var x1 := clampi(int((p.x + radius) / _cell), 0, _grid_w - 1)
	var y0 := clampi(int((p.y - radius) / _cell), 0, _grid_h - 1)
	var y1 := clampi(int((p.y + radius) / _cell), 0, _grid_h - 1)
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var c := cy * _grid_w + cx
			for k in range(_cell_start[c], _cell_start[c + 1]):
				var a := _cell_items[k]
				if alive[a] == 1 and p.distance_squared_to(Vector2(pos_x[a], pos_y[a])) <= r2:
					out.append(a)
	return out


## Closest animal to [param p] within [param radius], or -1.
func nearest(p: Vector2, radius: float) -> int:
	var best := -1
	var best_d := INF
	for a in query(p, radius):
		var d := p.distance_squared_to(Vector2(pos_x[a], pos_y[a]))
		if d < best_d:
			best_d = d
			best = a
	return best


func _compute_drink_distance() -> void:
	var n := _world.size()
	_drink_distance.resize(n)
	_drink_distance.fill(-1)
	var queue := PackedInt32Array()
	for t in n:
		if _biomes.drinkable[_world.biome[t]] == 1:
			_drink_distance[t] = 0
			queue.append(t)
	var head := 0
	var w := _world.width
	while head < queue.size():
		var c := queue[head]
		head += 1
		var cx := c % w
		var cy := c / w
		for off: Vector2i in NEIGHBORS_8:
			var nx := cx + off.x
			var ny := cy + off.y
			if not _world.in_bounds(nx, ny):
				continue
			var nb := ny * w + nx
			if _drink_distance[nb] == -1:
				_drink_distance[nb] = _drink_distance[c] + 1
				queue.append(nb)


# ==== Stats and inspection ==============================================================

func count_by_species() -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(species_names.size())
	for a in high_water:
		if alive[a] == 1:
			out[species[a]] += 1
	return out


func mean_gene(g: int, species_id: int = -1) -> float:
	var sum := 0.0
	var n := 0
	for a in high_water:
		if alive[a] == 1 and (species_id < 0 or species[a] == species_id):
			sum += genes[a * G + g]
			n += 1
	return sum / n if n > 0 else 0.0


func gene(a: int, g: int) -> float:
	return genes[a * G + g]


func describe(a: int) -> String:
	var base := a * G
	var cap := _capacity_of(a)
	return "%s #%d  (gen %d, %s)\n%s\nAge: %.1f / %.0f days%s\nEnergy: %d %%  Water: %d %%  Health: %d %%\nFatigue: %d %%  Sickness: %d %%\nDiet: %d  Reproduction: %d  Size: %.2f\nSpeed: %.1f  Sight: %.1f  Night vision: %.2f\nTemp: %.0f ±%.0f °C  Toxin res.: %.2f  Carrion tol.: %.2f\nLitter: %d  Children: %d  Mutation: %.2f" % [
		species_names[species[a]], uid[a], generation[a], "nocturnal" if is_nocturnal(a) else "diurnal",
		ACTION_NAMES[action[a]],
		age_days[a], genes[base + AnimalGenome.LIFESPAN_DAYS], "" if is_mature(a) else " (young)",
		int(100.0 * energy[a] / maxf(cap, 0.001)), int(hydration[a] * 100.0), int(health[a] * 100.0),
		int(minf(fatigue[a], 1.0) * 100.0), int(minf(sickness[a], 1.0) * 100.0),
		int(genes[base + AnimalGenome.DIET]), int(genes[base + AnimalGenome.REPRODUCTION]), genes[base + AnimalGenome.SIZE],
		genes[base + AnimalGenome.SPEED], genes[base + AnimalGenome.SIGHT], genes[base + AnimalGenome.NIGHT_VISION],
		genes[base + AnimalGenome.TEMP_OPTIMUM], genes[base + AnimalGenome.TEMP_TOLERANCE],
		genes[base + AnimalGenome.TOXIN_RESISTANCE], genes[base + AnimalGenome.CARRION_TOLERANCE],
		int(round(genes[base + AnimalGenome.LITTER_SIZE])), children[a], genes[base + AnimalGenome.MUTATION_RATE],
	]
