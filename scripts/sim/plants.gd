class_name Plants
extends RefCounted
## Evolving plants (trees, bushes...) and their seeds.
##
## Life cycle of a plant:
##   - It photosynthesises: energy gain depends on how well the tile's
##     temperature and humidity fit its tolerances. Wide tolerances survive
##     in more places but produce less (generalist trade-off).
##   - Taller neighbours shade it (local competition), so being big pays off
##     even though it costs more maintenance.
##   - It pays maintenance, more if it is toxic. Toxicity also slows growth.
##   - It grows towards its adult size; adults release seeds when they have
##     spare energy. Seeds per release depend on the energy budget and on
##     seed weight (heavier seeds cost more each).
##   - Animals eat its leaves, never the plant itself. Leaves work like grass,
##     but along the plant's height: they are stripped from the bottom up, so
##     an animal only reaches the leaves below its own height, and they regrow
##     (faster when the plant is bare). A bare plant photosynthesises less.
##   - It dies of old age or starvation.
##
## Seeds fly with the wind: light seeds fall slowly and drift far, heavy seeds
## drop close. When a seed lands on a free land tile it may germinate; the
## chance depends on how well the tile suits its genes and on its weight
## (heavier seeds carry more reserves).
##
## Reproduction is asexual with mutations (pollination is on the roadmap).
##
## Storage: structure of arrays with a fixed capacity. Plants use a free list
## of slots; seeds in flight are a dense list (removed by swapping with the
## last one). At most one evolving plant per tile.

signal plant_born(p: int)
signal plant_died(p: int)

const G := PlantGenome.COUNT

var genome_def: PlantGenome
var kind_keys: PackedStringArray = []
var kind_names: PackedStringArray = []

# --- Plants (index = slot) -----------------------------------------------------
var capacity: int
var count := 0
var alive := PackedByteArray()
var tile := PackedInt32Array()          ## Tile index where the plant grows.
var kind := PackedInt32Array()          ## Starting kind it descends from (lineage).
var energy := PackedFloat32Array()
var growth := PackedFloat32Array()      ## 0..1 of adult size.
## 0..1: leaves left. Eaten from the bottom up: the lowest (1 - leaves) of the
## plant's height is bare.
var leaves := PackedFloat32Array()
var age_days := PackedFloat32Array()
var starving_days := PackedFloat32Array()
var cooldown_days := PackedFloat32Array()
var generation := PackedInt32Array()
var genes := PackedFloat32Array()       ## capacity * G floats.
## Tile index -> plant slot, or -1.
var tile_plant := PackedInt32Array()

# --- Seeds in flight (dense, 0..seed_count-1) ---------------------------------------
var seed_capacity: int
var seed_count := 0
var seed_pos_x := PackedFloat32Array()
var seed_pos_y := PackedFloat32Array()
var seed_height := PackedFloat32Array()
var seed_age := PackedFloat32Array()
var seed_kind := PackedInt32Array()
var seed_generation := PackedInt32Array()
var seed_genes := PackedFloat32Array()  ## seed_capacity * G floats.

# --- Stats ----------------------------------------------------------------------
var births := 0
var deaths := 0
## Deaths by cause, for balance stats: old age and starvation.
var deaths_old_age := 0
var deaths_starved := 0
var seeds_released := 0

var _world: WorldData
var _wind: Wind
var _biomes: Biomes
var _rng := RandomNumberGenerator.new()
var _free := PackedInt32Array()
var _cursor := 0
var _per_tick: int

# Parameters (from config).
var _photo: float
var _maintenance: float
var _max_energy: float
var _start_energy: float
var _tox_cost: float
var _tox_growth: float
var _tol_cost: float
var _crowding: float
var _seed_cost: float
var _repro_threshold: float
var _repro_cooldown: float
var _starvation: float
var _germ_base: float
var _germ_heavy: float
var _release_height: float
var _fall_speed: float
var _wind_carry: float
var _max_flight: float
var _leaf_regrowth: float
var _leaf_compensation: float
var _bare_photo: float


