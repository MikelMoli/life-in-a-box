# Configuration

All simulation parameters live in [`config/default_config.json`](../config/default_config.json).

To change values without editing the project, create a `config.json` in Godot's user folder
(`user://`) with only the keys you want to override; it is deep-merged on top of the defaults:

| OS      | `user://` location |
|---------|--------------------|
| Windows | `%APPDATA%\Godot\app_userdata\Life in a Box\` |
| Linux   | `~/.local/share/godot/app_userdata/Life in a Box/` |
| macOS   | `~/Library/Application Support/Godot/app_userdata/Life in a Box/` |

Example `user://config.json`:

```json
{
	"world": { "width": 384, "height": 384, "seed": 42 },
	"time": { "day_length_seconds": 60 }
}
```

## Sections

### `world`
| Key | Meaning |
|-----|---------|
| `width`, `height` | Map size in tiles. |
| `seed` | World seed (the "New world" button picks a random one). |
| `tile_size` | Tile size in pixels (art is generated at this size). |
| `terrain.noise_*` | Fractal noise for the relief (frequency, octaves, lacunarity, gain). |
| `terrain.height_exponent` | > 1 flattens lowlands and sharpens peaks. |
| `terrain.edge_falloff_width/strength` | How strongly the land sinks near the borders (island shape). |
| `terrain.sea_level` | Altitude (0..1) below which tiles are water. Higher = more sea. |
| `terrain.shallow_water_band` | Depth band under sea level drawn as shallow water. |
| `terrain.beach_band` | Height band above sea level where coast tiles become beach. |
| `terrain.mountain_level` | Altitude above which land is mountain (rock or snow). |
| `terrain.max_elevation_m` | Real-world metres of the highest point (for temperature and display). |
| `climate.latitude_north/south` | Latitude of the top and bottom rows. |
| `climate.equator/pole_temperature_c` | Sea-level temperature at 0° and 90° latitude. |
| `climate.lapse_rate_c_per_km` | Temperature drop per km of altitude. |
| `climate.temperature_noise_c` | Random local variation of temperature. |
| `climate.humidity_*` | How much precipitation and proximity to water contribute to humidity. |
| `climate.precipitation_*` | Moisture carried from the sea by the wind, upslope rain and noise. |
| `climate.rain_shadow_weight` | How dry the lee side of mountains gets. |
| `rivers.flow_threshold` | Accumulated rain needed to form a river. Lower = more rivers. |
| `rivers.lake_min_depth` | Minimum depression depth to become a lake. |
| `biome_rules.*` | Temperature/humidity thresholds used to classify biomes. |

### `biomes`
One entry per biome: display `name`, `color` (far view, procedural art base), `move_cost`,
`grass_growth` (0..1), `drinkable` and `land`.

### `wind`
| Key | Meaning |
|-----|---------|
| `prevailing_direction_deg` | Direction the wind blows **towards** (0 = east, 90 = south/down, 180 = west, 270 = north/up). |
| `base_speed` | Average strength. |
| `terrain_deflection` | How strongly wind flows around mountains. |
| `uphill_slowdown` / `altitude_speedup` | Slower when climbing slopes, faster at height. |
| `smoothing_passes` | Blur passes to make the field coherent. |
| `variation_angle_deg` / `variation_strength` | Amplitude of the time-varying layer. |
| `variation_spatial_scale` / `variation_time_scale` | Size and speed of the variations. |

### `time`
| Key | Meaning |
|-----|---------|
| `ticks_per_second` | Simulation steps per real second at x1. |
| `day_length_seconds` | Length of a full day at x1. |
| `speeds` | Speed buttons (keys 1, 2, 3...). |
| `max_speed_frame_budget_ms` | Time per frame spent simulating in max-speed mode. |

### `vegetation`
Grass regrowth per day, initial amount, optimal temperature and tolerance, and the fraction of tiles
updated per tick (spreads the cost over several ticks). `compensatory_regrowth`: grazed grass regrows faster, as
if from root reserves; the rate is multiplied by 1 + this × (1 − grass), so with 4.0 a bare tile regrows 5× faster
than a full one.

### `plants`
Evolving plants. Main keys:

