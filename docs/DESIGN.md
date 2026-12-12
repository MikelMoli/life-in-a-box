# Life in a Box — Design document

> Living document. It records the decisions taken during the design phase.
> Items that are out of scope for v1 are listed in [ROADMAP.md](ROADMAP.md).

## General principles

- **Everything is configurable**: number of creatures, map size, rates and thresholds live in
  `config/default_config.json` (overridable from `user://config.json`), never hard-coded.
- **Tunable performance**: aim high and leave room to scale down.
- **Extensible design**: what is left out of v1 must be addable without rewriting the core.

## 1. Environment

- **View**: top-down 2D, pixel art in the style of classic RPGs, tile-based terrain.
- **Boundaries**: the world has borders (an island surrounded by sea).
- **Generation**: procedural, reproducible from a seed. Generator parameters are configurable.
- **Physical values per tile** (computed at generation time, fixed in v1):
  - **Altitude**: fractal noise relief.
  - **Temperature**: depends on latitude (colder towards the north of the map) and drops with altitude
    (lapse rate), so peaks are snowy.
  - **Humidity**: radiated by nearby water (rivers, lakes, sea) plus precipitation carried by the wind,
    with **rain shadow** behind mountains.
  - **Biome**: derived from altitude + temperature + humidity.
- **Biomes**: deep water, shallow water/coast, river, beach, grassland, forest, jungle, desert, swamp,
  mountain/rock, tundra, snow. Each one affects vegetation, movement cost and access to water.
  Properties are data-driven in the config.
- **Wind**:
  - **Base layer (fixed)**: a wind field shaped by the relief (it flows around mountains and is channelled
    through valleys). It is used for humidity and rain shadow.
  - **Variable layer**: smooth changes of direction and strength over time (gusts, turns) on top of the base.
    Amplitude is configurable.
- **Cycles**: day and night.
- **The environment is fixed in v1**, but prepared to become dynamic later.

## 2. Plants

- **Simple plants (resource)**: grass, algae, moss. They grow back depending on biome, temperature and
  humidity. No genes.
- **Evolving plants** (trees, bushes...), with genes that mutate:
  - Toxicity.
  - Seed weight (light: travels far with the wind but germinates worse; heavy: falls close but germinates better).
  - Temperature tolerance.
  - Humidity tolerance.
  - Possibly: growth speed, adult size, number of seeds.
- **Trade-offs**: no trait is free (toxicity costs energy and slows growth; generalists perform worse than
  specialists; big plants cost more maintenance but shade their neighbours; heavy seeds cost more each).
- **Leaves (decided after milestone 4)**: animals eat a plant's leaves, never the plant. Leaves work like grass
  but along the plant's height: they are stripped from the bottom up, so an animal only reaches the leaves below
  its own height (size / `plant_reach_factor`), and they regrow, faster when the plant is bare. A stripped plant
  photosynthesises less (grows and seeds less) but does not die from being eaten.
- **Local competition**: neighbouring plants shade each other (taller ones win), which regulates density
  locally instead of relying on the global cap.
- **Starting kinds** (config): fruit tree, berry bush, conifer. Each lineage keeps its kind's shape; genes evolve.
- **Reproduction** is asexual with mutation in v1 (pollination/sexual plants on the roadmap).

## 3. Animals

### Starting species

- Defined in the config, each with its own gene values. From then on everything evolves freely.

### Genes / traits

- **Diet (0–100)**: 0 herbivore, 50 omnivore, 100 carnivore. It affects digestion (efficiency with each food;
  generalists are less efficient) and behaviour (what it looks for when hungry). Animals at the ends of the
  spectrum ignore the food they digest too poorly: below ~18 they never hunt, above ~82 they never eat plants.
- **Reproduction (0–100)**: 0 always asexual, 100 always sexual; values in between are a probability.
- **Body**: size, speed, defence (shell/spikes), colour (camouflage), attack/ferocity.
- **Senses**: sight range, night vision.
- **Metabolism and environment**: temperature tolerance, habitat (land ↔ amphibious ↔ aquatic), toxin
  resistance, carrion tolerance.
- **Life**: lifespan, number of offspring (many weak ↔ few strong), time to maturity.
- **Behaviour**: aggressiveness/caution, sociability (herding/pack tendency).
- **Mutation rate** (see section 4).
- Every trait has a cost to keep the balance.