func _init(world: WorldData, wind: Wind, biomes: Biomes) -> void:
	_world = world
	_wind = wind
	_biomes = biomes
	_rng.seed = world.world_seed + 505
	genome_def = PlantGenome.new()

	capacity = maxi(Config.get_int("plants.max_plants", 6000), 1)
	seed_capacity = maxi(Config.get_int("plants.max_seeds", 4000), 1)
	_per_tick = maxi(int(capacity * clampf(Config.get_float("plants.updates_per_tick_fraction", 0.1), 0.001, 1.0)), 1)
	_photo = Config.get_float("plants.photosynthesis_per_day", 1.2)
	_maintenance = Config.get_float("plants.maintenance_per_day", 0.35)
	_max_energy = Config.get_float("plants.max_energy", 3.0)
	_start_energy = Config.get_float("plants.starting_energy", 0.6)
	_tox_cost = Config.get_float("plants.toxicity_energy_cost", 0.6)
	_tox_growth = Config.get_float("plants.toxicity_growth_penalty", 0.5)
	_tol_cost = Config.get_float("plants.tolerance_cost", 0.35)
	_crowding = Config.get_float("plants.crowding_strength", 0.6)
	_seed_cost = Config.get_float("plants.seed_energy_cost", 0.12)
	_repro_threshold = Config.get_float("plants.reproduction_energy_threshold", 1.2)
	_repro_cooldown = Config.get_float("plants.reproduction_cooldown_days", 1.0)
	_starvation = Config.get_float("plants.starvation_days", 3.0)
	_germ_base = Config.get_float("plants.germination_base", 0.55)
	_germ_heavy = Config.get_float("plants.germination_heavy_bonus", 0.6)
	_release_height = Config.get_float("plants.seed_release_height", 1.5)
	_fall_speed = Config.get_float("plants.seed_fall_speed", 0.5)
	_wind_carry = Config.get_float("plants.seed_wind_carry", 2.5)
	_max_flight = Config.get_float("plants.seed_max_flight_seconds", 30.0)
	_leaf_regrowth = Config.get_float("plants.leaf_regrowth_per_day", 0.07)
	_leaf_compensation = maxf(Config.get_float("plants.leaf_compensatory_regrowth", 4.0), 0.0)
	_bare_photo = clampf(Config.get_float("plants.bare_photosynthesis", 0.3), 0.0, 1.0)

	alive.resize(capacity)
	tile.resize(capacity)
	kind.resize(capacity)
	energy.resize(capacity)
	growth.resize(capacity)
	leaves.resize(capacity)
	age_days.resize(capacity)
	starving_days.resize(capacity)
	cooldown_days.resize(capacity)
	generation.resize(capacity)
	genes.resize(capacity * G)
	tile_plant.resize(world.size())
	tile_plant.fill(-1)
	_free.resize(capacity)
	for k in capacity:
		_free[k] = capacity - 1 - k

	seed_pos_x.resize(seed_capacity)
	seed_pos_y.resize(seed_capacity)
	seed_height.resize(seed_capacity)
	seed_age.resize(seed_capacity)
	seed_kind.resize(seed_capacity)
	seed_generation.resize(seed_capacity)
	seed_genes.resize(seed_capacity * G)


## Places the initial plants of every kind defined in the config.
func populate(total: int) -> void:
	var kinds: Dictionary = Config.get_dict("plants.kinds")
	var share_sum := 0.0
	for key in kinds:
		share_sum += float((kinds[key] as Dictionary).get("share", 1.0))
	var k_index := 0
	for key in kinds:
		var kd: Dictionary = kinds[key]
		kind_keys.append(str(key))
		kind_names.append(str(kd.get("name", str(key).capitalize())))
		var genome := genome_def.from_dict(kd.get("genes", {}))
		var wanted := int(round(total * float(kd.get("share", 1.0)) / maxf(share_sum, 0.0001)))
		var placed := 0
		var attempts := 0
		while placed < wanted and attempts < wanted * 40:
			attempts += 1
			var t := _rng.randi_range(0, _world.size() - 1)
			if tile_plant[t] != -1 or _biomes.is_land[_world.biome[t]] == 0:
				continue
			if suitability(genome, 0, t) < 0.4:
				continue
			var p := spawn(t, k_index, genome, 0, 0)
			if p < 0:
				break
			# Start at random ages so the population is not synchronised.
			growth[p] = _rng.randf_range(0.2, 1.0)
			age_days[p] = genome[PlantGenome.LIFESPAN_DAYS] * _rng.randf_range(0.0, 0.6)
			energy[p] = _rng.randf_range(_start_energy, _repro_threshold)
			placed += 1
		k_index += 1


