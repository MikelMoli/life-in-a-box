class_name MinHeap
extends RefCounted
## Binary min-heap of (priority, value) pairs backed by packed arrays.
## Used by the world generator's priority-flood algorithm.

var _keys := PackedFloat64Array()
var _values := PackedInt32Array()


func is_empty() -> bool:
	return _values.is_empty()


func size() -> int:
	return _values.size()


func push(key: float, value: int) -> void:
	_keys.append(key)
	_values.append(value)
	var i := _values.size() - 1
	while i > 0:
		var parent := (i - 1) >> 1
		if _keys[parent] <= _keys[i]:
			break
		_swap(i, parent)
		i = parent


## Removes and returns the value with the lowest priority.
func pop() -> int:
	var top := _values[0]
	var last := _values.size() - 1
	_keys[0] = _keys[last]
	_values[0] = _values[last]
	_keys.resize(last)
	_values.resize(last)
	var i := 0
	var n := last
	while true:
		var l := 2 * i + 1
		var r := l + 1
		var smallest := i
		if l < n and _keys[l] < _keys[smallest]:
			smallest = l
		if r < n and _keys[r] < _keys[smallest]:
			smallest = r
		if smallest == i:
			break
		_swap(i, smallest)
		i = smallest
	return top


func _swap(a: int, b: int) -> void:
	var k := _keys[a]
	_keys[a] = _keys[b]
	_keys[b] = k
	var v := _values[a]
	_values[a] = _values[b]
	_values[b] = v
