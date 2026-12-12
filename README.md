# Life in a Box 📦🌱

A real-time ecosystem and evolution simulator built with **Godot 4** and **GDScript**.

A procedurally generated island with relief, rivers, lakes, wind and climate hosts plants and animals whose
genes mutate generation after generation. Watch species adapt, split and go extinct in real time.

> **Status:** milestones 1 (world), 2 (evolving plants), 3 (animals) and 4 (hunting and combat). See the [design document](docs/DESIGN.md) for the full plan and
> the [roadmap](docs/ROADMAP.md) for what comes after v1.

![World preview](docs/images/preview_seed_777.png)

*Preview of the biome map produced by `tools/preview_world.py` (a NumPy replica of the generator).*

## Screenshots

Real captures from Godot 4.5.1 (taken with `tools/capture.tscn`):

| Whole island | Day: a Stalker hunting, Hoppers fleeing into the shallows | Night: Stalkers at a fresh kill |
|---|---|---|
| ![](docs/images/screenshots/s1_overview.png) | ![](docs/images/screenshots/s2_day_hunt.png) | ![](docs/images/screenshots/s3_night.png) |

## Mock-ups

Approximate renders made in Python before the game could be run (not real Godot screenshots):

| Near view, noon | Dusk | Night |
|---|---|---|
| ![](docs/images/mockups/m1_day.png) | ![](docs/images/mockups/m2_dusk.png) | ![](docs/images/mockups/m3_night.png) |

| Wind layer | Temperature layer | Humidity layer |
|---|---|---|
| ![](docs/images/mockups/m6_wind.png) | ![](docs/images/mockups/m4_temperature.png) | ![](docs/images/mockups/m5_humidity.png) |

![Evolving plants](docs/images/mockups/m7_plants.png)

![Animals](docs/images/mockups/m8_animals.png)

![Hunting](docs/images/mockups/m9_hunting.png)

## Running