## Creates a plant on tile [param t] with the genome at [param offset] of
## [param src]. Returns the slot or -1 if full/occupied.
func spawn(t: int, kind_id: int, src: PackedFloat32Array, offset: int, gen: int) -> int:
	if _free.is_empty() or tile_plant[t] != -1:
		return -1
	var p := _free[_free.size() - 1]
	_free.resize(_free.size() - 1)
	alive[p] = 1
	tile[p] = t
	kind[p] = kind_id
	energy[p] = _start_energy
	growth[p] = 0.05
	leaves[p] = 1.0
	age_days[p] = 0.0
	starving_days[p] = 0.0
	cooldown_days[p] = _repro_cooldown
	generation[p] = gen
	var base := p * G
	for g in G:
		genes[base + g] = src[offset + g]
	tile_plant[t] = p
	count += 1
	births += 1
	plant_born.emit(p)
	return p


func kill(p: int) -> void:
	if alive[p] == 0:
		return
	alive[p] = 0
	tile_plant[tile[p]] = -1
	_free.append(p)
	count -= 1
	deaths += 1
	plant_died.emit(p)


## An animal eats up to [param amount] of plant [param p]'s leaves (in
## biomass units: a plant in full leaf holds growth × adult size). The plant
## never dies from it: its leaves regrow. Returns the biomass eaten. The caller
## works out how much is within reach ([method reachable_leaves]) and reads
## the toxicity with [method gene].
func graze(p: int, amount: float) -> float:
	if alive[p] == 0:
		return 0.0
	var biomass := maxf(growth[p] * genes[p * G + PlantGenome.ADULT_SIZE], 0.01)
	var eaten := minf(amount, leaves[p] * biomass)
	# Only the leaves are lost (which lowers photosynthesis); the plant's
	# stored energy is untouched, so being eaten never starves it directly.
	leaves[p] = maxf(leaves[p] - eaten / biomass, 0.0)
	return eaten


## Leaf biomass of plant [param p] below [param reach_height] (an animal's
## reach). Leaves are eaten from the bottom up, like grass at a height: the
## animal can eat until the bare part reaches its height.
func reachable_leaves(p: int, reach_height: float) -> float:
	var height := growth[p] * genes[p * G + PlantGenome.ADULT_SIZE]
	if height <= 0.0:
		return 0.0
	var r := clampf(reach_height / height, 0.0, 1.0)
	return maxf(leaves[p] - (1.0 - r), 0.0) * height


## How well a genome fits tile [param t], 0..1.
func suitability(src: PackedFloat32Array, offset: int, t: int) -> float:
	if _biomes.is_land[_world.biome[t]] == 0:
		return 0.0
	var dt := (_world.temperature[t] - src[offset + PlantGenome.TEMP_OPTIMUM]) / src[offset + PlantGenome.TEMP_TOLERANCE]
	var dh := (_world.humidity[t] - src[offset + PlantGenome.HUMIDITY_OPTIMUM]) / src[offset + PlantGenome.HUMIDITY_TOLERANCE]
	return maxf(1.0 - dt * dt, 0.0) * maxf(1.0 - dh * dh, 0.0)


## Productivity multiplier: generalists (wide tolerances) produce less.
func _efficiency(base: int) -> float:
	var wt := genome_def.normalized(PlantGenome.TEMP_TOLERANCE, genes[base + PlantGenome.TEMP_TOLERANCE])
	var wh := genome_def.normalized(PlantGenome.HUMIDITY_TOLERANCE, genes[base + PlantGenome.HUMIDITY_TOLERANCE])
	return 1.0 / (1.0 + _tol_cost * (wt + wh))


## Advances the simulation one tick: a slice of plants and every seed.
func tick(day_fraction: float, sim_seconds_per_tick: float, time_s: float) -> void:
	_update_plants(day_fraction)
	_update_seeds(sim_seconds_per_tick, time_s)


