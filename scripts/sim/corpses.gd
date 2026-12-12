class_name Corpses
extends RefCounted
## Corpses left by dead animals.
##
## A corpse is fresh meat for [code]fresh_days[/code], then rotten meat for
## [code]rot_days[/code], then it disappears. Rotten meat makes animals
## without enough carrion tolerance sick (handled by [Animals]).
##
## One corpse per tile: a death on an occupied tile adds meat to the existing
## corpse. Dense storage with swap-remove, plus a tile -> corpse map.

var capacity: int
var count := 0
var tile := PackedInt32Array()
var meat := PackedFloat32Array()
var age_days := PackedFloat32Array()
## Species of the dead animal (-1 for a pile of several species), so that
## animals do not eat their own kind.
var species := PackedInt32Array()
## Tile index -> corpse index, or -1.
var tile_corpse := PackedInt32Array()

var fresh_days: float
var rot_days: float
var meat_per_size: float


func _init(world: WorldData) -> void:
	capacity = maxi(Config.get_int("corpses.max_corpses", 3000), 1)
	fresh_days = Config.get_float("corpses.fresh_days", 1.0)
	rot_days = Config.get_float("corpses.rot_days", 3.0)
	meat_per_size = Config.get_float("corpses.meat_per_size", 2.0)
	tile.resize(capacity)
	meat.resize(capacity)
	age_days.resize(capacity)
	species.resize(capacity)
	tile_corpse.resize(world.size())
	tile_corpse.fill(-1)


## Leaves a corpse of an animal of [param size] and [param sp] (species) on tile [param t].
func add(t: int, size: float, sp: int) -> void:
	var amount := size * meat_per_size
	var c := tile_corpse[t]
	if c >= 0:
		meat[c] += amount
		if species[c] != sp:
			species[c] = -1
		age_days[c] = 0.0  # Fresh meat on top: treat the pile as fresh again.
		return
	if count >= capacity:
		return
	c = count
	count += 1
	tile[c] = t
	meat[c] = amount
	age_days[c] = 0.0
	species[c] = sp
	tile_corpse[t] = c


func is_rotten(c: int) -> bool:
	return age_days[c] >= fresh_days


## Eats up to [param amount] of meat from corpse [param c]; returns the amount eaten.
func eat(c: int, amount: float) -> float:
	var eaten := minf(meat[c], amount)
	meat[c] -= eaten
	if meat[c] <= 0.001:
		_remove(c)
	return eaten


func tick(day_fraction: float) -> void:
	var c := 0
	var limit := fresh_days + rot_days
	while c < count:
		age_days[c] += day_fraction
		if age_days[c] >= limit:
			_remove(c)
			continue
		c += 1


func _remove(c: int) -> void:
	tile_corpse[tile[c]] = -1
	var last := count - 1
	if c != last:
		tile[c] = tile[last]
		meat[c] = meat[last]
		age_days[c] = age_days[last]
		species[c] = species[last]
		tile_corpse[tile[c]] = c
	count -= 1


func total_meat() -> float:
	var s := 0.0
	for c in count:
		s += meat[c]
	return s
