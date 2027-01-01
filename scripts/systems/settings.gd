class_name Settings

const PATH := "user://settings.cfg"
const BASE_SENSITIVITY := 0.002

static var sensitivity: float = 1.0
static var volume: float = 1.0
static var fov: float = 75.0
static var fullscreen: bool = true

static func load_file() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		sensitivity = file.get_value("options", "sensitivity", sensitivity)
		volume = file.get_value("options", "volume", volume)
		fov = file.get_value("options", "fov", fov)
		fullscreen = file.get_value("options", "fullscreen", fullscreen)
		apply_window()
	apply_volume()

static func save_file() -> void:
	var file := ConfigFile.new()
	file.set_value("options", "sensitivity", sensitivity)
	file.set_value("options", "volume", volume)
	file.set_value("options", "fov", fov)
	file.set_value("options", "fullscreen", fullscreen)
	file.save(PATH)

static func apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume <= 0.0)

static func apply_window() -> void:
	var current := DisplayServer.window_get_mode()
	var is_full := current == DisplayServer.WINDOW_MODE_FULLSCREEN or current == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if fullscreen == is_full:
		return
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var screen := DisplayServer.screen_get_usable_rect()
	var size := Vector2i(Vector2(screen.size) * 0.8)
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)