| Key | Meaning |
|-----|---------|
| `initial_count` | Evolving plants placed when the world is created. |
| `max_plants`, `max_seeds` | Capacity (plants alive, seeds in flight). |
| `updates_per_tick_fraction` | Fraction of plant slots updated each tick. |
| `photosynthesis_per_day`, `maintenance_per_day`, `max_energy`, `starting_energy` | Energy balance. |
| `toxicity_energy_cost`, `toxicity_growth_penalty` | Cost of being poisonous. |
| `tolerance_cost` | Productivity loss of wide temperature/humidity tolerances (generalists). |
| `crowding_strength` | How much taller neighbours shade a plant. |
| `leaf_regrowth_per_day`, `leaf_compensatory_regrowth` | Animals eat leaves, not the plant. Leaves regrow at this rate × (1 + compensatory × (1 − leaves)), like grass. |
| `bare_photosynthesis` | Photosynthesis of a plant with no leaves left, relative to one in full leaf. |
| `seed_energy_cost`, `reproduction_energy_threshold`, `reproduction_cooldown_days` | Reproduction. |
| `starvation_days` | Days with no energy before dying. |
| `germination_base`, `germination_heavy_bonus` | Germination chance and the advantage of heavy seeds. |
| `seed_release_height`, `seed_fall_speed`, `seed_wind_carry`, `seed_max_flight_seconds` | Seed flight. |
| `mutation_step` | Mutation size as a fraction of each gene's range. |
| `genes.<gene>.min/max` | Range of every gene. |
| `kinds.<kind>` | Starting kinds: `name`, `share` of the initial plants and starting `genes`. |

### `animals`
| Key | Meaning |
|-----|---------|
| `max_animals` | Population cap (safety limit). |
| `decision_interval_ticks` | Ticks between decisions of each animal (staggered). |
| `grid_cell_tiles` | Cell size of the spatial grid used to find neighbours. |
| `basal_metabolism_per_day`, `trait_cost_per_day.*` | Energy spent per day (basal grows with size^0.75; expensive traits add upkeep). |
| `move_cost_per_tile`, `wander_speed_fraction` | Energy per tile moved (× size) and speed when wandering aimlessly. |
| `energy_capacity_per_size` | Energy stores per unit of size. |
| `thirst_per_day`, `drink_per_second` | Water needs. |
| `fatigue_per_day`, `rest_per_day` | Tiredness and recovery while sleeping. |
| `*_damage_per_day`, `heal_per_day`, `sickness_recovery_per_day` | Health dynamics. |
| `grass_bite_per_second`, `plant_bite_per_second`, `meat_bite_per_second` | Bite rates at size 1 (scale with size^0.75). |
| `grass_energy`, `plant_energy`, `meat_energy` | Energy per unit of food for a perfect specialist. |
| `plant_reach_factor` | How tall a plant can be relative to an animal and still be fully reachable. |
| `stop_eating_bite_fraction` | Stop eating when a bite yields less than this fraction (food running out). |
| `toxin_sickness`, `carrion_sickness` | Sickness from poisonous plants and rotten meat. |
| `diet_specialization_exponent` | Generalist penalty: efficiency = (1 − diet)^k for plants, diet^k for meat. |
| `min_plant_efficiency` | Animals whose plant efficiency ((1 − diet)^k) is below this never eat grass or plants (strict carnivores; with k = 0.8 and 0.25, diet above ~82). Mirrors `hunting.min_meat_efficiency`. |
| `night_sight_penalty` | Sight lost at night by animals without night vision. |
| `mating_energy_fraction`, `offspring_cost_fraction`, `mating_cooldown_days` | Reproduction. |
| `compatibility_threshold` | Maximum genetic distance (0..1) for two animals to breed. |
| `newborn_size_fraction` | Size of newborns relative to adults (they grow until maturity). |
| `swim_speed_fraction`, `swim_energy_multiplier` | Land animals in water: speed fraction and extra energy per tile moved (aquatic animals swim at full speed and normal cost). |
| `mating_seconds` | How long mating lasts (a heart is shown); asexual reproduction takes the same time. |
| `rest_search_tiles` | Land animals do not sleep in water: they look for dry land within this distance first. |
| `follow_mother_distance` | Young stay within this distance of their mother, and eat with her when she is eating. |
| `mutation_step` | Mutation size as a fraction of each gene's range. |
| `genes.<gene>.min/max` | Range of every gene. |
| `species.<key>` | Starting species: `name`, `description`, `count` and starting `genes`. |

