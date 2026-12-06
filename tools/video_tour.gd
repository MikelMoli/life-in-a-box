extends Node
## Scripted camera tour for recording a video with Godot's movie maker:
##   xvfb-run -a godot --path . --audio-driver Dummy --rendering-driver opengl3 --resolution 1280x720 \
##       --write-movie tour.avi --fixed-fps 15 res://tools/video_tour.tscn
## Segments: an island overview at x5 (a day in ~24 s), then the camera follows
## hunting animals up close at x1 (the hover inspector at the screen centre
## shows the followed animal), through dusk into the night.

const SEGMENTS := [
	# [seconds, zoom, speed, mode, caption]
	[20.0, 0.0, 5.0, "overview", "Whole island, x5 (one day lasts ~24 s)"],
	[50.0, 3.0, 1.0, "hunter", "Following a hunter, x1"],
	[50.0, 2.5, 1.0, "hunter", "Following a hunter at night, x1"],
]
const PRE_SIM_DAYS := 0.5

var _main: Node
var _caption: Label
var _segment := -1
var _seg_time := 0.0
var _follow := -1
var _follow_uid := -1
var _retarget := 0.0


func _ready() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_caption = Label.new()
	_caption.position = Vector2(12, 40)
	_caption.add_theme_font_size_override("font_size", 22)
	_caption.add_theme_color_override("font_outline_color", Color.BLACK)
	_caption.add_theme_constant_override("outline_size", 6)
	layer.add_child(_caption)
	set_process(false)
	_start.call_deferred()


func _start() -> void:
	while not _main._ready_to_run:
		await get_tree().process_frame
	# Start with a populated, already-moving world, early afternoon.
	for _k in int(PRE_SIM_DAYS * _main.clock.ticks_per_day):
		_main._sim_tick()
	var target := int(13.0 / 24.0 * _main.clock.ticks_per_day)
	while _main.clock.tick % _main.clock.ticks_per_day != target:
		_main._sim_tick()
	_next_segment()
	set_process(true)


func _process(delta: float) -> void:
	_seg_time += delta
	if _seg_time >= SEGMENTS[_segment][0]:
		_next_segment()
		if _segment >= SEGMENTS.size():
			return
	if SEGMENTS[_segment][3] == "hunter":
		_retarget -= delta
		var a: Animals = _main.animals
		var lost: bool = _follow < 0 or a.alive[_follow] == 0 or a.uid[_follow] != _follow_uid
		# Switch to another hunter when the chase is long over.
		if lost or (a.action[_follow] != Animals.Action.HUNT and a.action[_follow] != Animals.Action.EAT and _retarget <= 0.0):
			_pick_hunter()


func _next_segment() -> void:
	_segment += 1
	_seg_time = 0.0
	if _segment >= SEGMENTS.size():
		get_tree().quit()
		return
	var seg: Array = SEGMENTS[_segment]
	var cam: CameraController = _main._camera
	_main.clock.speed = seg[2]
	_caption.text = seg[4]
	if seg[3] == "overview":
		cam.follow_target = Callable()
		cam.configure(Vector2(_main.world.width, _main.world.height) * _main._terrain.tile_size)
	else:
		cam._set_zoom(seg[1])
		_pick_hunter()


func _pick_hunter() -> void:
	var a: Animals = _main.animals
	var best := -1
	var best_n := -1
	for i in a.high_water:
		if a.alive[i] == 0 or a.action[i] != Animals.Action.HUNT:
			continue
		var n := a.query(Vector2(a.pos_x[i], a.pos_y[i]), 6.0).size()
		if n > best_n:
			best_n = n
			best = i
	if best < 0:
		return
	_follow = best
	_follow_uid = a.uid[best]
	_retarget = 6.0
	var ts: float = _main._terrain.tile_size
	var slot := best
	_main._camera.follow_target = func() -> Vector2: return Vector2(a.pos_x[slot], a.pos_y[slot]) * ts
