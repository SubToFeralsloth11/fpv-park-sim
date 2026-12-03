class_name GameSettings
extends RefCounted
## Player settings and records, saved to user://settings.cfg so the setup and
## progress survive restarts.

const PATH := "user://settings.cfg"
## Bumped when a default changes enough that older saved choices should follow.
## 2: HORIZON + auto-hover became the starting setup.
const VERSION := 2
const DEFAULTS := {
	"flight_mode": 2,  # FlightModel.Mode.HORIZON
	"auto_hover": true,
	"rate_preset": 1,
	"stick_ramp": 0.28,
	"uptilt": 3,  # index into Drone.UPTILTS
	"fov": 100.0,
	"graphics": 0,
	"wind": 1,
	"volume": 0.8,
	"ambience": 0.6,
	"video": 0,  # 0 HD digital, 1 analog
	"lens": 0.5,
	"stick_overlay": true,
	"airmode": true,
	"prop_damage": true,
	"fullscreen": false,
	"tilt": false,  # phones: steer by tilting, flick to flip
}

var values := DEFAULTS.duplicate()
var best_lap := 0.0
var gaps_found := PackedStringArray()
var _path := PATH


func _init(path := PATH) -> void:
	_path = path


func get_value(key: String) -> Variant:
	return values.get(key, DEFAULTS.get(key))


func set_value(key: String, value: Variant) -> void:
	values[key] = value


func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(_path) != OK:
		return
	for key: String in DEFAULTS:
		var v: Variant = cf.get_value("settings", key, DEFAULTS[key])
		# Ignore values of the wrong type from older or edited files.
		values[key] = v if typeof(v) == typeof(DEFAULTS[key]) else DEFAULTS[key]
	if int(cf.get_value("meta", "version", 1)) < 2:
		values.flight_mode = DEFAULTS.flight_mode
	best_lap = float(cf.get_value("records", "best_lap", 0.0))
	gaps_found = PackedStringArray(cf.get_value("records", "gaps", PackedStringArray()))


func save_file() -> void:
	var cf := ConfigFile.new()
	for key: String in values:
		cf.set_value("settings", key, values[key])
	cf.set_value("records", "best_lap", best_lap)
	cf.set_value("records", "gaps", gaps_found)
	cf.set_value("meta", "version", VERSION)
	cf.save(_path)