#### `animals.combat`
| Key | Meaning |
|-----|---------|
| `hp_per_size`, `hp_defense_bonus` | Hit points = `hp_per_size` × size × (1 + `hp_defense_bonus` × defence). |
| `damage_per_second`, `attack_floor` | Damage per second = `damage_per_second` × (`attack_floor` + attack) × size^0.75 × (0.5 + 0.5 × health). The floor lets animals with no attack still bite a little. |
| `defense_reduction` | Fraction of the damage removed at defence 1. |
| `contact_distance` | Fighting distance in tiles (plus a quarter of both sizes). |
| `ambush_kills_sleeping` | A hunter that reaches a sleeping animal kills it outright (ambush). If false, the first blow does `sleeping_damage_multiplier` damage and wakes it. |
| `ambush_max_prey_size_ratio` | The ambush only kills prey up to this many times the hunter's size; bigger sleeping prey take the heavy first blow instead. |
| `sleeping_damage_multiplier` | Damage of the first blow on a sleeping animal (which then wakes up and flees). |
| `sleep_alert_distance`, `sleep_alert_per_second` | A sleeping animal may hear a hunter within this distance, with this chance per second. |
| `wound_heal_per_day` | How fast wounds heal when fed (energy > 30 %). Health cannot recover past 1 − wounds. |
| `wound_heal_hungry_fraction` | Healing speed when hungry, relative to fed (no healing at all when starving). |
| `wound_speed_penalty` | Speed lost at 100 % wounds. |
| `wound_vulnerability` | Extra damage taken at 100 % wounds. |
| `sickness_speed_penalty` | Speed lost at 100 % sickness (poisonous plants, rotten meat). |

#### `animals.hunting`
| Key | Meaning |
|-----|---------|
| `min_meat_efficiency` | Animals whose meat efficiency (diet^k) is below this never hunt. |
| `pack_radius`, `max_pack_helpers` | Distance at which kin count as pack mates, and the cap on their (sociability-weighted) count. |
| `pack_join_hunger` | Minimum hunger for a pack mate to join a hunt (it joins with probability = its sociability). |
| `pack_join_min_prey_size` | The pack only joins (and only counts in the hunting score) for prey at least this size relative to the hunter; smaller prey is hunted alone. |
| `risk_weight`, `death_weight` | Weight of the expected wound in the hunting score (in energy, × capacity), and the extra penalty when the prey could kill it. |
| `hunger_risk_discount` | How much hunger reduces caution (at full hunger, caution × (1 − this)). |
| `catch_speed_ratio_min` | Speed ratio (hunter / prey) at which an awake prey is considered almost impossible to catch; at 1 it is a sure catch. |
| `min_hunt_value` | Minimum hunting score to start a hunt. |
| `give_up_seconds`, `give_up_distance_factor` | A hunt ends after this long, or when the prey is farther than sight × this factor. |
| `retreat_wounds` | Hunters abandon the fight when their combat wounds exceed this (aggressive animals hold on longer: up to halfway to 100 % at aggressiveness 1). Hunger does not count, so starving hunters keep trying. |
| `wounded_caution` | Wounded animals are more careful: caution × (1 + this × wounds). |
| `herd_alarm_radius` | A prey that spots a hunter warns kin within this radius; each runs too with probability sociability(prey) × sociability(kin). 0 disables. |
| `retarget_distance_ratio` | A hunter switches to another prey of the same species (not bigger) that is closer than this fraction of the distance to its current target. 0 disables. |
| `flee_lookahead_tiles` | A fleeing prey looks this many tiles ahead in each direction, to avoid terrain it cannot cross (deep water, cliffs) or that slows it (water) before running into it. |
| `flee_directions` | Number of directions a fleeing prey considers (evenly spread). |

### `corpses`
`max_corpses`, `meat_per_size` (meat left per unit of body size), `fresh_days` and `rot_days`.

### `rendering`
Zoom limits, zoom level where the far (colour map) view kicks in, overlay opacity and wind arrow spacing.
`animal_sprites`: diet and size thresholds that pick each animal's body sprite from its genes (carnivore, omnivore,
big herbivore, small herbivore).

### `ui`
`show_terrain_panel`, `show_creature_panel`, `show_stats_panel`: whether each bottom panel (tile info, hovered
animal/plant, population stats) starts visible. They can be toggled in game with the buttons at the bottom centre
or `T`, `C`, `P`.

### `art`
`tile_variants`: procedural variants per biome. `override_dirs`: folders searched for hand-drawn art
(see the README).
