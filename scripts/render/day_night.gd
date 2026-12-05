class_name DayNight
extends CanvasModulate
## Tints the world according to the time of day.

var _gradient := Gradient.new()


func _ready() -> void:
	var night := Color(0.32, 0.38, 0.62)
	var dawn := Color(1.0, 0.78, 0.62)
	var dusk := Color(1.0, 0.66, 0.52)
	_gradient.offsets = PackedFloat32Array([0.0, 0.2, 0.27, 0.35, 0.65, 0.73, 0.8, 1.0])
	_gradient.colors = PackedColorArray([night, night, dawn, Color.WHITE, Color.WHITE, dusk, night, night])


## [param time_of_day] in 0..1 (0 = midnight, 0.5 = noon).
func update_time(time_of_day: float) -> void:
	color = _gradient.sample(time_of_day)


## 0 at full night, 1 at full day. Useful for gameplay (e.g. visibility).
func daylight(time_of_day: float) -> float:
	var c := _gradient.sample(time_of_day)
	return clampf((c.v - 0.62) / 0.38, 0.0, 1.0)
