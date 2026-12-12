extends Node2D
## Entry point. Builds the world, the simulation systems, the renderers and
## the UI, and drives the fixed-step simulation loop.
##
## Scene tree built at runtime:
##   Main
##   ├── Terrain (TerrainRenderer)
##   ├── DayNight (CanvasModulate)
##   ├── Camera (CameraController)
##   ├── Overlays (CanvasLayer, follows the camera, not tinted by day/night)
##   │   ├── Overlay (OverlayRenderer)
##   │   └── WindOverlay
##   └── Hud (CanvasLayer)

var biomes: Biomes
var world: WorldData
var wind: Wind
var clock: SimClock
var vegetation: Vegetation
var plants: Plants
var corpses: Corpses
var animals: Animals

var _terrain: TerrainRenderer
var _plant_renderer: PlantRenderer
var _corpse_renderer: CorpseRenderer
var _animal_renderer: AnimalRenderer
var _day_night: DayNight
var _camera: CameraController
var _overlay: OverlayRenderer
var _wind_overlay: WindOverlay
var _hud: Hud
var _ready_to_run := false
var _ticks_last_frame := 0
var _max_budget_ms: float
var _stats_timer := 0.0
## Animal pinned in the creature panel by clicking it (-1: none, the panel follows the cursor).
var _selected := -1
var _selected_uid := -1


func _ready() -> void:
	_max_budget_ms = Config.get_float("time.max_speed_frame_budget_ms", 14.0)

	_terrain = TerrainRenderer.new()
	_terrain.name = "Terrain"
	add_child(_terrain)

	_plant_renderer = PlantRenderer.new()
	_plant_renderer.name = "Plants"
	add_child(_plant_renderer)

	_corpse_renderer = CorpseRenderer.new()
	_corpse_renderer.name = "Corpses"
	add_child(_corpse_renderer)

	_animal_renderer = AnimalRenderer.new()
	_animal_renderer.name = "Animals"
	add_child(_animal_renderer)

	_day_night = DayNight.new()
	_day_night.name = "DayNight"
	add_child(_day_night)

	_camera = CameraController.new()
	_camera.name = "Camera"
	add_child(_camera)
	_camera.zoom_changed.connect(func(z: float): _terrain.update_lod(z))

	var overlay_layer := CanvasLayer.new()
	overlay_layer.name = "Overlays"
	overlay_layer.layer = 1
	overlay_layer.follow_viewport_enabled = true
	add_child(overlay_layer)
	_overlay = OverlayRenderer.new()
	_overlay.name = "Overlay"
	overlay_layer.add_child(_overlay)
	_wind_overlay = WindOverlay.new()
	_wind_overlay.name = "WindOverlay"
	overlay_layer.add_child(_wind_overlay)

	_hud = Hud.new()
	_hud.name = "Hud"
	add_child(_hud)
	_hud.pause_toggled.connect(_on_pause)
	_hud.step_requested.connect(_on_step)
	_hud.speed_selected.connect(_on_speed)
	_hud.max_speed_toggled.connect(_on_max_speed)
	_hud.overlay_selected.connect(_on_overlay)
	_hud.new_world_requested.connect(func(): _build_world(randi() % 1000000))

	_build_world(-1)


## (Re)generates the world and every system that depends on it.
func _build_world(world_seed: int) -> void:
	_ready_to_run = false
	_selected = -1
	_hud.show_loading(true)
	# Let the loading message render before the heavy work starts.
	await get_tree().process_frame
	await get_tree().process_frame

	biomes = Biomes.new()
	world = WorldGenerator.new().generate(world_seed)
	wind = Wind.new(world)
	clock = SimClock.new()
	# Start in the morning so the first thing you see is daylight.
	clock.tick = int(clock.ticks_per_day * 0.3)
	vegetation = Vegetation.new(world, biomes)
	plants = Plants.new(world, wind, biomes)
	plants.populate(Config.get_int("plants.initial_count", 2000))
	corpses = Corpses.new(world)
	animals = Animals.new(world, biomes, vegetation, plants, corpses)
	animals.populate()

	_terrain.setup(world, biomes)
	var ts := _terrain.tile_size
	_plant_renderer.setup(plants, world, ts)
	_corpse_renderer.setup(corpses, world, ts)
	_animal_renderer.setup(animals, ts)
	_overlay.setup(world, vegetation, plants, ts)
	_wind_overlay.setup(world, wind, clock, ts)
	_camera.configure(Vector2(world.width, world.height) * ts)
	_terrain.update_lod(_camera.zoom.x)

	_hud.show_loading(false)
	_ready_to_run = true


