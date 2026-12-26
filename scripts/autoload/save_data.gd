extends Node
# Persistent offline player save stored at user://save.json (100% local, zero tracking!)

const SAVE_PATH := "user://save.json"

signal changed

var coins: int = 300
var xp: int = 0
var best_lap: float = 0.0
var best_drift: int = 0
var unlocked_cars: Array = ["kaze"]
var active_car: String = "kaze"
var active_paint: int = 0
var weather: String = "golden" # golden | day | rain | night
var drive_mode: String = "easy" # easy (auto-gas + big paddles + auto-lane) | pro
var auto_lane: bool = true
var fps_cap: int = 60 # 30 | 60 | 90
var music_on: bool = true
var sfx_on: bool = true
var tilt_steer: bool = false
var haptics: bool = true
var total_laps: int = 0

func _ready() -> void:
	load_game()
	apply_fps_cap()

func level() -> int:
	return 1 + int(sqrt(float(max(0, xp)) / 180.0))

func xp_progress() -> float:
	var lv := level()
	var prev_xp := (lv - 1) * (lv - 1) * 180
	var next_xp := lv * lv * 180
	return clampf(float(xp - prev_xp) / maxf(1.0, float(next_xp - prev_xp)), 0.0, 1.0)

func apply_fps_cap() -> void:
	Engine.max_fps = fps_cap
	if fps_cap <= 30:
		get_viewport().scaling_3d_scale = 0.85
	elif fps_cap <= 60:
		get_viewport().scaling_3d_scale = 1.0
	else:
		get_viewport().scaling_3d_scale = 0.92

func add_reward(add_coins: int, add_xp: int) -> void:
	coins += maxi(0, add_coins)
	xp += maxi(0, add_xp)
	save_game()
	changed.emit()

func owns_car(car_id: String) -> bool:
	return car_id in unlocked_cars

func buy_or_select_car(car_id: String, cost: int) -> bool:
	if owns_car(car_id):
		active_car = car_id
		save_game()
		changed.emit()
		return true
	if coins < cost:
		return false
	coins -= cost
	unlocked_cars.append(car_id)
	active_car = car_id
	save_game()
	changed.emit()
	return true

func save_game() -> void:
	var data := {
		"coins": coins,
		"xp": xp,
		"best_lap": best_lap,
		"best_drift": best_drift,
		"unlocked_cars": unlocked_cars,
		"active_car": active_car,
		"active_paint": active_paint,
		"weather": weather,
		"drive_mode": drive_mode,
		"auto_lane": auto_lane,
		"fps_cap": fps_cap,
		"music_on": music_on,
		"sfx_on": sfx_on,
		"tilt_steer": tilt_steer,
		"haptics": haptics,
		"total_laps": total_laps,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f:
		return
	var raw := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	coins = int(parsed.get("coins", coins))
	xp = int(parsed.get("xp", xp))
	best_lap = float(parsed.get("best_lap", best_lap))
	best_drift = int(parsed.get("best_drift", best_drift))
	var uc = parsed.get("unlocked_cars", ["kaze"])
	if typeof(uc) == TYPE_ARRAY and not uc.is_empty():
		unlocked_cars = uc
	active_car = str(parsed.get("active_car", active_car))
	active_paint = int(parsed.get("active_paint", active_paint))
	weather = str(parsed.get("weather", weather))
	drive_mode = str(parsed.get("drive_mode", drive_mode))
	auto_lane = bool(parsed.get("auto_lane", auto_lane))
	fps_cap = int(parsed.get("fps_cap", fps_cap))
	music_on = bool(parsed.get("music_on", music_on))
	sfx_on = bool(parsed.get("sfx_on", sfx_on))
	tilt_steer = bool(parsed.get("tilt_steer", tilt_steer))
	haptics = bool(parsed.get("haptics", haptics))
	total_laps = int(parsed.get("total_laps", total_laps))