func _update_plants(day_fraction: float) -> void:
	# Each slot is visited every (capacity / _per_tick) ticks.
	var dt := day_fraction * (float(capacity) / _per_tick)
	for _k in _per_tick:
		var p := _cursor
		_cursor += 1
		if _cursor >= capacity:
			_cursor = 0
		if alive[p] == 0:
			continue
		var base := p * G
		var t := tile[p]
		var tox := genes[base + PlantGenome.TOXICITY]
		var size := growth[p] * genes[base + PlantGenome.ADULT_SIZE]
		var suit := suitability(genes, base, t)

		# Energy balance. Taller neighbours shade the plant (local competition).
		var light := _light(t, size)
		var leaf_factor := lerpf(_bare_photo, 1.0, leaves[p])
		var gain := _photo * suit * _efficiency(base) * (0.3 + size) * light * leaf_factor
		var cost := _maintenance * (0.3 + size) * (1.0 + tox * _tox_cost)
		energy[p] = minf(energy[p] + (gain - cost) * dt, _max_energy)

		# Growth (only with positive energy).
		if energy[p] > 0.0 and growth[p] < 1.0:
			var rate := genes[base + PlantGenome.GROWTH_RATE] * (1.0 - tox * _tox_growth)
			growth[p] = minf(growth[p] + rate * dt * suit, 1.0)

		# Leaves regrow, faster when the plant has been stripped bare.
		if leaves[p] < 1.0:
			leaves[p] = minf(leaves[p] + _leaf_regrowth * (1.0 + _leaf_compensation * (1.0 - leaves[p])) * dt, 1.0)

		age_days[p] += dt
		cooldown_days[p] -= dt
		if energy[p] <= 0.0:
			starving_days[p] += dt
		else:
			starving_days[p] = 0.0

		if age_days[p] >= genes[base + PlantGenome.LIFESPAN_DAYS] or starving_days[p] >= _starvation:
			if starving_days[p] >= _starvation:
				deaths_starved += 1
			else:
				deaths_old_age += 1
			kill(p)
			continue

		# Reproduction.
		if growth[p] >= 1.0 and cooldown_days[p] <= 0.0 and energy[p] >= _repro_threshold:
			_release_seeds(p)


## Fraction of light reaching a plant of [param size] on tile [param t]:
## each neighbour taller than half its size casts shade.
func _light(t: int, size: float) -> float:
	var w := _world.width
	var x := t % w
	var y := t / w
	var shade := 0.0
	for dy in range(-1, 2):
		var yy := y + dy
		if yy < 0 or yy >= _world.height:
			continue
		for dx in range(-1, 2):
			var xx := x + dx
			if (dx == 0 and dy == 0) or xx < 0 or xx >= w:
				continue
			var q := tile_plant[yy * w + xx]
			if q >= 0:
				var q_size := growth[q] * genes[q * G + PlantGenome.ADULT_SIZE]
				shade += maxf(q_size - size * 0.5, 0.0)
	return maxf(1.0 - _crowding * shade / 4.0, 0.05)


func _release_seeds(p: int) -> void:
	var base := p * G
	var weight := genes[base + PlantGenome.SEED_WEIGHT]
	var cost_each := _seed_cost * (0.5 + weight)
	var budget := energy[p] - _repro_threshold * 0.5
	var n := mini(int(genes[base + PlantGenome.SEED_COUNT]), int(budget / cost_each))
	if n <= 0:
		return
	energy[p] -= n * cost_each
	cooldown_days[p] = _repro_cooldown
	var origin := Vector2(tile[p] % _world.width + 0.5, tile[p] / _world.width + 0.5)
	var h := _release_height * (0.4 + growth[p] * genes[base + PlantGenome.ADULT_SIZE])
	for _k in n:
		if seed_count >= seed_capacity:
			return
		var s := seed_count
		seed_count += 1
		seed_pos_x[s] = origin.x + _rng.randf_range(-0.4, 0.4)
		seed_pos_y[s] = origin.y + _rng.randf_range(-0.4, 0.4)
		seed_height[s] = h
		seed_age[s] = 0.0
		seed_kind[s] = kind[p]
		seed_generation[s] = generation[p] + 1
		var child := genome_def.mutated(genes, base, _rng)
		var sb := s * G
		for g in G:
			seed_genes[sb + g] = child[g]
		seeds_released += 1


