class_name AnimalRenderer
extends Node2D
## Draws all animals with a single MultiMesh.
##
## Until the gene-based composite sprites of milestone 6, every animal uses
## the same procedural critter sprite, tinted by its colour gene, scaled by its
## current size and mirrored to face its movement direction. Sleeping animals
## are drawn darker and slightly squashed.

var _animals: Animals
var _tile_size: float
var _mm: MultiMesh


func setup(animals: Animals, tile_size: int) -> void:
	for child in get_children():
		child.queue_free()
	_animals = animals
	_tile_size = tile_size
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_2D
	_mm.use_colors = true
	_mm.mesh = _quad(Vector2(-0.5, -1.0) * tile_size, Vector2(0.5, 0.0) * tile_size)
	_mm.instance_count = animals.capacity
	_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance2D.new()
	mmi.name = "AnimalsMesh"
	mmi.multimesh = _mm
	mmi.texture = ImageTexture.create_from_image(_critter_image(tile_size))
	add_child(mmi)


func _process(_delta: float) -> void:
	if _animals == null:
		return
	var alive := _animals.alive
	var px := _animals.pos_x
	var py := _animals.pos_y
	var dx := _animals.dir_x
	var act := _animals.action
	var genes := _animals.genes
	var wounds := _animals.wounds
	var g_count := Animals.G
	var n := 0
	for a in _animals.high_water:
		if alive[a] == 0:
			continue
		var base := a * g_count
		var sc := 0.6 + _animals.size_of(a) * 0.5
		var sleeping := act[a] == Animals.Action.SLEEP
		var flip := -1.0 if dx[a] < 0.0 else 1.0
		var sy := sc * (0.8 if sleeping else 1.0)
		var pos := Vector2(px[a], py[a] + 0.35) * _tile_size
		_mm.set_instance_transform_2d(n, Transform2D(Vector2(sc * flip, 0.0), Vector2(0.0, sy), pos))
		var hue := genes[base + AnimalGenome.COLOR_HUE]
		var col := Color.from_hsv(hue, 0.65, 0.95)
		var wound := wounds[a]
		if wound > 0.0:
			col = col.lerp(Color(0.85, 0.1, 0.1), minf(wound * 1.5, 0.8))
		if sleeping:
			col = col.darkened(0.45)
		_mm.set_instance_color(n, col)
		n += 1
	_mm.visible_instance_count = n


func _quad(a: Vector2, b: Vector2) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Side-view four-legged critter facing right, light grey (tinted per instance).
func _critter_image(s: int) -> Image:
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	var outline := Color(0.1, 0.1, 0.1)
	var body := Color(0.85, 0.85, 0.85)
	var light := Color.WHITE
	var f := s / 16.0
	# Legs.
	for lx in [4, 6, 10, 12]:
		for y in range(int(12 * f), s):
			_px(img, int(lx * f), y, outline)
	# Body (ellipse) with outline.
	_ellipse(img, Vector2(8, 9.5) * f, Vector2(5.5, 3.2) * f, outline)
	_ellipse(img, Vector2(8, 9.5) * f, Vector2(4.6, 2.4) * f, body)
	_ellipse(img, Vector2(7, 8.6) * f, Vector2(2.5, 1.0) * f, light)
	# Head.
	_ellipse(img, Vector2(13, 6.5) * f, Vector2(2.6, 2.4) * f, outline)
	_ellipse(img, Vector2(13, 6.5) * f, Vector2(1.8, 1.6) * f, body)
	# Ear, eye and tail.
	_px(img, int(12 * f), int(3 * f), outline)
	_px(img, int(12 * f), int(4 * f), outline)
	_px(img, int(14 * f), int(6 * f), outline)
	_px(img, int(2 * f), int(8 * f), outline)
	_px(img, int(1 * f), int(7 * f), outline)
	return img


func _ellipse(img: Image, c: Vector2, r: Vector2, col: Color) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var d := Vector2((x + 0.5 - c.x) / r.x, (y + 0.5 - c.y) / r.y)
			if d.length_squared() <= 1.0:
				img.set_pixel(x, y, col)


func _px(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, col)
