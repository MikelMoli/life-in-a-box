class_name PlantRenderer
extends Node2D
## Draws evolving plants and seeds in flight with MultiMesh (one draw call per
## plant kind, plus one for seeds) instead of one node per plant.
##
## Plant looks (until the full gene-based sprites of milestone 6):
## - Shape by kind: round tree, low bush, conifer (cycled for extra kinds).
## - Colour from genes: toxic plants shift towards warning purple/red, plants
##   adapted to dry places towards yellowish, humid ones towards deep green.
## - Size from growth and adult size.

const REFRESH_SECONDS := 0.2
const SEED_PIXELS := 3.0

var _plants: Plants
var _world_width: int
var _tile_size: float
var _kind_mm: Array[MultiMesh] = []
var _seed_mm: MultiMesh
var _timer := 0.0


func setup(plants: Plants, world: WorldData, tile_size: int) -> void:
	for child in get_children():
		child.queue_free()
	_kind_mm.clear()
	_plants = plants
	_world_width = world.width
	_tile_size = tile_size

	var plant_mesh := _quad(Vector2(-0.5, -1.0) * tile_size, Vector2(0.5, 0.0) * tile_size)
	for k in plants.kind_names.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_2D
		mm.use_colors = true
		mm.mesh = plant_mesh
		mm.instance_count = plants.capacity
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance2D.new()
		mmi.name = "Plants_%s" % plants.kind_keys[k]
		mmi.multimesh = mm
		mmi.texture = ImageTexture.create_from_image(_plant_image(k % 3, tile_size))
		add_child(mmi)
		_kind_mm.append(mm)

	_seed_mm = MultiMesh.new()
	_seed_mm.transform_format = MultiMesh.TRANSFORM_2D
	_seed_mm.use_colors = true
	_seed_mm.mesh = _quad(Vector2(-0.5, -0.5) * SEED_PIXELS, Vector2(0.5, 0.5) * SEED_PIXELS)
	_seed_mm.instance_count = plants.seed_capacity
	_seed_mm.visible_instance_count = 0
	var seeds := MultiMeshInstance2D.new()
	seeds.name = "Seeds"
	seeds.multimesh = _seed_mm
	add_child(seeds)
	_refresh_plants()


func _process(delta: float) -> void:
	if _plants == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = REFRESH_SECONDS
		_refresh_plants()
	_refresh_seeds()


func _refresh_plants() -> void:
	var counts := PackedInt32Array()
	counts.resize(_kind_mm.size())
	var w := _world_width
	var g_count := Plants.G
	# Local references: faster than reading the other object's properties
	# on every iteration (read-only, so no copy is made).
	var alive := _plants.alive
	var kind := _plants.kind
	var tile := _plants.tile
	var growth := _plants.growth
	var leaves := _plants.leaves
	var genes := _plants.genes
	for p in _plants.capacity:
		if alive[p] == 0:
			continue
		var k := kind[p]
		var mm := _kind_mm[k]
		var i := counts[k]
		counts[k] = i + 1
		var base := p * g_count
		var t := tile[p]
		var sc := 0.35 + growth[p] * genes[base + PlantGenome.ADULT_SIZE] * 0.9
		var pos := Vector2(t % w + 0.5, t / w + 1.0) * _tile_size
		mm.set_instance_transform_2d(i, Transform2D(0.0, Vector2(sc, sc), 0.0, pos))
		# Browsed plants (few leaves left) fade towards a bare brown.
		var col := _plant_color(genes, base).lerp(Color(0.55, 0.45, 0.32), (1.0 - leaves[p]) * 0.7)
		mm.set_instance_color(i, col)
	for k in _kind_mm.size():
		_kind_mm[k].visible_instance_count = counts[k]


