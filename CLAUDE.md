# Life in a Box — notes for Claude

Real-time ecosystem/evolution simulator. Godot 4.5+, GDScript, desktop app.
The full design is in `docs/DESIGN.md` (source of truth, including the milestone table),
post-v1 ideas in `docs/ROADMAP.md`, config reference in `docs/CONFIG.md`.

## Working with the owner
- The owner talks in **Spanish**; reply in Spanish. Everything in the repo (code, comments, docs,
  commits) is in **English**.
- The owner knows Python and is learning Godot: explain Godot-specific things briefly when relevant.
- Design decisions were agreed one question at a time. For new features, propose and ask before
  deviating from `docs/DESIGN.md`; record new decisions there (and deferred ones in `ROADMAP.md`).

## Conventions
- **Everything configurable**: tunables go in `config/default_config.json` (users override via
  `user://config.json`, deep-merged). Read them with `Config.get_float("a.b.c", default)` etc.
  Document new keys in `docs/CONFIG.md`.
- **Performance**: no node per creature/plant. Each simulation system owns its state as packed
  arrays (structure of arrays) and is updated in slices per tick. Render in batches
  (MultiMesh, single textures).
- **Copy-on-write pitfall**: never write `other_object.packed_array[i] = v` in a loop (it may copy
  the whole array each time). Write only to your own members; for reading other objects' arrays in
  hot loops, grab a local reference first. Return small new arrays instead of mutating a caller's.
- Simulation runs in fixed ticks (`SimClock`), decoupled from rendering; `scripts/main.gd` calls
  every system in `_sim_tick()`.
- Scene tree is built in code from `scripts/main.gd` (`scenes/main.tscn` is just the root).

## Status
- Milestones 1–4 are implemented and **run in Godot 4.5.1** without script errors (first checked after milestone 4).
  In the cloud environment Godot can be downloaded from the GitHub release and run headless; the owner allowed it.
  - `tools/headless_sim.tscn`: runs the simulation without rendering and prints populations per day
    (`godot --headless --path . res://tools/headless_sim.tscn -- <days> [seed]`). A scene, not `--script`,
    because autoloads (Config) are not visible to `--script` at compile time.
  - `tools/capture.tscn`: real screenshots with `xvfb-run` + `--rendering-driver opengl3 --audio-driver Dummy`.
  - `docs/.gdignore` keeps Godot from importing the doc images.
  - Speed: ~75 s of computation per simulated day at ~5,000 animals (a day lasts 120 s at x1).
- Open balance decision (milestone 4; latest status at the end of "Predation balance" in DESIGN.md): herbivores overshoot grass and the Hopper excludes Grazers/Foragers; see
  "Predation balance" in `docs/DESIGN.md` and the "Balance" options in `docs/ROADMAP.md`. The owner chose "no mating
  when hungry" (already in place), compensatory grass regrowth (did not fix it) and leaves eaten from the bottom up
  (fixed the Grazers). Carnivore fixes applied (retreat on wounds, young follow mother, healing while hungry,
  wounded caution) but Stalkers/Foragers still starve out. Ask before more changes.
- `tools/preview_world.py` is a NumPy replica of the world generator for tuning without Godot.
  Keep it in sync with `scripts/world/world_generator.gd` when changing the generator.
- Prefer the headless Godot run over Python replicas for balance: the replica missed real effects (e.g. plants
  starving from browsing).
- Balance was earlier checked with throwaway Python replicas of the plant and animal rules (not in the repo);
  see the "Feeding" and "Predation balance" notes in `docs/DESIGN.md` for the decisions that came out of it.
  A useful lesson: test species pairs in isolation (e.g. Hopper + Stalker) before the full set.
