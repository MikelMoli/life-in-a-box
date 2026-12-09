extends Node
## Global configuration (autoload "Config").
##
## Loads res://config/default_config.json and then deep-merges any user
## overrides found in user://config.json, so players can tweak the simulation
## without touching the project files.
##
## Values are read with dotted paths:
##     Config.get_int("world.width", 256)
##     Config.get_float("wind.base_speed", 1.0)

const DEFAULT_PATH := "res://config/default_config.json"
const USER_PATH := "user://config.json"

var data: Dictionary = {}


func _init() -> void:
	reload()


## Reloads the default config and applies user overrides on top.
func reload() -> void:
	data = _load_json(DEFAULT_PATH)
	if data.is_empty():
		push_error("Config: could not load %s" % DEFAULT_PATH)
	if FileAccess.file_exists(USER_PATH):
		var user_data := _load_json(USER_PATH)
		_deep_merge(data, user_data)
		print("Config: applied user overrides from ", ProjectSettings.globalize_path(USER_PATH))


## Deep-merges the JSON file at [param path] on top of the current values
## (used by tools/headless_sim.tscn to test config variants side by side).
func apply_override_file(path: String) -> void:
	_deep_merge(data, _load_json(path))
	print("Config: applied overrides from ", path)


## Returns the raw value at a dotted path, or [param default] if missing.
func get_value(path: String, default: Variant = null) -> Variant:
	var node: Variant = data
	for key in path.split("."):
		if node is Dictionary and (node as Dictionary).has(key):
			node = (node as Dictionary)[key]
		else:
			return default
	return node


func get_int(path: String, default: int = 0) -> int:
	return int(get_value(path, default))


func get_float(path: String, default: float = 0.0) -> float:
	return float(get_value(path, default))


func get_bool(path: String, default: bool = false) -> bool:
	return bool(get_value(path, default))


func get_dict(path: String) -> Dictionary:
	var v: Variant = get_value(path, {})
	return v if v is Dictionary else {}


func get_array(path: String) -> Array:
	var v: Variant = get_value(path, [])
	return v if v is Array else []


## Sets a value at a dotted path (used e.g. to change the seed at runtime).
func set_value(path: String, value: Variant) -> void:
	var keys := path.split(".")
	var node: Dictionary = data
	for i in keys.size() - 1:
		var key := keys[i]
		if not node.has(key) or not (node[key] is Dictionary):
			node[key] = {}
		node = node[key]
	node[keys[keys.size() - 1]] = value


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		push_error("Config: JSON error in %s at line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	var result: Variant = json.data
	return result if result is Dictionary else {}


func _deep_merge(target: Dictionary, source: Dictionary) -> void:
	for key in source:
		if target.has(key) and target[key] is Dictionary and source[key] is Dictionary:
			_deep_merge(target[key], source[key])
		else:
			target[key] = source[key]
