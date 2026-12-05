class_name CorpseRenderer
extends Node2D
## Draws corpses with a MultiMesh: reddish while the meat is fresh,
## greenish-brown once it rots, shrinking as it is eaten.

const REFRESH_SECONDS := 0.25

var _corpses: Corpses
var _world_width: int
var _tile_size: float
var _mm: MultiMesh
var _timer := 0.0


func setup(corpses: Corpses, world: WorldData, tile_size: int) -> void:
	for child in get_children():
		child.queue_free()
	_corpses = corpses
	_world_width = world.width
	_tile_size = tile_size
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_2D
	_mm.use_colors = true
	var h := tile_size * 0.5
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-h, -h), Vector2(h, -h), Vector2(h, h), Vector2(-h, h)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mm.mesh = mesh
	_mm.instance_count = corpses.capacity
	_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance2D.new()
	mmi.multimesh = _mm
	mmi.texture = ImageTexture.create_from_image(_bones_image(tile_size))
	add_child(mmi)


func _process(delta: float) -> void:
	if _corpses == null:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = REFRESH_SECONDS
	var n := _corpses.count
	for c in n:
		var t := _corpses.tile[c]
		var pos := Vector2(t % _world_width + 0.5, t / _world_width + 0.6) * _tile_size
		var sc := clampf(0.4 + _corpses.meat[c] * 0.25, 0.4, 1.0)
		_mm.set_instance_transform_2d(c, Transform2D(0.0, Vector2(sc, sc), 0.0, pos))
		var col := Color(0.8, 0.25, 0.2) if not _corpses.is_rotten(c) else Color(0.45, 0.5, 0.25)
		_mm.set_instance_color(c, col)
	_mm.visible_instance_count = n


func _bones_image(s: int) -> Image:
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	var f := s / 16.0
	var outline := Color(0.15, 0.1, 0.1)
	var meat := Color(0.9, 0.9, 0.9)
	var bone := Color(1.0, 0.98, 0.9)
	for y in s:
		for x in s:
			var d := Vector2((x + 0.5 - 8 * f) / (6 * f), (y + 0.5 - 10 * f) / (3.5 * f))
			if d.length_squared() <= 1.0:
				img.set_pixel(x, y, outline if d.length_squared() > 0.7 else meat)
	for k in range(4):
		var x := int((5 + k * 2) * f)
		for y in range(int(7 * f), int(10 * f)):
			img.set_pixel(x, y, bone)
	return img
