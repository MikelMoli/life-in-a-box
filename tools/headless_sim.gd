extends Node
## Runs the simulation without rendering and prints population stats once per
## simulated day. Useful to check balance and catch runtime errors.
##
## Usage (from the project folder):
##   godot --headless --path . res://tools/headless_sim.tscn -- [days] [seed] [overrides.json]
## overrides.json (optional, absolute path): config values merged on top, to compare
## balance variants in parallel runs.
## (A scene rather than --script so that the Config autoload is available.)

var _days := 10
var _seed := -1


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_days = int(args[0])
	if args.size() > 1:
		_seed = int(args[1])
	if args.size() > 2:
		Config.apply_override_file(args[2])
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var biomes := Biomes.new()
	var world := WorldGenerator.new().generate(_seed)
	var wind := Wind.new(world)
	var clock := SimClock.new()
	clock.tick = int(clock.ticks_per_day * 0.3)
	var vegetation := Vegetation.new(world, biomes)
	var plants := Plants.new(world, wind, biomes)
	plants.populate(Config.get_int("plants.initial_count", 2000))
	var corpses := Corpses.new(world)
	var animals := Animals.new(world, biomes, vegetation, plants, corpses)
	animals.populate()
	var day_night := DayNight.new()
	add_child(day_night)  # Runs its _ready (builds the colour gradient).
	print("setup %d ms" % (Time.get_ticks_msec() - t0))
	_report(0, animals, plants, corpses, vegetation, t0)
	for d in _days:
		for _k in clock.ticks_per_day:
			vegetation.tick(clock.tick_day_fraction())
			plants.tick(clock.tick_day_fraction(), clock.tick_seconds(), clock.elapsed_seconds())
			corpses.tick(clock.tick_day_fraction())
			animals.tick(clock.tick_seconds(), clock.tick_day_fraction(), day_night.daylight(clock.time_of_day()))
			clock.advance()
		_report(d + 1, animals, plants, corpses, vegetation, t0)
		if (d + 1) % 10 == 0 or d + 1 == _days:
			_report_food(animals, plants)
	print("deaths: ", animals.deaths_by_cause)
	get_tree().quit()


func _report(day: int, animals: Animals, plants: Plants, corpses: Corpses, vegetation: Vegetation, t0: int) -> void:
	var counts := animals.count_by_species()
	var parts := PackedStringArray()
	for k in counts.size():
		parts.append("%s %d" % [animals.species_names[k], counts[k]])
	print("day %d  %s  | plants %d  corpses %d  grass %.2f  hunts %d kills %d  (%.0f s)" % [
		day, ", ".join(parts), plants.count, corpses.count,
		vegetation.total() / vegetation.grass.size(), animals.hunts_started, animals.kills,
		(Time.get_ticks_msec() - t0) / 1000.0])


## Food sources (energy gained, cumulative) per species, and what plants die of.
func _report_food(animals: Animals, plants: Plants) -> void:
	for k in animals.species_names.size():
		var g := animals.energy_eaten[k * 4 + Animals.Food.GRASS]
		var p := animals.energy_eaten[k * 4 + Animals.Food.PLANT]
		var m := animals.energy_eaten[k * 4 + Animals.Food.MEAT]
		var total := maxf(g + p + m, 0.0001)
		print("  food %-8s grass %3d%%  plants %3d%%  meat %3d%%  (energy %.0f, leaves eaten %.0f)" % [
			animals.species_names[k], int(100 * g / total), int(100 * p / total), int(100 * m / total),
			total, animals.leaves_eaten[k]])
	print("  plants: births %d, died of old age %d, starved %d" % [plants.births, plants.deaths_old_age, plants.deaths_starved])