func _refresh_seeds() -> void:
	var n := _plants.seed_count
	var sx := _plants.seed_pos_x
	var sy := _plants.seed_pos_y
	var sh := _plants.seed_height
	var sg := _plants.seed_genes
	for s in n:
		# Draw the seed raised by its height so it looks like it is flying.
		var pos := Vector2(sx[s], sy[s]) * _tile_size
		pos.y -= sh[s] * _tile_size * 0.5
		_seed_mm.set_instance_transform_2d(s, Transform2D(0.0, pos))
		var weight := sg[s * Plants.G + PlantGenome.SEED_WEIGHT]
		_seed_mm.set_instance_color(s, Color(1.0, 0.97, 0.85).lerp(Color(0.55, 0.35, 0.2), weight))
	_seed_mm.visible_instance_count = n


func _plant_color(genes: PackedFloat32Array, base: int) -> Color:
	var tox := genes[base + PlantGenome.TOXICITY]
	var hum := genes[base + PlantGenome.HUMIDITY_OPTIMUM]
	# Dry-adapted: yellow-green (hue 0.22); humid: deep green (0.36).
	var hue := lerpf(0.22, 0.36, hum)
	# Toxic: towards purple (0.83), with stronger saturation.
	hue = lerpf(hue, 0.83, smoothstep(0.3, 1.0, tox))
	var sat := lerpf(0.55, 0.85, tox)
	var val := lerpf(0.55, 0.9, tox)
	return Color.from_hsv(hue, sat, val)


func _quad(a: Vector2, b: Vector2) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Greyscale plant sprite (tinted per instance). shape: 0 tree, 1 bush, 2 conifer.
func _plant_image(shape: int, s: int) -> Image:
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	var trunk := Color(0.45, 0.35, 0.3)
	var outline := Color(0.12, 0.12, 0.12)
	var mid := s / 2
	match shape:
		0:  # Round tree: trunk + round canopy.
			for y in range(s - 4, s):
				img.set_pixel(mid, y, trunk)
				img.set_pixel(mid - 1, y, trunk)
			_disc(img, Vector2(mid - 0.5, s * 0.42), s * 0.36, outline)
			_disc(img, Vector2(mid - 0.5, s * 0.42), s * 0.30, Color(0.85, 0.85, 0.85))
			_disc(img, Vector2(mid - 2.0, s * 0.34), s * 0.12, Color.WHITE)
			# Fruits.
			for fr in [Vector2i(mid + 2, int(s * 0.36)), Vector2i(mid - 3, int(s * 0.55)), Vector2i(mid + 1, int(s * 0.6))]:
				img.set_pixel(fr.x, fr.y, Color(0.9, 0.45, 0.15))
				img.set_pixel(fr.x + 1, fr.y, Color(0.9, 0.45, 0.15))
		1:  # Bush: low and wide, with berries.
			_disc(img, Vector2(mid - 0.5, s * 0.72), s * 0.34, outline)
			_disc(img, Vector2(mid - 0.5, s * 0.72), s * 0.28, Color(0.82, 0.82, 0.82))
			_disc(img, Vector2(mid - 2.5, s * 0.64), s * 0.10, Color.WHITE)
			for b in [Vector2i(mid - 3, s - 5), Vector2i(mid + 2, s - 6), Vector2i(mid, s - 3)]:
				img.set_pixel(b.x, b.y, Color(0.75, 0.2, 0.25))
		_:  # Conifer: stacked triangle.
			for y in range(s - 3, s):
				img.set_pixel(mid, y, trunk)
				img.set_pixel(mid - 1, y, trunk)
			for y in range(1, s - 3):
				var half := int(float(y) / (s - 3) * (s * 0.42)) + 1
				for x in range(mid - half, mid + half):
					var edge := x == mid - half or x == mid + half - 1
					var c := outline if edge else (Color.WHITE if x < mid - 1 else Color(0.8, 0.8, 0.8))
					img.set_pixel(clampi(x, 0, s - 1), y, c)
	return img


func _disc(img: Image, c: Vector2, r: float, col: Color) -> void:
	for y in img.get_height():
		for x in img.get_width():
			if Vector2(x + 0.5, y + 0.5).distance_to(c) <= r:
				img.set_pixel(x, y, col)
