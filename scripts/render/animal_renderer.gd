class_name AnimalRenderer
extends Node2D
## Draws all animals with MultiMesh: one draw call per body type, plus one for
## the hearts shown over animals that are mating.
##
## Body type is chosen per animal from its genes (so it follows evolution, not
## the starting species): carnivores get a lean predator body, omnivores a
## stocky one, big herbivores long legs and antlers, small herbivores long ears.
## Thresholds are in the config (rendering.animal_sprites). The full
## gene-composed sprites come in milestone 6.
##
## Sprites are greyscale, tinted by the colour gene, scaled by current size and
## mirrored to face the movement direction. Sleeping animals are drawn darker
## and squashed; wounded ones turn red.

enum Body { SMALL_HERBIVORE, BIG_HERBIVORE, OMNIVORE, CARNIVORE }
const BODY_COUNT := 4

var _animals: Animals
var _tile_size: float
var _body_mm: Array[MultiMesh] = []
var _heart_mm: MultiMesh
var _carnivore_diet: float
var _omnivore_diet: float
var _big_size: float
var _time := 0.0


func setup(animals: Animals, tile_size: int) -> void:
	for child in get_children():
		child.queue_free()
	_body_mm.clear()
	_animals = animals
	_tile_size = tile_size
	_carnivore_diet = Config.get_float("rendering.animal_sprites.carnivore_diet", 70.0)
	_omnivore_diet = Config.get_float("rendering.animal_sprites.omnivore_diet", 30.0)
	_big_size = Config.get_float("rendering.animal_sprites.big_herbivore_size", 1.0)
	var mesh := _quad(Vector2(-0.5, -1.0) * tile_size, Vector2(0.5, 0.0) * tile_size)
	for body in BODY_COUNT:
		var mm := _new_multimesh(mesh, animals.capacity)
		var mmi := MultiMeshInstance2D.new()
		mmi.name = "Animals_%d" % body
		mmi.multimesh = mm
		mmi.texture = ImageTexture.create_from_image(_body_image(body, tile_size))
		add_child(mmi)
		_body_mm.append(mm)
	var heart_px := tile_size * 0.6
	_heart_mm = _new_multimesh(_quad(Vector2(-0.5, -0.5) * heart_px, Vector2(0.5, 0.5) * heart_px), animals.capacity)
	var hearts := MultiMeshInstance2D.new()
	hearts.name = "Hearts"
	hearts.multimesh = _heart_mm
	hearts.texture = ImageTexture.create_from_image(_heart_image(8))
	add_child(hearts)


