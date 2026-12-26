extends Node
# Native multi-layer Ogg Vorbis audio manager (zero WebView crackling!).
# Crossfades engine idle/mid/high layers smoothly by RPM, blends drift screech + nitro turbine + beat!

var _music: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _eng_idle: AudioStreamPlayer
var _eng_mid: AudioStreamPlayer
var _eng_high: AudioStreamPlayer
var _drift: AudioStreamPlayer
var _nitro: AudioStreamPlayer
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_idx: int = 0
var _streams: Dictionary = {}
var _driving: bool = false

func _ready() -> void:
	_music = _make_loop("res://assets/audio/sakura_beat.ogg", "Music", -5.0)
	_ambience = _make_loop("res://assets/audio/forest_ambience.ogg", "Ambience", -8.0)
	_eng_idle = _make_loop("res://assets/audio/engine_idle.ogg", "Engine", -40.0)
	_eng_mid = _make_loop("res://assets/audio/engine_mid.ogg", "Engine", -40.0)
	_eng_high = _make_loop("res://assets/audio/engine_high.ogg", "Engine", -40.0)
	_drift = _make_loop("res://assets/audio/drift_loop.ogg", "SFX", -40.0)
	_nitro = _make_loop("res://assets/audio/nitro_loop.ogg", "SFX", -40.0)

	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_pool.append(p)

	for key in ["coin", "checkpoint", "nitro_pop", "count", "go", "tap", "reset", "crash", "finish"]:
		var path := "res://assets/audio/sfx_%s.ogg" % key
		if ResourceLoader.exists(path):
			_streams[key] = load(path)

	apply_mix()
	_music.play()
	_ambience.play()

func _make_loop(path: String, bus_name: String, vol_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus_name
	p.volume_db = vol_db
	if ResourceLoader.exists(path):
		var st = load(path)
		if st is AudioStreamOggVorbis:
			st.loop = true
		p.stream = st
	add_child(p)
	return p

func apply_mix() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), not SaveData.music_on)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("SFX"), not SaveData.sfx_on)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Engine"), not SaveData.sfx_on)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Ambience"), not SaveData.sfx_on)

func set_driving(active: bool) -> void:
	_driving = active
	if active:
		for p in [_eng_idle, _eng_mid, _eng_high, _drift, _nitro]:
			if not p.playing and p.stream:
				p.play()
		_music.volume_db = -4.5
		_ambience.volume_db = -10.0
	else:
		_eng_idle.volume_db = -60.0
		_eng_mid.volume_db = -60.0
		_eng_high.volume_db = -60.0
		_drift.volume_db = -60.0
		_nitro.volume_db = -60.0
		_music.volume_db = -6.0
		_ambience.volume_db = -7.0

func update_car(rpm_norm: float, throttle: float, drift_amt: float, boosting: bool, speed_kmh: float) -> void:
	if not _driving:
		return
	var r := clampf(rpm_norm, 0.0, 1.0)
	var load_boost := lerpf(0.70, 1.0, clampf(throttle, 0.0, 1.0))

	# Smooth 3-band engine crossfade
	var w_idle := clampf(1.0 - r * 2.1, 0.0, 1.0)
	var w_mid := clampf(1.0 - absf(r - 0.50) * 2.3, 0.0, 1.0)
	var w_high := clampf((r - 0.42) * 1.9, 0.0, 1.0)

	_eng_idle.volume_db = linear_to_db(maxf(0.001, w_idle * 0.42 * load_boost))
	_eng_idle.pitch_scale = lerpf(0.88, 1.48, r)

	_eng_mid.volume_db = linear_to_db(maxf(0.001, w_mid * 0.48 * load_boost))
	_eng_mid.pitch_scale = lerpf(0.72, 1.52, r)

	_eng_high.volume_db = linear_to_db(maxf(0.001, w_high * 0.52 * load_boost))
	_eng_high.pitch_scale = lerpf(0.78, 1.42, r)

	# Drift tyre screech modulated by slip angle & speed
	var d_vol := clampf(drift_amt * clampf(speed_kmh / 55.0, 0.0, 1.0), 0.0, 1.0)
	_drift.volume_db = linear_to_db(maxf(0.001, d_vol * 0.34))
	_drift.pitch_scale = lerpf(0.92, 1.24, d_vol)

	# Nitro jet turbine roar
	var n_target := 0.52 if boosting else 0.001
	var cur_n := db_to_linear(_nitro.volume_db)
	_nitro.volume_db = linear_to_db(maxf(0.001, lerpf(cur_n, n_target, 0.18)))
	_nitro.pitch_scale = lerpf(0.95, 1.28, clampf(speed_kmh / 240.0, 0.0, 1.0))

func play_sfx(key: String, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	if not SaveData.sfx_on or not _streams.has(key):
		return
	var p := _sfx_pool[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % _sfx_pool.size()
	p.stream = _streams[key]
	p.pitch_scale = pitch
	p.volume_db = vol_db
	p.play()