### Needs

- Hunger (energy), thirst, rest (sleep; diurnal/nocturnal), reproductive drive.
- **Mating takes time** (`mating_seconds`, 4 s by default; asexual reproduction too), shown with a heart over the
  animals. Being attacked or the partner leaving interrupts it, and no offspring is produced.

### Feeding (balance decisions from milestone 3)

- **Bite size scales with body size** (size^0.75): big animals eat faster, so being big is viable.
- **Reach**: an animal can only eat the part of a plant within its reach (its size vs the plant's size),
  so big herbivores browse trees that small ones cannot reach — a niche of their own.
  Since milestone 4 animals eat leaves from the bottom up (see "Leaves" in section 2): small animals strip tall
  trees bare up to their height and big ones still reach the canopy. Before, eating shrank and killed plants, so
  Hoppers and Grazers wiped out the trees.
- Animals stop eating when the food on the tile runs low and go look for more (instead of nibbling regrowth).
- Wandering is slow; most movement happens when going somewhere (food, water, mate), since movement costs
  energy proportional to size.
- Without predators (milestone 4), the small fast-breeding herbivore tends to outcompete the others and
  carnivores can only scavenge. This is expected and is what predation is meant to balance.

### Predation balance (milestone 4)

Checked with a throwaway NumPy replica of the animal rules (not in the repo), 60 simulated days:

- **Trophic efficiency below 100 %**: a corpse holds size × 1.0 meat (was 2.0) and meat gives 1.0 energy per unit
  (was 1.5). Before, eating a Hopper gave a Stalker more energy than the Hopper itself held, and predators boomed
  and exterminated every prey within ~3 weeks.
- **Predators breed slower than their prey**: Stalker litter 2 (was 3) and maturity 10 days (was 7). With the old
  values Stalkers went from 60 to ~450 in 12 days and wiped out the Hoppers even with no other species around.
- **Prey is not free food**: sleeping animals may hear a hunter very close, and a prey that spots a hunter warns
  its herd (sociability). Without this, nocturnal Stalkers fed almost only on sleeping Hoppers and overshot.
- **Packs only for big game** (`pack_join_min_prey_size`): sharing a Hopper among four Stalkers starved them all.
- **Result**: the Hopper–Stalker pair now coexists for 60 days in the replica (two seeds), but as wide
  boom-and-bust cycles (Hoppers ~120 → ~4,400–5,000, Stalkers ~40 → ~300) rather than a steady state, and the
  Hopper peaks can touch the 5,000 cap, so the cap is not yet fully out of the picture.
- **Open issue — herbivore overshoot**: every herbivore (even Grazers alone) multiplies until grass and plants
  collapse (mean grass ~0.13), and at that level only the Hopper can live. Hoppers multiply so fast (×15 in
  8 days) that they crash the grass before predation can respond, so in the replica Grazers and Foragers still die
  out by day ~20 and the four-species coexistence is not reached yet. Candidate fixes are listed in
  [ROADMAP.md](ROADMAP.md) under "Balance" and need a decision (they change milestone 3 feeding rules or the
  starting species).
- **Decided after milestone 4**:
  - *No mating when hungry* was chosen to stop herbivores breeding when food is scarce; it was already in place
    (`mating_energy_fraction`: an animal only seeks a mate with ≥ 60 % energy), so it stays as is.
  - *Compensatory grass regrowth* (root reserves): grazed grass regrows faster, rate × (1 + 4 × (1 − grass)),
    with the base rate lowered from 0.25 to 0.07 per day, so a bare tile regrows about as fast as before and a
    full one slower. In the replica it does not change who wins: extra grass only feeds more herbivores (mean grass
    stays ~0.13). Stronger regrowth kept Grazers alive but pushed the total population onto the 5,000 cap, so the
    chosen values keep Hoppers below ~3,600 and the cap out of play. Grazers and Foragers still die out by day ~20.
  - *Leaves* (see section 2): this fixed the Grazers. In the replica Hoppers (~3,000) and Grazers (~1,000) now
    coexist for 60 days and plants stay around 5,000 (they used to fall to ~180).
- **Carnivore diagnosis** (replica with per-hunt and per-death statistics): Stalkers found prey but 50–60 % of
  their Hopper hunts were abandoned "badly hurt" because the retreat rule looked at health, which also drops from
  hunger. Also: two thirds of dead Stalkers were young starving on their own; ~70 % carried wounds (from Grazers
  and Foragers) that could not heal while hungry; Foragers out-hunt them for Hoppers. Four fixes were applied:
  retreat on combat wounds only, young follow and eat with their mother, wounds heal (slower) while hungry,
  wounded animals are more cautious. Hunt success on Hoppers went from 16 % to 35 % and abandoned-hurt hunts from
  50–60 % to under 10 %.
- **Still open**: with all four species Stalkers still die out around day 20 (young still two thirds of their
  deaths; Foragers out-number and out-hunt them), Foragers fade later, and the early population peak touches the
  5,000 cap. Hoppers + Grazers coexist.
- **Niche separation tried (not adopted)**: making the Forager more vegetarian (diet 30 or 25, optionally less
  aggressive) so it stops competing with the Stalker. It did not help: the Forager then competes with Hoppers for
  grass and dies out first, and the Stalker still fades afterwards (≈ 60 → 7 by day 45). So competition with the
  Forager is not the root cause. Next step agreed: run the game in Godot before more tuning, since all of this
  comes from an approximate replica.
- **First real runs in Godot 4.5.1** (headless, `tools/headless_sim.tscn`, seed 12345, 30 days): no script
  errors. Found and fixed a bug: eating leaves also drained the plant's stored energy, so browsed plants starved.
  After the fix the real game still differs from the replica: plants decline slowly (2,000 → ~160 by day 30, as
  bare plants photosynthesise too little to pay their upkeep), Grazers follow them (9 left), Hoppers reach the
  5,000 cap by day ~22 with mean grass 0.08, Foragers ~85, Stalkers recover to ~80 once Hoppers are abundant.
  Next tuning candidates: plants surviving browsing better (higher `bare_photosynthesis` or faster leaf
  regrowth) and the Hopper reaching the cap.
- **Ambush, timed mating, no sleeping in water** (Godot 4.4.1, seed 12345, 20 days). With the ambush killing any
  sleeping prey, Stalker packs wiped out the Grazers by day ~10. Limited to prey up to the hunter's size: Grazers
  hold (120 → ~280 → 154 on day 20), plants stay at ~2,000, the Hopper peaks at ~2,950 (day 14, far from the cap)
  and then falls to ~690 as Stalkers climb to ~366: a predator-prey cycle, its outcome still unknown past day 20.
  Foragers die out by day 19 (squeezed between Hoppers on grass and Stalkers on meat).
- **60 days** (same setup plus the look-ahead escape, seed 12345): the Hopper peaks at ~4,490 on day 12 (close to
  the cap) and crashes to ~300; Stalkers rise to ~375 (day 23), dip to ~195 (day 35) and rise again to ~415
  (day 55), ending with more Stalkers (338) than Hoppers (308), with 94 Grazers. Grazers survive
  (low point ~17, back to ~100). Foragers die out by day 21. Plants decline steadily (2,580 → 217) even when
  herbivores are few: open question whether Stalkers living on plants (16 % efficiency) explain it. Deaths:
  predation 22,453, starvation 6,443, combat 981.
- **What each species eats** (same run, measured with the food stats of `tools/headless_sim.tscn`): from day 20 to 60
  Stalkers got ~57 % of their energy from grass and ~12 % from plants, and stripped ~90 % of all the leaves eaten
  (their 16 % plant efficiency means ~6× more biomass per unit of energy than a herbivore). Plants die mostly of
  starvation (2,585, vs 1,073 of old age), i.e. from being stripped bare. Confirmed: Stalkers survive on vegetation
  when prey is scarce, which keeps too many of them alive and destroys the plants.
  **Decision**: `min_plant_efficiency` (0.25), the mirror of `min_meat_efficiency`: animals that get less than 25 %
  from vegetation never eat grass or plants (diet above ~82). Stalkers (90) become strict carnivores (prey and
  carrion); it applies the same way to evolved species.
  Result (60 days, seed 12345): Stalkers stay low (~30–65) and eat 99 % meat until day ~30 (later some lineages
  evolve a diet below 82 and graze a little). Foragers take over (~960 by day 60) on grass, plants and Hoppers;
  Hoppers fall to ~120. Plants still collapse (2,500 → 79), now stripped by Grazers and Foragers (2,400 plants
  starved vs 800 of old age), and Grazers die out by day 60. So stripped plants starving is the next problem,
  whoever eats them: bare plants (`bare_photosynthesis` 0.3) cannot pay their upkeep.
- **Plants surviving browsing** (6 variants in parallel, 60 days, seed 12345, via the overrides file of
  `tools/headless_sim.tscn`). Every variant saves the plants; what differs is who wins:

  | Variant | Day 60: Hopper / Grazer / Forager / Stalker / plants |
  |---|---|
  | bare 0.6 | 854 / 58 / 2308 / 0 / 1446 |
  | bare 0.6, starvation 6 days | 745 / 82 / 1794 / 24 / 1547 |
  | bare 0.8 | 901 / 140 / 1712 / 4 / 3845 |
  | bare 1.0 | 997 / 143 / 2164 / 6 / 6682 |
  | bare 0.6, leaf regrowth 0.15 | 1156 / 3 / 470 / 625 / 2989 |
  | **bare 0.8, leaf regrowth 0.15 (adopted)** | 3646 / 397 / 824 / 129 / 4310 |

  With slow leaf regrowth Foragers take over and Stalkers die out. The adopted one keeps all four species
  steady from day ~20 to 60 (plants ~4,300) **but the total sits at the 5,000 cap** (from day ~30), so the cap
  still decides. Next: find what should hold herbivores below the cap (e.g. fewer offspring when food is scarce,
  or the Hopper's litter), then check other seeds.
- **Too many herbivores** (after prey switching and no cannibalism; 6 variants, seed 12345, stopped at day ~25
  of 60, so not conclusive). Day ~25, Hopper / Grazer / Forager / Stalker:
  current 934 / 269 / 2402 / 34 (Foragers dominate); grass compensatory regrowth 2.0: 642 / 505 / 1831 / 43;
  **compensatory regrowth 1.0: 1380 / 780 / 1066 / 184 (most even, best candidate)**; grass energy 0.18:
  2453 / 971 / 986 / 82; Hopper litter 3: 1265 / 1174 / 1201 / 20; compensatory 2.0 + leaf regrowth 0.1:
  445 / 418 / 1464 / 4 (day 34). Next: run compensatory 1.0 (and combinations) to day 60 and on other seeds.

### Combat and hunting

- **Attack** = ability to cause damage; **aggressiveness** = willingness to take risks.
- **Health and wounds**: hit points depend on size and defence. Wounds heal slowly and are a handicap
  (slower, more vulnerable).
- **Hunting decision** (individual): reward (meat, by prey size) vs. risk (prey attack/defence vs. own),
  hunger and number of pack mates nearby.
- **Packs**: the attack is collective (blows add up), but the prey defends individually (it hits one specific
  attacker, who takes the full wound). Meat is shared.

#### How it works (milestone 4)

- **Hit points** = size × (1 + defence). Combat damage per second = (small floor + attack) × size^0.75, scaled by
  the attacker's health and reduced by the target's defence (up to 60 % at defence 1).
- **Wounds**: every point of combat damage lowers health and adds the same amount of wound. Health cannot recover
  past 1 − wounds, and wounds heal slowly (only while fed). Wounds slow the animal down and make it take more
  damage. Sickness (poisonous plants, rotten meat) slows it down too.
- **Hunting decision**: only animals with enough meat efficiency (diet) hunt. When hungry, each one compares the
  best food in sight with every possible prey in sight:
  score = meat (prey size, split among the pack) × chance to catch it (speed ratio; a sleeping prey is a sure
  catch) − caution × expected wound. The expected wound comes from a simulated fight: time for the pack to kill the
  prey × the prey's damage against this hunter's defence, times the chance of being the one it fights back
  (1 / pack size), plus a penalty if that wound could kill it. Caution = (1 − aggressiveness), reduced by hunger.
  Kin (same lineage and genetically compatible) are never prey.
- **Packs**: pack mates are awake kin within a few tiles; they count weighted by the sociability of both. When an
  animal starts a hunt, each pack mate that is hungry enough joins with probability = its sociability, but only
  for big game (prey at least 0.6 × the hunter's size); small prey is hunted alone and not shared.
  The prey strikes back at the first attacker that reached it (until it loses contact). When the prey dies every
  hunter goes to its corpse, so the meat is shared.
- **Escape**: a prey runs when it sees its hunter, and keeps running while that hunter is still hunting nearby.
  It **warns its herd**: kin nearby run too, with probability sociability × sociability, so herding protects.
  It picks its escape route looking a few tiles ahead in every direction: it prefers running away from the
  hunter, but through ground it can cross and cross fast, so it turns before deep water, cliffs or slow water
  instead of getting stuck against them. Only when every direction is blocked is it cornered: it stays and fights.
- **Switching prey**: every decision interval a hunter checks for another prey of the same species, not bigger,
  at less than 60 % of the distance to its target (`retarget_distance_ratio`), and switches to it.
- **No cannibalism**: animals never hunt their own species nor eat corpses of their own species (a corpse
  remembers its species; a pile of several species counts as none).
- **Sleeping animals are vulnerable**: they do not see hunters, only may hear them when very close. A hunter that
  reaches a sleeping animal no bigger than itself kills it outright (ambush; the herd nearby may wake up). Bigger
  sleeping prey only take a heavy first blow (×`sleeping_damage_multiplier`) and wake up: without this limit,
  Stalker packs wiped out the sleeping Grazers in ~10 days. Nocturnal hunters thus find a niche in diurnal prey,
  and vice versa. (`ambush_kills_sleeping` can turn the ambush off; `ambush_max_prey_size_ratio` sets the limit.)
- **Sleeping place**: land animals do not sleep in water; when tired in water they walk to the nearest dry tile
  first. Aquatic and amphibious animals (habitat ≥ 0.5) can sleep anywhere.
- **Swimming**: land animals move slowly in water (35 % speed) and each tile costs 3× the energy; aquatic animals
  swim fast at the normal cost.
- Hunters give up after a while, when the prey gets away or when their combat wounds are serious (aggressive ones
  hold on longer). Hunger does not count: a starving hunter keeps trying. Wounded animals are more cautious when
  choosing prey.
- Wounds heal at full speed when fed, slower when hungry, not at all when starving.
- **Young follow their mother** (within a couple of tiles) and eat with her when she is eating, so young hunters
  share her kills until they grow up.

### Interim sprites (before milestone 6)

- Each animal's body sprite is picked from its genes, so it follows evolution: carnivore (diet ≥ 70, lean, long
  tail), omnivore (diet ≥ 30, stocky, striped), big herbivore (size ≥ 1, long legs and antlers), small herbivore
  (long ears). Plants keep their per-kind shapes (fruit trees now show fruit). Milestone 6 replaces this with
  sprites composed from every gene.

### Decision making

- **Hybrid**: programmed behaviours (eat, drink, flee, hunt, look for a mate, sleep...) + a small evolving
  neural network that chooses which one to run.
- Config option to disable the network and use rules with genetic weights only.
- Decisions are staggered across frames; perception uses a spatial grid.

### Death and carrion

- The corpse stays on the map: **fresh meat** → **rotten meat** → disappears.
- Rotten meat makes animals without enough **carrion tolerance** sick.
- **Sickness/poisoning** (shared system with poisonous plants): gradual health loss, slowness, slow recovery.

## 4. Evolution

- **Evolving mutation rate**: an inheritable gene that also mutates, with min/max in the config.
- **Asexual**: copy of the parent + mutations.
- **Sexual**: each gene comes from one parent or is a blend of both, plus mutations. More varied offspring.
- **Automatic species**: two individuals can breed if their genetic distance is below a configurable threshold.
  The system groups compatible individuals and detects new species (evolutionary tree).

## 5. Visualisation

- **Sprites composed of parts** (body, legs, head, extras, eyes) generated from the genes:
  size → sprite size; diet → head/mouth shape; speed → long legs, slender body; defence → shell/spikes;
  attack → horns/claws/fangs; colour → body colour; night vision → big eyes; habitat → fins;
  carrion tolerance → detail (bare neck); age → smaller young.
  - Each visible trait is split into **levels** (4–8, configurable), with continuous adjustment in between
    (scale, hue).
  - Cache of existing combinations.
  - Optional lineage colour to tell species apart.
- **Evolving plants** look according to their genes: toxicity → warning colours; seed weight → fleshy fruit or
  fluffy seeds; temperature → needle leaves ↔ broad leaves; humidity → succulent ↔ leafy; size → bush ↔ tree.
- **Mixed art**: parts are generated by code by default and can be replaced with hand-drawn images by dropping
  them into an override folder (terrain too).
- **Camera**: free with zoom, level of detail by distance (far: colour dots and colour map; near: full pixel art),
  follow a selected animal.
- **Overlay layers**: temperature, humidity, altitude, wind (real-time arrows/particles), vegetation density,
  species, diet, any gene, corpses/carrion.
- **Day/night lighting** (bluish dark at night, warm tones at dawn and dusk).

## 6. User interaction (v1)

- **Time control**: pause, resume, step, speeds (x1, x2, x5, x10...) and a max-speed mode.
- **Observation**: inspect animals and plants (genes, state, age, offspring, species), family tree of an
  individual, statistics.
  - **Delete** button in the selected individual's panel.
- **Statistics (v1)**:
  - Population per species right now.
  - Population per species over time (history chart).
  - Phylogenetic tree (branching, appearance and extinction of species).
  - Food web (who eats whom, energy flows).
  - Total resources (vegetation, carrion, evolving plants).
- **Management**: save/load simulations, export data to CSV, screenshots and video recording.
- Configuration through files.

## 7. Stack

- **Engine**: Godot 4, desktop application (Windows/Linux/macOS).
- **Language**: GDScript.
- **Performance-oriented architecture**:
  - No node per creature: the simulation lives in its own data structures.
  - Data in packed arrays (`PackedFloat32Array`, `PackedInt32Array`...), one column per attribute
    (structure of arrays). Each system owns and writes its own arrays.
  - Batched drawing with `MultiMeshInstance2D` for creatures; terrain with `TileMapLayer`.
  - Spatial grid for perception; decisions staggered across frames.
  - Simulation decoupled from rendering (fixed step), which enables the max-speed mode.
  - Simulation core isolated behind a clear interface so the heaviest parts can be ported to C# or GDExtension
    if GDScript falls short.

## 8. Reference hardware and defaults

### Reference PC

- GPU: NVIDIA RTX 4060 Ti 16 GB
- CPU: AMD Ryzen 9 9900X (12 cores / 24 threads, 4.4–5.6 GHz)
- RAM: 64 GB

2D rendering is no load for this GPU. The bottleneck will be the CPU (GDScript runs the main logic on one thread);
the 9900X has very high per-core performance. Optimisation option: spread perception and decisions across cores
with `WorkerThreadPool`.

### Defaults (configurable)

- Map: 256×256 tiles.
- Starting animals: ~500 in 4 species:
  - Small, fast herbivore, rabbit-like (diet 5).
  - Large, tough herbivore, deer/elk-like (diet 10).
  - Medium omnivore (diet 50).
  - Social carnivore that hunts in packs, wolf-like (diet 90).
- Starting evolving plants: ~2,000, of 2–3 kinds.
- Full day: 2 minutes at x1.
- Maximum animal population: 5,000 (safety cap; to be raised after performance tests).

## 9. Milestones

| # | Milestone | Status |
|---|-----------|--------|
| 1 | Project skeleton, config system, world generation (relief, rivers, lakes, wind, climate, biomes), terrain rendering with LOD, camera, day/night, data overlays, wind arrows, simple grass, time controls | ✅ Implemented (pending first run in Godot) |
| 2 | Evolving plants: genome, growth, local shading competition, seeds carried by the wind, germination by tolerances, plant overlays | ✅ Implemented (pending first run in Godot) |
| 3 | Animals I: genome, needs (hunger, thirst, rest), movement, eating grass/plants/carrion, asexual/sexual reproduction, mutation, death and corpses, batched rendering | ✅ Implemented (pending first run in Godot) |
| 4 | Animals II: diet spectrum, hunting and combat, packs, carrion, sickness and toxins | ✅ Implemented (pending first run in Godot; four-species balance still open, see "Predation balance") |
| 5 | Hybrid brain (rules + small neural network), automatic species detection | ⏳ |
| 6 | Procedural creature and plant sprites from genes, art overrides, species/diet/gene overlays | ⏳ |
| 7 | Inspection panel, selection/follow, delete, family tree | ⏳ |
| 8 | Statistics: population now and over time, phylogenetic tree, food web, resources | ⏳ |
| 9 | Save/load, CSV export, screenshots and video | ⏳ |
| 10 | Performance pass (profiling, `WorkerThreadPool`, raising population caps) | ⏳ |
