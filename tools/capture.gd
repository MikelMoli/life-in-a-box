extends Node
## Takes a real screenshot of the game: loads the main scene, simulates for a
## while, points the camera at a busy spot and saves the viewport as a PNG.
##
## Needs a display (it renders). On a headless Linux box use a virtual one:
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 \
##       res://tools/capture.tscn -- [sim_days] [zoom] [out.png] [species_index] [hour]
## species_index: centre on an animal of that species (-1: any hunting animal).
## hour: time of day to stop at (0..24), so the light can be chosen.

var _days := 0.5
var _zoom := 3.0
var _out := "user://capture.png"
var _species := -1
var _hour := 12.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_days = float(args[0])
	if args.size() > 1:
		_zoom = float(args[1])
	if args.size() > 2:
		_out = args[2]
	if args.size() > 3:
		_species = int(args[3])
	if args.size() > 4:
		_hour = float(args[4])
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_capture.call_deferred(main)


func _capture(main: Node) -> void:
	while not main._ready_to_run:
		await get_tree().process_frame
	main.clock.paused = true
	var ticks := int(_days * main.clock.ticks_per_day)
	for _k in ticks:
		main._sim_tick()
	# Then run on to the requested time of day.
	var target := int(_hour / 24.0 * main.clock.ticks_per_day)
	while main.clock.tick % main.clock.ticks_per_day != target:
		main._sim_tick()
	var animals: Animals = main.animals
	var focus := _pick_focus(animals)
	var cam: CameraController = main._camera
	cam._set_zoom(_zoom)
	cam.position = focus * main._terrain.tile_size
	# Freeze the main loop (so the hover inspector does not cover the view)
	# and refresh what it would have updated.
	main.set_process(false)
	main._day_night.update_time(main.clock.time_of_day())
	main._hud.update_status(main.clock, 0)
	main._hud.set_tile_info("")
	main._hud.set_creature_info("")
	main._update_stats(1.0)
	# Let the renderers catch up.
	for _f in 4:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(_out)
	print("saved ", _out, " at day ", main.clock.format_time(), " focus ", focus)
	get_tree().quit()


## Position (in tiles) of an animal worth looking at, with neighbours around.
func _pick_focus(animals: Animals) -> Vector2:
	var best := Vector2(animals.pos_x[0], animals.pos_y[0])
	var best_n := -1
	for a in animals.high_water:
		if animals.alive[a] == 0:
			continue
		if _species >= 0 and animals.species[a] != _species:
			continue
		if _species < 0 and animals.action[a] != Animals.Action.HUNT:
			continue
		var p := Vector2(animals.pos_x[a], animals.pos_y[a])
		var n := animals.query(p, 8.0).size()
		if n > best_n:
			best_n = n
			best = p
	return best