func _new_multimesh(mesh: Mesh, count: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	return mm


func _process(delta: float) -> void:
	if _animals == null:
		return
	_time += delta
	# Local references: read-only, so no copies are made.
	var alive := _animals.alive
	var px := _animals.pos_x
	var py := _animals.pos_y
	var dx := _animals.dir_x
	var act := _animals.action
	var genes := _animals.genes
	var wounds := _animals.wounds
	var g_count := Animals.G
	var counts := PackedInt32Array()
	counts.resize(BODY_COUNT)
	var hearts := 0
	var bob := sin(_time * 6.0) * 1.5
	for a in _animals.high_water:
		if alive[a] == 0:
			continue
		var base := a * g_count
		var body := _body_of(genes, base)
		var i := counts[body]
		counts[body] = i + 1
		var sc := 0.6 + _animals.size_of(a) * 0.5
		var sleeping := act[a] == Animals.Action.SLEEP
		var flip := -1.0 if dx[a] < 0.0 else 1.0
		var sy := sc * (0.8 if sleeping else 1.0)
		var pos := Vector2(px[a], py[a] + 0.35) * _tile_size
		_body_mm[body].set_instance_transform_2d(i, Transform2D(Vector2(sc * flip, 0.0), Vector2(0.0, sy), pos))
		var col := Color.from_hsv(genes[base + AnimalGenome.COLOR_HUE], 0.65, 0.95)
		var wound := wounds[a]
		if wound > 0.0:
			col = col.lerp(Color(0.85, 0.1, 0.1), minf(wound * 1.5, 0.8))
		if sleeping:
			col = col.darkened(0.45)
		_body_mm[body].set_instance_color(i, col)
		if act[a] == Animals.Action.MATE:
			var hp := pos + Vector2(0.0, -sc * _tile_size * 1.05 + bob)
			_heart_mm.set_instance_transform_2d(hearts, Transform2D(0.0, hp))
			_heart_mm.set_instance_color(hearts, Color.WHITE)
			hearts += 1
	for body in BODY_COUNT:
		_body_mm[body].visible_instance_count = counts[body]
	_heart_mm.visible_instance_count = hearts


func _body_of(genes: PackedFloat32Array, base: int) -> int:
	var diet := genes[base + AnimalGenome.DIET]
	if diet >= _carnivore_diet:
		return Body.CARNIVORE
	if diet >= _omnivore_diet:
		return Body.OMNIVORE
	if genes[base + AnimalGenome.SIZE] >= _big_size:
		return Body.BIG_HERBIVORE
	return Body.SMALL_HERBIVORE


func _quad(a: Vector2, b: Vector2) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# ---- Procedural sprites (16x16 design grid, facing right, feet at the bottom) -------------

const OUTLINE := Color(0.1, 0.1, 0.1)
const BODY := Color(0.85, 0.85, 0.85)
const LIGHT := Color(1.0, 1.0, 1.0)
const SHADE := Color(0.62, 0.62, 0.62)


func _body_image(body: int, s: int) -> Image:
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	var f := s / 16.0
	match body:
		Body.SMALL_HERBIVORE:  # Rabbit-like: round body, long upright ears, puffy tail.
			for lx in [5, 9]:
				_line(img, Vector2(lx, 13), Vector2(lx, 15), OUTLINE, f)
			_outlined(img, Vector2(7, 11), Vector2(4.2, 3.0), f)
			_ellipse(img, Vector2(6, 10), Vector2(2.0, 0.9), LIGHT, f)
			# Ears.
			_ellipse(img, Vector2(10.8, 4.2), Vector2(1.0, 2.8), OUTLINE, f)
			_ellipse(img, Vector2(10.8, 4.4), Vector2(0.4, 2.2), BODY, f)
			_ellipse(img, Vector2(12.6, 4.0), Vector2(1.0, 2.8), OUTLINE, f)
			_ellipse(img, Vector2(12.6, 4.2), Vector2(0.4, 2.2), BODY, f)
			_outlined(img, Vector2(12, 8.5), Vector2(2.5, 2.3), f)
			_ellipse(img, Vector2(2.6, 10), Vector2(1.5, 1.4), LIGHT, f)
			_px(img, 13, 8, OUTLINE, f)
		Body.BIG_HERBIVORE:  # Deer-like: long legs, neck, antlers.
			for lx in [3, 5, 9, 11]:
				_line(img, Vector2(lx, 10), Vector2(lx, 15), OUTLINE, f)
			_outlined(img, Vector2(7, 8.5), Vector2(5.3, 2.7), f)
			_ellipse(img, Vector2(6, 7.6), Vector2(3.0, 0.9), LIGHT, f)
			_line(img, Vector2(11, 7), Vector2(12.5, 4), OUTLINE, f)
			_line(img, Vector2(11.6, 7), Vector2(13.1, 4), BODY, f)
			_outlined(img, Vector2(13.4, 3.6), Vector2(2.1, 1.5), f)
			# Antlers.
			_line(img, Vector2(12, 2), Vector2(10, 0), SHADE, f)
			_line(img, Vector2(11, 1), Vector2(11, 0), SHADE, f)
			_line(img, Vector2(13, 2), Vector2(14, 0), SHADE, f)
			_px(img, 14, 3, OUTLINE, f)
			_px(img, 1, 7, OUTLINE, f)
			_px(img, 1, 8, OUTLINE, f)
		Body.OMNIVORE:  # Boar/raccoon-like: stocky and low, striped back, snout.
			for lx in [4, 10]:
				_line(img, Vector2(lx, 13), Vector2(lx, 15), OUTLINE, f)
				_line(img, Vector2(lx + 1, 13), Vector2(lx + 1, 15), OUTLINE, f)
			_outlined(img, Vector2(7.5, 10.5), Vector2(5.6, 3.4), f)
			for sx in [5, 7, 9]:
				_line(img, Vector2(sx, 7.5), Vector2(sx, 9.5), SHADE, f)
			_outlined(img, Vector2(13, 10.5), Vector2(2.4, 2.1), f)
			_ellipse(img, Vector2(12.2, 7.9), Vector2(1.0, 0.9), OUTLINE, f)
			_px(img, 15, 11, OUTLINE, f)
			_px(img, 13, 10, OUTLINE, f)
			_line(img, Vector2(1, 9), Vector2(2, 10), OUTLINE, f)
		_:  # Wolf-like: lean body, pointed ears, long bushy tail.
			for lx in [4, 6, 10, 12]:
				_line(img, Vector2(lx, 11), Vector2(lx, 15), OUTLINE, f)
			_ellipse(img, Vector2(2.2, 10.2), Vector2(2.2, 1.4), OUTLINE, f)
			_ellipse(img, Vector2(2.2, 10.2), Vector2(1.5, 0.8), BODY, f)
			_outlined(img, Vector2(7.5, 9.3), Vector2(5.0, 2.3), f)
			_ellipse(img, Vector2(7, 8.6), Vector2(3.0, 0.8), SHADE, f)
			_outlined(img, Vector2(13, 7.4), Vector2(2.3, 1.8), f)
			_line(img, Vector2(14, 8), Vector2(15.5, 8.5), OUTLINE, f)
			# Pointed ears.
			_line(img, Vector2(12, 6), Vector2(12, 4), OUTLINE, f)
			_line(img, Vector2(13.5, 6), Vector2(13.5, 4), OUTLINE, f)
			_px(img, 14, 7, OUTLINE, f)
	return img


## Red heart drawn above mating animals (not tinted).
func _heart_image(s: int) -> Image:
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	var rows := [
		"........",
		".XX..XX.",
		"XRRXXRRX",
		"XRRRRRRX",
		".XRRRRX.",
		"..XRRX..",
		"...XX...",
		"........",
	]
	for y in s:
		var row: String = rows[y]
		for x in s:
			match row[x]:
				"X":
					img.set_pixel(x, y, Color(0.35, 0.05, 0.1))
				"R":
					img.set_pixel(x, y, Color(0.95, 0.2, 0.35))
	return img


func _outlined(img: Image, c: Vector2, r: Vector2, f: float) -> void:
	_ellipse(img, c, r + Vector2(0.9, 0.9), OUTLINE, f)
	_ellipse(img, c, r, BODY, f)


func _ellipse(img: Image, c: Vector2, r: Vector2, col: Color, f: float) -> void:
	var cc := c * f
	var rr := r * f
	for y in img.get_height():
		for x in img.get_width():
			var d := Vector2((x + 0.5 - cc.x) / rr.x, (y + 0.5 - cc.y) / rr.y)
			if d.length_squared() <= 1.0:
				img.set_pixel(x, y, col)


func _line(img: Image, a: Vector2, b: Vector2, col: Color, f: float) -> void:
	var steps := int(maxf(absf(b.x - a.x), absf(b.y - a.y)) * f) + 1
	for k in steps + 1:
		var p := a.lerp(b, float(k) / steps) * f
		_px(img, int(p.x), int(p.y), col, 1.0)


func _px(img: Image, x: int, y: int, col: Color, f: float) -> void:
	var xx := int(x * f)
	var yy := int(y * f)
	if xx >= 0 and yy >= 0 and xx < img.get_width() and yy < img.get_height():
		img.set_pixel(xx, yy, col)
