class_name SimClock
extends RefCounted
## Simulation time.
##
## The simulation advances in fixed ticks, independent of the frame rate.
## At speed x1 it runs [member ticks_per_second] ticks per real second;
## higher speeds run more ticks per frame. "Max speed" runs as many ticks as
## fit in a frame budget (and the renderer can skip drawing meanwhile).

signal day_changed(day: int)

var ticks_per_second: int
var day_length_seconds: float
var ticks_per_day: int

var tick: int = 0
var paused: bool = false
var speed: float = 1.0
var max_speed: bool = false

var _accumulator := 0.0


func _init() -> void:
	ticks_per_second = maxi(Config.get_int("time.ticks_per_second", 20), 1)
	day_length_seconds = maxf(Config.get_float("time.day_length_seconds", 120.0), 1.0)
	ticks_per_day = maxi(int(round(ticks_per_second * day_length_seconds)), 1)


## Seconds of simulated time per tick (at the simulation's own scale).
func tick_seconds() -> float:
	return 1.0 / ticks_per_second


## Fraction of a day that one tick represents.
func tick_day_fraction() -> float:
	return 1.0 / ticks_per_day


## Number of whole days elapsed.
func day() -> int:
	return tick / ticks_per_day


## Time of day in 0..1 (0 = midnight, 0.25 = sunrise, 0.5 = noon, 0.75 = sunset).
func time_of_day() -> float:
	return float(tick % ticks_per_day) / ticks_per_day


## Simulated time in seconds, used to animate the wind and other effects.
func elapsed_seconds() -> float:
	return float(tick) / ticks_per_second


## How many ticks should run this frame for the current speed.
## Not used in max-speed mode (the caller loops with a time budget instead).
func ticks_for_frame(delta: float) -> int:
	if paused:
		return 0
	_accumulator += delta * ticks_per_second * speed
	var n := int(_accumulator)
	_accumulator -= n
	# Avoid a spiral of death after a long hitch.
	return mini(n, int(ticks_per_second * speed) + 2)


func advance() -> void:
	var before := day()
	tick += 1
	if day() != before:
		day_changed.emit(day())


func format_time() -> String:
	var minutes := int(time_of_day() * 24.0 * 60.0)
	return "Day %d  %02d:%02d" % [day() + 1, minutes / 60, minutes % 60]