func _process(delta: float) -> void:
	if not _ready_to_run:
		return

	_ticks_last_frame = 0
	if clock.max_speed and not clock.paused:
		# Run as many ticks as fit in the frame budget.
		var start := Time.get_ticks_usec()
		var budget_us := _max_budget_ms * 1000.0
		while Time.get_ticks_usec() - start < budget_us:
			_sim_tick()
	else:
		for _k in clock.ticks_for_frame(delta):
			_sim_tick()

	_day_night.update_time(clock.time_of_day())
	_hud.update_status(clock, _ticks_last_frame)
	_update_tile_info()
	_update_stats(delta)


## One fixed simulation step. Every system advances here, in order.
func _sim_tick() -> void:
	vegetation.tick(clock.tick_day_fraction())
	plants.tick(clock.tick_day_fraction(), clock.tick_seconds(), clock.elapsed_seconds())
	corpses.tick(clock.tick_day_fraction())
	animals.tick(clock.tick_seconds(), clock.tick_day_fraction(), _day_night.daylight(clock.time_of_day()))
	clock.advance()
	_ticks_last_frame += 1


func _on_pause() -> void:
	if clock:
		clock.paused = not clock.paused


## Left click: pin the clicked animal's info in the creature panel, or unpin
## it when clicking where there is no animal.
func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not _ready_to_run or mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
		return
	var mp := get_global_mouse_position() / float(_terrain.tile_size)
	_selected = animals.nearest(mp, 0.8)
	_selected_uid = animals.uid[_selected] if _selected >= 0 else -1


func _on_max_speed(enabled: bool) -> void:
	if clock:
		clock.max_speed = enabled


func _on_step() -> void:
	if not _ready_to_run:
		return
	clock.paused = true
	_sim_tick()


func _on_speed(s: float) -> void:
	if clock == null:
		return
	clock.speed = s
	clock.max_speed = false
	clock.paused = false


func _on_overlay(mode: int) -> void:
	_overlay.set_mode(mode as OverlayRenderer.Mode)
	_wind_overlay.set_active(mode == OverlayRenderer.Mode.WIND)


func _update_tile_info() -> void:
	var ts := float(_terrain.tile_size)
	var mp := get_global_mouse_position() / ts
	var x := int(floor(mp.x))
	var y := int(floor(mp.y))
	var inside := world.in_bounds(x, y)
	var i := world.index(x, y) if inside else -1
	_hud.set_tile_info(_tile_text(x, y, i) if inside else "")

	# Creature panel: the pinned animal, else whatever is under the cursor.
	if _selected >= 0 and (animals.alive[_selected] == 0 or animals.uid[_selected] != _selected_uid):
		_selected = -1  # It died.
	var creature := ""
	var animal := _selected
	if animal < 0 and inside:
		animal = animals.nearest(mp, 0.8)
	if animal >= 0:
		creature = animals.describe(animal)
		if animal == _selected:
			creature = "[Selected: click empty ground to release]\n" + creature
	elif inside and plants.tile_plant[i] >= 0:
		creature = plants.describe(plants.tile_plant[i])
	_hud.set_creature_info(creature)


func _tile_text(x: int, y: int, i: int) -> String:
	var sea := world.sea_level
	var elev_m := maxf(world.altitude[i] - sea, 0.0) / (1.0 - sea) * Config.get_float("world.terrain.max_elevation_m", 4500.0)
	var w := wind.sample(Vector2(x + 0.5, y + 0.5), clock.elapsed_seconds())
	var wind_deg := fposmod(rad_to_deg(w.angle()), 360.0)
	return "Tile (%d, %d)  %s\nElevation: %d m\nTemperature: %.1f °C\nHumidity: %d %%\nGrass: %d %%\nWater distance: %d tiles\nWind: %.2f towards %d°" % [
		x, y, biomes.names[world.biome[i]],
		int(elev_m),
		world.temperature[i],
		int(world.humidity[i] * 100.0),
		int(vegetation.grass[i] * 100.0),
		world.water_distance[i],
		w.length(), int(wind_deg),
	]


func _update_stats(delta: float) -> void:
	_stats_timer -= delta
	if _stats_timer > 0.0:
		return
	_stats_timer = 0.5
	var counts := plants.count_by_kind()
	var parts := PackedStringArray()
	for k in counts.size():
		parts.append("%s %d" % [plants.kind_names[k], counts[k]])
	var a_counts := animals.count_by_species()
	var a_parts := PackedStringArray()
	for k in a_counts.size():
		a_parts.append("%s %d" % [animals.species_names[k], a_counts[k]])
	_hud.set_stats("Animals: %d  (%s)   Corpses: %d   Hunts: %d  Kills: %d\nPlants: %d  (%s)   Seeds flying: %d\nMean plant toxicity: %.2f   Mean seed weight: %.2f" % [
		animals.count, ", ".join(a_parts), corpses.count, animals.hunts_started, animals.kills,
		plants.count, ", ".join(parts), plants.seed_count,
		plants.mean_gene(PlantGenome.TOXICITY), plants.mean_gene(PlantGenome.SEED_WEIGHT),
	])