1. Install [Godot 4.5+](https://godotengine.org/download) (the standard build; .NET is not needed).
2. Open Godot, click **Import** and select this folder's `project.godot`.
3. Press **F5** (Run Project).

## Controls

| Action | Input |
|--------|-------|
| Pan | `WASD` / arrow keys, or drag with middle/right mouse button |
| Zoom | Mouse wheel (zooms towards the cursor) |
| Pause / resume | `Space` |
| Step one tick (pauses) | `.` |
| Speed x1, x2, x5, x10 | `1` `2` `3` `4` |
| Max speed | `M` |
| Cycle data layer | `L` |
| New random world | `N` |
| Show/hide the terrain, creature and stats panels | `T` `C` `P`, or the three buttons at the bottom |

Left-click an animal to pin its info in the creature panel (hovering others no longer changes it); click ground
without an animal to release it. Hover over a tile to see its biome, elevation, temperature, humidity, grass, distance to water and wind.

## What's in milestone 1

- **World generation** from a seed: fractal relief with an island falloff, depression filling and drainage
  (priority-flood), rivers from accumulated rainfall, lakes, distance to water.
- **Climate**: temperature from latitude and altitude; precipitation carried by the wind from the sea with more
  rain on windward slopes and rain shadow behind mountains; humidity from rain and nearby water.
- **12 biomes** classified from altitude, temperature and humidity, all data-driven.
- **Wind**: fixed base field shaped by the relief + smooth variations of direction and strength over time.
- **Simple vegetation** (grass) that regrows depending on biome, temperature and humidity.
- **Rendering**: procedural pixel-art tiles, level of detail (pixel art near, colour map far), day/night tint,
  data overlays (temperature, humidity, altitude with contour lines, vegetation) and live wind arrows.
- **Fixed-step simulation clock** with pause, step, speeds and a max-speed mode.

## What's in milestone 2

- **Evolving plants** (fruit trees, berry bushes, conifers) with 11 genes: toxicity, seed weight,
  temperature and humidity optimum/tolerance, growth rate, adult size, lifespan, seeds per release and
  mutation rate (which evolves too).
- Energy balance with trade-offs (toxicity, generalism, size), local shading competition, growth, ageing,
  starvation.
- **Seeds fly with the wind**: light seeds drift far, heavy ones drop close but germinate better.
- Plants drawn in batches (MultiMesh), shaped by kind and coloured by genes (toxic plants turn purple).
- Hover a plant to see its genes; population stats in the bottom-right; plant toxicity and seed weight layers.

## What's in milestone 3

- **Animals** with 20 genes (diet 0–100, reproduction asexual↔sexual, size, speed, sight, night vision,
  temperature tolerance, habitat, toxin resistance, carrion tolerance, lifespan, litter size, maturity...).
- **Needs**: hunger, thirst, fatigue (diurnal or nocturnal sleep), reproductive drive; health damaged by
  starvation, thirst, sickness and bad climate.
- **Behaviour**: look for the best food in sight (grass, evolving plants within reach, carrion), walk to
  drinkable water, sleep, find a genetically compatible mate or reproduce asexually; offspring inherit
  mixed/mutated genes and grow until maturity.
- **Corpses**: fresh meat → rotten meat (makes non-tolerant eaters sick) → gone.
- Four starting species: Hopper, Grazer, Forager and Stalker.
- Hover an animal to inspect it; population per species in the stats panel.

## What's in milestone 4

- **Health and wounds**: hit points from size and defence; combat damage from attack and size, reduced by
  defence. Wounds heal slowly, cap health, slow the animal down and make it more vulnerable. Sickness slows too.
- **Hunting decision** per animal: meat (prey size, shared with the pack) × chance of catching it vs. the expected
  wound from a simulated fight, weighted by caution (aggressiveness, lowered by hunger). Kin are never prey.
  Omnivores weigh hunting against plants and carrion (diet spectrum).
- **Packs**: social kin nearby join hunts of big game; blows add up, but the prey strikes back at one attacker,
  who takes the whole wound. The kill is shared at the corpse.
- **Escape**: prey flees when it sees its hunter and warns its herd (sociability); cornered, it fights back.
- **Sleep is dangerous**: sleeping animals barely notice hunters and take a heavy first blow.
- Wounded animals are drawn reddish; "Hunts" and "Kills" counters in the stats panel; the inspector shows wounds,
  attack, defence, aggressiveness and sociability.
- Balance (checked with a NumPy replica): predators and Hoppers now coexist, but the Hopper still crowds out the
  other herbivores by overgrazing; see "Predation balance" in the design document.

## Configuration

Everything is configurable from [`config/default_config.json`](config/default_config.json), and you can override
any value from `user://config.json` without touching the project. See [docs/CONFIG.md](docs/CONFIG.md).

## Custom art

Terrain tiles are drawn procedurally, but you can replace any biome with your own pixel art: add a PNG named after
the biome key (e.g. `forest.png`, `deep_water.png`) to `assets/override/tiles/` (or `user://override/tiles/`).
The image is a horizontal strip of one or more tiles of `tile_size` pixels (16 by default); each tile is used as a
variant. Biome keys are listed in the `biomes` section of the config.

## Project layout

```
config/            Default configuration (JSON)
docs/              Design document, roadmap, configuration reference
scenes/main.tscn   Entry scene (everything else is built in code)
scripts/
  core/            Config autoload
  world/           World data, generator, biomes, wind
  sim/             Simulation clock and systems (vegetation, ...)
  render/          Terrain, tile art, overlays, wind arrows, day/night
  ui/              Camera and HUD
  util/            Data structures (min-heap)
tools/             Helper scripts (world preview in Python)
assets/override/   Drop-in replacement art
```

## Running the simulation headless

```bash
godot --headless --path . res://tools/headless_sim.tscn -- 30        # 30 simulated days, prints populations per day
xvfb-run -a godot --path . --audio-driver Dummy --rendering-driver opengl3 --resolution 1280x720 \
    res://tools/capture.tscn -- 0.5 3.0 shot.png -1 13                 # screenshot (see the script for arguments)
```

## Tuning the world without Godot

```bash
pip install numpy pillow
python tools/preview_world.py config/default_config.json 777 preview.png
```

It prints the percentage of each biome and saves a PNG of the biome map. Its noise differs from Godot's, so
the exact map is not the same, but the distribution is representative.
