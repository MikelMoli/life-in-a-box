# Roadmap (beyond v1)

Ideas agreed during design that are intentionally left out of the first version.
The architecture should keep them easy to add.

## Environment
- **Seasons**: varying temperature and plant growth; hibernation, migration, fat reserves.
- **Long-term climate change**: ice ages, warming, biomes shifting over thousands of generations.
- **Dynamic environment**: vegetation changes humidity, overgrazed forest turns into grassland, etc.
- **Soil nutrients** from decomposed corpses that boost plant growth.

## Plants
- Pollination and sexual reproduction for evolving plants.
- Seeds carried by animals (fruit eaten, seeds dropped elsewhere).

## Animals
- Herd cohesion: social animals actively stay together (today they only warn each other).
- Defending kin: herd or pack mates joining a fight to protect an attacked member.
- Parental care beyond following and sharing meals: parents bringing food, defending their young.
- Territoriality and fights between members of the same species (mates, territory).
- More starting species, only for niches nobody fills today, so they add diversity instead of competition:
  an aquatic or amphibious animal (the habitat gene already exists), a nocturnal herbivore. Adding one is a config
  entry (`animals.species`), no code. Most new species should come from evolution (species detection, milestone 5).

## Balance (open decision from milestone 4)
Herbivores overshoot their food and the Hopper excludes the other herbivores before predators can respond.
Candidate fixes, to be decided:
- Slower Hopper breeding (litter 3 or maturity 4–5 days) and/or more starting Stalkers.
- (Tried: compensatory grass regrowth. It raises herbivore numbers, not coexistence.)
- An advantage for big grazers at low grass (lower "worth going for" threshold, longer reach of travel).
- (Done: leaves that regrow, eaten from the bottom up. Grazers now coexist with Hoppers.)
- Still open: carnivores and omnivores (Stalkers, Foragers) starve out; the early peak touches the population cap.
  (Done: retreat on wounds only, young follow their mother, healing while hungry, wounded caution. They raised
  hunting success but did not save the Stalkers.)

## Interaction
- Visual species editor.
- Full "god mode": drop creatures, trigger events (plagues, fires, droughts, abundance), change parameters live.
- World configuration from the UI (size, seed, water percentage...).

## Statistics
- Records (oldest animal, longest-lived species, lineage with most descendants...).
- Evolution of each trait over time (mean and spread per species).
- Distribution of a trait (histogram).
- Causes of death per species.