func _update_seeds(dt_s: float, time_s: float) -> void:
	var s := 0
	while s < seed_count:
		var sb := s * G
		var weight := seed_genes[sb + PlantGenome.SEED_WEIGHT]
		var pos := Vector2(seed_pos_x[s], seed_pos_y[s])
		# Light seeds are carried more by the wind and fall more slowly.
		var w := _wind.sample(pos, time_s)
		pos += w * _wind_carry * (1.0 - weight * 0.85) * dt_s
		seed_pos_x[s] = pos.x
		seed_pos_y[s] = pos.y
		seed_height[s] -= _fall_speed * (0.25 + weight * 1.5) * dt_s
		seed_age[s] += dt_s

		var out := pos.x < 0.0 or pos.y < 0.0 or pos.x >= _world.width or pos.y >= _world.height
		if out or seed_age[s] > _max_flight:
			_remove_seed(s)
			continue
		if seed_height[s] <= 0.0:
			_land_seed(s, pos)
			_remove_seed(s)
			continue
		s += 1


func _land_seed(s: int, pos: Vector2) -> void:
	var t := _world.index_at(pos)
	if tile_plant[t] != -1:
		return
	var sb := s * G
	var suit := suitability(seed_genes, sb, t)
	if suit <= 0.0:
		return
	var weight := seed_genes[sb + PlantGenome.SEED_WEIGHT]
	var chance := _germ_base * suit * (1.0 - _germ_heavy * 0.5 + _germ_heavy * weight)
	if _rng.randf() < chance:
		spawn(t, seed_kind[s], seed_genes, sb, seed_generation[s])


## Removes seed [param s] by moving the last seed into its place.
func _remove_seed(s: int) -> void:
	var last := seed_count - 1
	if s != last:
		seed_pos_x[s] = seed_pos_x[last]
		seed_pos_y[s] = seed_pos_y[last]
		seed_height[s] = seed_height[last]
		seed_age[s] = seed_age[last]
		seed_kind[s] = seed_kind[last]
		seed_generation[s] = seed_generation[last]
		var a := s * G
		var b := last * G
		for g in G:
			seed_genes[a + g] = seed_genes[b + g]
	seed_count -= 1


## Gene value of plant [param p].
func gene(p: int, g: int) -> float:
	return genes[p * G + g]


## Population per starting kind (lineage), indexed like [member kind_names].
func count_by_kind() -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(kind_names.size())
	for p in capacity:
		if alive[p] == 1:
			out[kind[p]] += 1
	return out


## Mean value of a gene over living plants of a kind (-1 = all kinds).
func mean_gene(g: int, kind_id: int = -1) -> float:
	var sum := 0.0
	var n := 0
	for p in capacity:
		if alive[p] == 1 and (kind_id < 0 or kind[p] == kind_id):
			sum += genes[p * G + g]
			n += 1
	return sum / n if n > 0 else 0.0


## Multi-line description of a plant, for the tile info panel.
func describe(p: int) -> String:
	var base := p * G
	return "%s  (gen %d)\nAge: %.1f / %.0f days  Growth: %d %%  Leaves: %d %%\nEnergy: %.2f\nToxicity: %.2f  Seed weight: %.2f\nTemp: %.1f ±%.1f °C\nHumidity: %.2f ±%.2f\nSeeds/release: %d  Mutation: %.2f" % [
		kind_names[kind[p]], generation[p],
		age_days[p], genes[base + PlantGenome.LIFESPAN_DAYS], int(growth[p] * 100.0), int(leaves[p] * 100.0),
		energy[p],
		genes[base + PlantGenome.TOXICITY], genes[base + PlantGenome.SEED_WEIGHT],
		genes[base + PlantGenome.TEMP_OPTIMUM], genes[base + PlantGenome.TEMP_TOLERANCE],
		genes[base + PlantGenome.HUMIDITY_OPTIMUM], genes[base + PlantGenome.HUMIDITY_TOLERANCE],
		int(genes[base + PlantGenome.SEED_COUNT]), genes[base + PlantGenome.MUTATION_RATE],
	]
