extends Node3D
# Master controller for SAKURA TOUGE (100% original Godot 4.8-stable native Android game!)
# - Instant live 3D Sakura Touge hero backdrop behind splash -> 1-Tap PLAY straight into driving!
# - Multi-weather real PolyHaven HDRI switching (Golden / Day / Rain / Moonlit Night)
# - Falling pink Sakura petal GPUParticles3D drifting across the sky & headlights
# - Crystal-clear HUD: Turn Alert banner, Rotating Minimap, Speed/Boost/Coins/Combo, Big Kid Left/Right + 1-Tap LANE Reset
# - Native Android Back button -> Pause Menu (never accidental restart!), double-confirm EXIT GAME button!

var env_node: WorldEnvironment
var sun_light: DirectionalLight3D
var track: TrackBuilder
var car: CarController
var cam: ChaseCamera
var petal_fx: GPUParticles3D
var ui_layer: CanvasLayer

# UI Containers
var title_panel: Control
var drive_hud: Control
var pause_panel: Control
var garage_panel: Control
var settings_panel: Control
var finish_panel: Control
var exit_confirm: Control
var credits_panel: Control

# Live HUD refs
var lbl_speed: Label
var lbl_coins: Label
var lbl_lap: Label
var lbl_timer: Label
var lbl_turn: Label
var lbl_combo: Label
var lbl_callout: Label
var lbl_count: Label
var lbl_fps: Label
var bar_boost: ProgressBar
var minimap: TrackMinimap
var touch_easy: Control
var touch_pro: Control
var btn_nitro: Button
var _callout_t: float = 0.0

# Race state
var mode: String = "title" # title | countdown | race | pause | finish
var countdown_t: float = 0.0
var last_count_n: int = 4
var race_time: float = 0.0
var next_cp: int = 1
var lap_num: int = 1
var total_laps: int = 2
var coins_this_run: int = 0
var _back_toast_t: float = 0.0

const HDRIS := {
	"golden": "res://assets/hdri/sunset_touge.hdr",
	"day": "res://assets/hdri/sakura_day.hdr",
	"rain": "res://assets/hdri/sakura_day.hdr",
	"night": "res://assets/hdri/moon_touge.hdr",
}

func _ready() -> void:
	get_tree().set_quit_on_go_back(false)
	_build_environment()
	track = TrackBuilder.new()
	add_child(track)
	track.build_world()

	car = CarController.new()
	add_child(car)
	car.setup(track)
	car.on_impact = func() -> void: cam.add_shake(0.16)

	cam = ChaseCamera.new()
	cam.current = true
	cam.far = 650.0
	cam.target = car
	add_child(cam)

	_build_petal_particles()
	apply_weather(SaveData.weather)
	_build_ui()
	_show_screen("title")

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_pressed()

func _handle_back_pressed() -> void:
	if exit_confirm and exit_confirm.visible:
		exit_confirm.visible = false
		return
	if credits_panel and credits_panel.visible:
		credits_panel.visible = false
		return
	if garage_panel and garage_panel.visible:
		garage_panel.visible = false
		_show_screen("title")
		return
	if settings_panel and settings_panel.visible:
		settings_panel.visible = false
		if mode == "pause":
			pause_panel.visible = true
		else:
			_show_screen("title")
		return
	if mode == "race" or mode == "countdown":
		_set_paused(true)
	elif mode == "pause":
		_set_paused(false)
	elif mode == "finish":
		_show_screen("title")
	else:
		# Safe Exit Confirmation (prevents accidental back-swipe game exits!)
		exit_confirm.visible = true

func _build_environment() -> void:
	env_node = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var smat := PanoramaSkyMaterial.new()
	sky.sky_material = smat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.16
	env.glow_hdr_threshold = 0.92
	env.fog_enabled = true
	env.fog_density = 0.0042
	env.fog_aerial_perspective = 0.58
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.14
	env.adjustment_contrast = 1.08
	env_node.environment = env
	add_child(env_node)

	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-28.0, 42.0, 0.0)
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun_light.directional_shadow_max_distance = 55.0
	add_child(sun_light)

func apply_weather(w_id: String) -> void:
	SaveData.weather = w_id
	SaveData.save_game()
	var env := env_node.environment
	var smat := env.sky.sky_material as PanoramaSkyMaterial
	var hp := str(HDRIS.get(w_id, HDRIS["golden"]))
	if ResourceLoader.exists(hp):
		smat.panorama = load(hp)
	match w_id:
		"golden":
			env.tonemap_exposure = 1.06
			env.fog_light_color = Color(0.95, 0.72, 0.58)
			env.fog_density = 0.0045
			env.adjustment_saturation = 1.16
			sun_light.light_color = Color(1.0, 0.80, 0.58)
			sun_light.light_energy = 1.65
			sun_light.rotation_degrees = Vector3(-20.0, 46.0, 0.0)
			car.set_headlight_power(1.2)
		"day":
			env.tonemap_exposure = 1.02
			env.fog_light_color = Color(0.84, 0.88, 0.94)
			env.fog_density = 0.0030
			env.adjustment_saturation = 1.12
			sun_light.light_color = Color(1.0, 0.96, 0.90)
			sun_light.light_energy = 1.85
			sun_light.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
			car.set_headlight_power(0.6)
		"rain":
			env.tonemap_exposure = 0.94
			env.fog_light_color = Color(0.56, 0.64, 0.72)
			env.fog_density = 0.0085
			env.adjustment_saturation = 1.05
			sun_light.light_color = Color(0.76, 0.84, 0.94)
			sun_light.light_energy = 0.85
			car.set_headlight_power(4.2)
		"night":
			env.tonemap_exposure = 1.12
			env.fog_light_color = Color(0.14, 0.19, 0.30)
			env.fog_density = 0.0068
			env.adjustment_saturation = 1.18
			sun_light.light_color = Color(0.54, 0.66, 0.96)
			sun_light.light_energy = 0.58
			car.set_headlight_power(6.5)
	track.set_weather_visuals(w_id)

func _build_petal_particles() -> void:
	# Luminous pink Sakura petals swirling magically across the car & headlights!
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(18.0, 7.0, 22.0)
	pm.direction = Vector3(0.45, -1.0, 0.35)
	pm.spread = 35.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 4.5
	pm.gravity = Vector3(0.6, -1.2, 0.2)
	pm.angular_velocity_min = -4.0
	pm.angular_velocity_max = 4.0
	pm.scale_min = 0.14
	pm.scale_max = 0.28
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/textures/sakura_petal.png")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.84, 0.90, 0.92)
	q.material = m

	petal_fx = GPUParticles3D.new()
	petal_fx.amount = 110
	petal_fx.lifetime = 4.5
	petal_fx.process_material = pm
	petal_fx.draw_pass_1 = q
	petal_fx.emitting = true
	add_child(petal_fx)

func _style_btn(b: Button, bg: Color, border: Color = Color(1,1,1,0.22), font_sz: int = 22, rad: int = 16) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(rad)
	sb.content_margin_left = 18; sb.content_margin_right = 18
	sb.content_margin_top = 10; sb.content_margin_bottom = 10
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = bg.lightened(0.14)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("pressed", sbh)
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_color_override("font_color", Color(0.98, 0.97, 0.95))
	b.focus_mode = Control.FOCUS_NONE

func _build_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	_build_title_ui()
	_build_drive_hud()
	_build_pause_ui()
	_build_garage_ui()
	_build_settings_ui()
	_build_finish_ui()
	_build_exit_confirm()
	_build_credits_ui()

func _build_title_ui() -> void:
	title_panel = Control.new()
	title_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(title_panel)

	# Sleek bottom atmospheric gradient so live 3D car & Sakura mountain shine right behind!
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.04, 0.06, 0.34)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_panel.add_child(shade)

	# Brand title top-left
	var brand_box := VBoxContainer.new()
	brand_box.position = Vector2(46, 34)
	title_panel.add_child(brand_box)

	var t1 := Label.new()
	t1.text = "SAKURA TOUGE"
	t1.add_theme_font_size_override("font_size", 56)
	t1.add_theme_color_override("font_color", Color(1.0, 0.80, 0.88))
	t1.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.72))
	t1.add_theme_constant_override("shadow_offset_y", 4)
	brand_box.add_child(t1)

	var sub := Label.new()
	sub.text = "OFFLINE · PLATE 0407 · LV %d · %d COINS" % [SaveData.level(), SaveData.coins]
	sub.name = "lbl_meta"
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", Color(0.28, 0.96, 0.68))
	brand_box.add_child(sub)

	# Top-right compact utility bar (EXIT button clearly accessible!)
	var top_r := HBoxContainer.new()
	top_r.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_r.offset_left = -330; top_r.offset_right = -36; top_r.offset_top = 34; top_r.offset_bottom = 86
	top_r.alignment = BoxContainer.ALIGNMENT_END
	top_r.add_theme_constant_override("separation", 10)
	title_panel.add_child(top_r)

	var b_set := Button.new(); b_set.text = "SETTINGS"
	_style_btn(b_set, Color(0.08, 0.11, 0.14, 0.78), Color(1,1,1,0.3), 18, 22)
	b_set.pressed.connect(func(): AudioManager.play_sfx("tap"); _open_settings())
	top_r.add_child(b_set)

	var b_exit := Button.new(); b_exit.text = "EXIT"
	_style_btn(b_exit, Color(0.55, 0.12, 0.14, 0.86), Color(1,0.5,0.5,0.45), 18, 22)
	b_exit.pressed.connect(func(): AudioManager.play_sfx("tap"); exit_confirm.visible = true)
	top_r.add_child(b_exit)

	# Bottom-left Quick Garage & Weather pills
	var bot_l := HBoxContainer.new()
	bot_l.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bot_l.offset_left = 46; bot_l.offset_right = 760; bot_l.offset_top = -98; bot_l.offset_bottom = -36
	bot_l.add_theme_constant_override("separation", 12)
	title_panel.add_child(bot_l)

	var b_gar := Button.new(); b_gar.text = "GARAGE (3 CARS)"
	_style_btn(b_gar, Color(0.08, 0.11, 0.14, 0.84), Color(1.0, 0.68, 0.80, 0.65), 20, 22)
	b_gar.pressed.connect(func(): AudioManager.play_sfx("tap"); _open_garage())
	bot_l.add_child(b_gar)

	for pair in [["golden", "SUNSET"], ["day", "DAY"], ["rain", "RAIN"], ["night", "NIGHT"]]:
		var wid: String = pair[0]; var lbl: String = pair[1]
		var bw := Button.new(); bw.text = lbl
		_style_btn(bw, Color(0.08, 0.11, 0.14, 0.74), Color(1,1,1,0.28), 16, 20)
		bw.pressed.connect(func(): AudioManager.play_sfx("tap"); apply_weather(wid))
		bot_l.add_child(bw)

	# MASSIVE 1-TAP "PLAY" BUTTON bottom-right!
	var b_play := Button.new()
	b_play.text = "▶   TAP TO PLAY"
	b_play.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b_play.offset_left = -366; b_play.offset_right = -46; b_play.offset_top = -124; b_play.offset_bottom = -40
	_style_btn(b_play, Color(0.92, 0.25, 0.20, 0.96), Color(1.0, 0.84, 0.56, 0.9), 30, 42)
	b_play.pressed.connect(func(): AudioManager.play_sfx("tap"); start_race())
	title_panel.add_child(b_play)

func _build_drive_hud() -> void:
	drive_hud = Control.new()
	drive_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	drive_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(drive_hud)

	# Top-left Minimap
	minimap = TrackMinimap.new()
	minimap.position = Vector2(22, 18)
	minimap.size = Vector2(132, 132)
	minimap.setup(track, car)
	drive_hud.add_child(minimap)

	# Top-center Lap + Timer + Coins + Upcoming Turn Warning!
	var top_c := VBoxContainer.new()
	top_c.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_c.offset_left = -200; top_c.offset_right = 200; top_c.offset_top = 14; top_c.offset_bottom = 170
	top_c.alignment = BoxContainer.ALIGNMENT_CENTER
	top_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drive_hud.add_child(top_c)

	var h_info := HBoxContainer.new()
	h_info.alignment = BoxContainer.ALIGNMENT_CENTER
	h_info.add_theme_constant_override("separation", 20)
	top_c.add_child(h_info)

	lbl_lap = Label.new(); lbl_lap.text = "LAP 1/2"
	lbl_lap.add_theme_font_size_override("font_size", 22)
	lbl_lap.add_theme_color_override("font_color", Color(1, 0.98, 0.95))
	h_info.add_child(lbl_lap)

	lbl_timer = Label.new(); lbl_timer.text = "00:00.0"
	lbl_timer.add_theme_font_size_override("font_size", 26)
	lbl_timer.add_theme_color_override("font_color", Color(0.98, 0.97, 0.94))
	h_info.add_child(lbl_timer)

	lbl_coins = Label.new(); lbl_coins.text = "● 0"
	lbl_coins.add_theme_font_size_override("font_size", 22)
	lbl_coins.add_theme_color_override("font_color", Color(1.0, 0.80, 0.24))
	h_info.add_child(lbl_coins)

	lbl_turn = Label.new(); lbl_turn.text = ""
	lbl_turn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_turn.add_theme_font_size_override("font_size", 32)
	lbl_turn.add_theme_color_override("font_color", Color(1.0, 0.78, 0.22))
	lbl_turn.add_theme_color_override("font_shadow_color", Color(0,0,0,0.85))
	top_c.add_child(lbl_turn)

	lbl_combo = Label.new(); lbl_combo.text = ""
	lbl_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_combo.add_theme_font_size_override("font_size", 24)
	lbl_combo.add_theme_color_override("font_color", Color(1.0, 0.64, 0.80))
	top_c.add_child(lbl_combo)

	# Top-right Speed + Nitro Bar + ALWAYS-VISIBLE "LANE" Reset & Pause buttons!
	var tr_box := VBoxContainer.new()
	tr_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_box.offset_left = -290; tr_box.offset_right = -24; tr_box.offset_top = 14; tr_box.offset_bottom = 150
	tr_box.add_theme_constant_override("separation", 6)
	drive_hud.add_child(tr_box)

	var top_btns := HBoxContainer.new()
	top_btns.alignment = BoxContainer.ALIGNMENT_END
	top_btns.add_theme_constant_override("separation", 8)
	tr_box.add_child(top_btns)

	lbl_fps = Label.new(); lbl_fps.text = "60 FPS"
	lbl_fps.add_theme_font_size_override("font_size", 14)
	lbl_fps.add_theme_color_override("font_color", Color(0.24, 0.96, 0.65))
	top_btns.add_child(lbl_fps)

	var b_lane := Button.new(); b_lane.text = "↺ LANE"
	_style_btn(b_lane, Color(0.10, 0.34, 0.26, 0.88), Color(0.28, 1.0, 0.70, 0.75), 16, 18)
	b_lane.pressed.connect(func(): car.lane_recover(); _show_callout("BACK ON LANE!", Color(0.28, 1.0, 0.70)))
	top_btns.add_child(b_lane)

	var b_pause := Button.new(); b_pause.text = "❚❚"
	_style_btn(b_pause, Color(0.08, 0.10, 0.14, 0.84), Color(1,1,1,0.35), 18, 18)
	b_pause.pressed.connect(func(): AudioManager.play_sfx("tap"); _set_paused(true))
	top_btns.add_child(b_pause)

	lbl_speed = Label.new(); lbl_speed.text = "0 km/h"
	lbl_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_speed.add_theme_font_size_override("font_size", 42)
	lbl_speed.add_theme_color_override("font_color", Color(0.98, 0.97, 0.94))
	lbl_speed.add_theme_color_override("font_shadow_color", Color(0,0,0,0.72))
	tr_box.add_child(lbl_speed)

	bar_boost = ProgressBar.new()
	bar_boost.max_value = 100.0; bar_boost.value = 100.0; bar_boost.show_percentage = false
	bar_boost.custom_minimum_size = Vector2(220, 12)
	var bbg := StyleBoxFlat.new(); bbg.bg_color = Color(0.06, 0.08, 0.10, 0.65); bbg.set_corner_radius_all(6)
	var bfg := StyleBoxFlat.new(); bfg.bg_color = Color(0.18, 0.98, 0.62); bfg.set_corner_radius_all(6)
	bar_boost.add_theme_stylebox_override("background", bbg)
	bar_boost.add_theme_stylebox_override("fill", bfg)
	tr_box.add_child(bar_boost)

	# Big center countdown & callout
	lbl_count = Label.new()
	lbl_count.set_anchors_preset(Control.PRESET_CENTER)
	lbl_count.offset_left = -120; lbl_count.offset_right = 120; lbl_count.offset_top = -120; lbl_count.offset_bottom = 20
	lbl_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_count.add_theme_font_size_override("font_size", 112)
	lbl_count.add_theme_color_override("font_color", Color(1.0, 0.96, 0.90))
	lbl_count.add_theme_color_override("font_shadow_color", Color(0,0,0,0.8))
	drive_hud.add_child(lbl_count)

	lbl_callout = Label.new()
	lbl_callout.set_anchors_preset(Control.PRESET_CENTER)
	lbl_callout.offset_left = -240; lbl_callout.offset_right = 240; lbl_callout.offset_top = -170; lbl_callout.offset_bottom = -100
	lbl_callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_callout.add_theme_font_size_override("font_size", 34)
	drive_hud.add_child(lbl_callout)

	# Safe-inset Kid-Friendly Touch Controls (far from Android edge back gesture!)
	touch_easy = Control.new()
	touch_easy.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch_easy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drive_hud.add_child(touch_easy)

	var bl := _make_hold_btn("◀", Color(0.10, 0.14, 0.18, 0.62), Color(1.0, 0.68, 0.80, 0.82), 50)
	bl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bl.offset_left = 54; bl.offset_right = 180; bl.offset_top = -146; bl.offset_bottom = -28
	bl.button_down.connect(_steer_left_down)
	bl.button_up.connect(_steer_left_up)
	touch_easy.add_child(bl)

	var br := _make_hold_btn("▶", Color(0.10, 0.14, 0.18, 0.62), Color(1.0, 0.68, 0.80, 0.82), 50)
	br.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	br.offset_left = 198; br.offset_right = 324; br.offset_top = -146; br.offset_bottom = -28
	br.button_down.connect(_steer_right_down)
	br.button_up.connect(_steer_right_up)
	touch_easy.add_child(br)

	# Right side: Huge glowing NITRO + Brake button (safe inside screen edge!)
	btn_nitro = _make_hold_btn("NITRO", Color(0.10, 0.62, 0.42, 0.86), Color(0.32, 1.0, 0.72, 0.95), 24)
	btn_nitro.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	btn_nitro.offset_left = -180; btn_nitro.offset_right = -54; btn_nitro.offset_top = -166; btn_nitro.offset_bottom = -40
	btn_nitro.button_down.connect(_nitro_down)
	btn_nitro.button_up.connect(_nitro_up)
	drive_hud.add_child(btn_nitro)

	var bb := _make_hold_btn("DRIFT /\nBRAKE", Color(0.45, 0.12, 0.14, 0.72), Color(1.0, 0.42, 0.36, 0.8), 16)
	bb.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bb.offset_left = -318; bb.offset_right = -198; bb.offset_top = -134; bb.offset_bottom = -40
	bb.button_down.connect(func(): car.inp_brake = 1.0; car.inp_handbrake = true)
	bb.button_up.connect(func(): car.inp_brake = 0.0; car.inp_handbrake = false)
	drive_hud.add_child(bb)

	# Pro Gas button (shown only in Pro mode!)
	touch_pro = Control.new()
	touch_pro.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch_pro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drive_hud.add_child(touch_pro)

	var bgas := _make_hold_btn("GAS", Color(0.14, 0.45, 0.28, 0.78), Color(0.3, 1.0, 0.65, 0.85), 22)
	bgas.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bgas.offset_left = -180; bgas.offset_right = -54; bgas.offset_top = -296; bgas.offset_bottom = -182
	bgas.button_down.connect(func(): car.inp_throttle = 1.0)
	bgas.button_up.connect(func(): car.inp_throttle = 0.0)
	touch_pro.add_child(bgas)

func _steer_left_down() -> void:
	car.inp_steer = -1.0
	if SaveData.haptics:
		Input.vibrate_handheld(8)

func _steer_left_up() -> void:
	if car.inp_steer < 0.0:
		car.inp_steer = 0.0

func _steer_right_down() -> void:
	car.inp_steer = 1.0
	if SaveData.haptics:
		Input.vibrate_handheld(8)

func _steer_right_up() -> void:
	if car.inp_steer > 0.0:
		car.inp_steer = 0.0

func _nitro_down() -> void:
	car.inp_boost = true
	AudioManager.play_sfx("nitro_pop")
	if SaveData.haptics:
		Input.vibrate_handheld(18)

func _nitro_up() -> void:
	car.inp_boost = false

func _make_hold_btn(txt: String, bg: Color, border: Color, fsz: int) -> Button:
	var b := Button.new()
	b.text = txt
	_style_btn(b, bg, border, fsz, 26)
	return b

func _build_modal(title_txt: String) -> Array:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.06, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_layer.add_child(dim)
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -280; card.offset_right = 280; card.offset_top = -205; card.offset_bottom = 205
	var cs := StyleBoxFlat.new()
	cs.bg_color = Color(0.08, 0.10, 0.13, 0.96)
	cs.border_color = Color(1.0, 0.66, 0.78, 0.52)
	cs.set_border_width_all(2)
	cs.set_corner_radius_all(22)
	cs.set_content_margin_all(28)
	card.add_theme_stylebox_override("panel", cs)
	dim.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)
	var h := Label.new(); h.text = title_txt
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_theme_font_size_override("font_size", 32)
	h.add_theme_color_override("font_color", Color(1.0, 0.80, 0.88))
	vb.add_child(h)
	return [dim, vb]

func _build_pause_ui() -> void:
	var arr := _build_modal("PAUSED")
	pause_panel = arr[0]; var vb: VBoxContainer = arr[1]
	for item in [
		["RESUME", func(): _set_paused(false), Color(0.16, 0.62, 0.42)],
		["BACK TO LANE", func(): _set_paused(false); car.lane_recover(), Color(0.12, 0.36, 0.46)],
		["RESTART", func(): _set_paused(false); start_race(), Color(0.22, 0.24, 0.30)],
		["SETTINGS", func(): pause_panel.visible = false; _open_settings(), Color(0.22, 0.24, 0.30)],
		["MAIN MENU", func(): _set_paused(false); _show_screen("title"), Color(0.28, 0.20, 0.26)],
		["EXIT GAME", func(): exit_confirm.visible = true, Color(0.58, 0.14, 0.16)],
	]:
		var b := Button.new(); b.text = str(item[0])
		_style_btn(b, item[2], Color(1,1,1,0.22), 20, 16)
		b.pressed.connect(func(): AudioManager.play_sfx("tap"); item[1].call())
		vb.add_child(b)

func _build_garage_ui() -> void:
	var arr := _build_modal("GARAGE — PLATE 0407")
	garage_panel = arr[0]; var vb: VBoxContainer = arr[1]
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10); row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row)
	for cid in ["kaze", "kuro", "ryu"]:
		var spec: Dictionary = CarController.CAR_SPECS[cid]
		var b := Button.new(); b.name = "car_" + cid
		b.text = "%s\n%s" % [spec["name"], ("OWNED" if SaveData.owns_car(cid) else "%d COINS" % spec["cost"])]
		_style_btn(b, Color(0.16, 0.20, 0.26), Color(1.0, 0.68, 0.80, 0.6), 18, 16)
		b.pressed.connect(func():
			AudioManager.play_sfx("tap")
			if SaveData.buy_or_select_car(cid, int(spec["cost"])):
				car.load_car(cid)
				_refresh_garage()
				_show_callout("%s READY!" % spec["name"], Color(0.28, 1.0, 0.68))
			else:
				_show_callout("NEED %d COINS" % spec["cost"], Color(1.0, 0.66, 0.30)))
		row.add_child(b)

	var p_lbl := Label.new(); p_lbl.text = "SHOWROOM PAINT"
	p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(p_lbl)
	var p_row := HBoxContainer.new(); p_row.alignment = BoxContainer.ALIGNMENT_CENTER; p_row.add_theme_constant_override("separation", 8)
	vb.add_child(p_row)
	for i in range(CarController.PAINTS.size()):
		var pt: Dictionary = CarController.PAINTS[i]
		var pb := Button.new(); pb.text = " "
		pb.custom_minimum_size = Vector2(56, 46)
		_style_btn(pb, pt["color"], Color(1,1,1,0.55), 14, 12)
		var idx := i
		pb.pressed.connect(func(): AudioManager.play_sfx("tap"); SaveData.active_paint = idx; SaveData.save_game(); car.apply_paint(idx))
		p_row.add_child(pb)

	var back := Button.new(); back.text = "DONE"
	_style_btn(back, Color(0.92, 0.25, 0.20), Color(1,0.85,0.55,0.7), 22, 18)
	back.pressed.connect(func(): AudioManager.play_sfx("tap"); garage_panel.visible = false; _show_screen("title"))
	vb.add_child(back)

func _build_settings_ui() -> void:
	var arr := _build_modal("SETTINGS")
	settings_panel = arr[0]; var vb: VBoxContainer = arr[1]

	var b_mode := Button.new()
	b_mode.text = "CONTROLS: %s" % ("EASY / KIDS (AUTO-GAS)" if SaveData.drive_mode == "easy" else "PRO (MANUAL GAS)")
	_style_btn(b_mode, Color(0.14, 0.34, 0.28), Color(0.28, 1.0, 0.70, 0.65), 18, 14)
	b_mode.pressed.connect(func():
		SaveData.drive_mode = "pro" if SaveData.drive_mode == "easy" else "easy"
		SaveData.save_game()
		b_mode.text = "CONTROLS: %s" % ("EASY / KIDS (AUTO-GAS)" if SaveData.drive_mode == "easy" else "PRO (MANUAL GAS)")
		_sync_control_mode())
	vb.add_child(b_mode)

	var b_lane := Button.new()
	b_lane.text = "AUTO-LANE ASSIST: %s" % ("ON" if SaveData.auto_lane else "OFF")
	_style_btn(b_lane, Color(0.16, 0.22, 0.30), Color(1,1,1,0.3), 18, 14)
	b_lane.pressed.connect(func():
		SaveData.auto_lane = not SaveData.auto_lane; SaveData.save_game()
		b_lane.text = "AUTO-LANE ASSIST: %s" % ("ON" if SaveData.auto_lane else "OFF"))
	vb.add_child(b_lane)

	var b_fps := Button.new()
	b_fps.text = "FPS / COOLING CAP: %d FPS" % SaveData.fps_cap
	_style_btn(b_fps, Color(0.16, 0.22, 0.30), Color(1,1,1,0.3), 18, 14)
	b_fps.pressed.connect(func():
		SaveData.fps_cap = 60 if SaveData.fps_cap == 30 else (90 if SaveData.fps_cap == 60 else 30)
		SaveData.apply_fps_cap(); SaveData.save_game()
		b_fps.text = "FPS / COOLING CAP: %d FPS" % SaveData.fps_cap)
	vb.add_child(b_fps)

	var b_snd := Button.new()
	b_snd.text = "MUSIC: %s  |  SFX: %s" % [("ON" if SaveData.music_on else "OFF"), ("ON" if SaveData.sfx_on else "OFF")]
	_style_btn(b_snd, Color(0.16, 0.22, 0.30), Color(1,1,1,0.3), 18, 14)
	b_snd.pressed.connect(func():
		if SaveData.music_on and SaveData.sfx_on: SaveData.music_on = false
		elif not SaveData.music_on and SaveData.sfx_on: SaveData.sfx_on = false
		else: SaveData.music_on = true; SaveData.sfx_on = true
		AudioManager.apply_mix(); SaveData.save_game()
		b_snd.text = "MUSIC: %s  |  SFX: %s" % [("ON" if SaveData.music_on else "OFF"), ("ON" if SaveData.sfx_on else "OFF")])
	vb.add_child(b_snd)

	var row_b := HBoxContainer.new(); row_b.alignment = BoxContainer.ALIGNMENT_CENTER; row_b.add_theme_constant_override("separation", 12)
	vb.add_child(row_b)
	var b_cr := Button.new(); b_cr.text = "CREDITS & LICENSES"
	_style_btn(b_cr, Color(0.22, 0.24, 0.30), Color(1,1,1,0.3), 16, 14)
	b_cr.pressed.connect(func(): credits_panel.visible = true)
	row_b.add_child(b_cr)
	var b_ok := Button.new(); b_ok.text = "CLOSE"
	_style_btn(b_ok, Color(0.92, 0.25, 0.20), Color(1,0.85,0.55,0.7), 18, 14)
	b_ok.pressed.connect(func():
		AudioManager.play_sfx("tap")
		settings_panel.visible = false
		if mode == "pause": pause_panel.visible = true
		else: _show_screen("title"))
	row_b.add_child(b_ok)

func _build_finish_ui() -> void:
	var arr := _build_modal("FINISH!")
	finish_panel = arr[0]; var vb: VBoxContainer = arr[1]
	var info := Label.new(); info.name = "lbl_res"; info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 24)
	vb.add_child(info)
	var br := Button.new(); br.text = "RACE AGAIN"
	_style_btn(br, Color(0.92, 0.25, 0.20), Color(1,0.85,0.55,0.8), 24, 18)
	br.pressed.connect(func(): AudioManager.play_sfx("tap"); start_race())
	vb.add_child(br)
	var bm := Button.new(); bm.text = "MAIN MENU"
	_style_btn(bm, Color(0.18, 0.22, 0.28), Color(1,1,1,0.3), 20, 16)
	bm.pressed.connect(func(): AudioManager.play_sfx("tap"); _show_screen("title"))
	vb.add_child(bm)

func _build_exit_confirm() -> void:
	var arr := _build_modal("EXIT SAKURA TOUGE?")
	exit_confirm = arr[0]; var vb: VBoxContainer = arr[1]
	var row := HBoxContainer.new(); row.alignment = BoxContainer.ALIGNMENT_CENTER; row.add_theme_constant_override("separation", 18)
	vb.add_child(row)
	var b_no := Button.new(); b_no.text = "KEEP PLAYING"
	_style_btn(b_no, Color(0.14, 0.56, 0.38), Color(0.3,1.0,0.7,0.8), 20, 16)
	b_no.pressed.connect(func(): AudioManager.play_sfx("tap"); exit_confirm.visible = false)
	row.add_child(b_no)
	var b_yes := Button.new(); b_yes.text = "EXIT NOW"
	_style_btn(b_yes, Color(0.68, 0.14, 0.16), Color(1,0.5,0.5,0.7), 20, 16)
	b_yes.pressed.connect(func(): get_tree().quit())
	row.add_child(b_yes)

func _build_credits_ui() -> void:
	var arr := _build_modal("CREDITS & LICENSES")
	credits_panel = arr[0]; var vb: VBoxContainer = arr[1]
	var txt := Label.new()
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD
	txt.text = "SAKURA TOUGE — 100% Original Native Android Game.\n\n• Game Engine: Godot Engine 4.8-stable (MIT License — godotengine.org/license).\n• Environment Textures & HDRIs: Poly Haven (CC0 1.0 Public Domain).\n• 3D Vehicles & Landmarks: CC0 1.0 Universal Public Domain.\n• Audio & Music: 100% original procedural Vorbis soundtrack & SFX.\n• Privacy: 100% offline. Zero personal data collected."
	txt.add_theme_font_size_override("font_size", 16)
	vb.add_child(txt)
	var ok := Button.new(); ok.text = "BACK"
	_style_btn(ok, Color(0.22, 0.28, 0.34), Color(1,1,1,0.3), 18, 14)
	ok.pressed.connect(func(): credits_panel.visible = false)
	vb.add_child(ok)

func _refresh_garage() -> void:
	for cid in ["kaze", "kuro", "ryu"]:
		var b := garage_panel.find_child("car_" + cid, true, false) as Button
		if b:
			var spec: Dictionary = CarController.CAR_SPECS[cid]
			b.text = "%s\n%s" % [spec["name"], ("ACTIVE" if SaveData.active_car == cid else ("OWNED" if SaveData.owns_car(cid) else "%d COINS" % spec["cost"]))]

func _open_garage() -> void:
	title_panel.visible = false
	garage_panel.visible = true
	_refresh_garage()
	cam.orbit_mode = true

func _open_settings() -> void:
	title_panel.visible = false
	settings_panel.visible = true

func _sync_control_mode() -> void:
	touch_pro.visible = (SaveData.drive_mode == "pro")

func _show_screen(s: String) -> void:
	mode = s
	get_tree().paused = false
	title_panel.visible = (s == "title")
	drive_hud.visible = (s == "race" or s == "countdown")
	pause_panel.visible = (s == "pause")
	garage_panel.visible = false
	settings_panel.visible = false
	finish_panel.visible = (s == "finish")
	exit_confirm.visible = false
	credits_panel.visible = false
	cam.orbit_mode = (s == "title" or s == "finish")
	car.controls_enabled = (s == "race")
	AudioManager.set_driving(s == "race" or s == "countdown")
	if s == "title":
		var meta := title_panel.find_child("lbl_meta", true, false) as Label
		if meta:
			meta.text = "OFFLINE · PLATE 0407 · LV %d · %d COINS" % [SaveData.level(), SaveData.coins]
		car.reset_to_track(0)

func start_race() -> void:
	track.reset_collectibles()
	car.reset_to_track(0)
	car.drift_total_score = 0
	car.drift_points_active = 0.0
	car.drift_combo = 1
	car.boost_fuel = 100.0
	race_time = 0.0
	next_cp = 1
	lap_num = 1
	coins_this_run = 0
	countdown_t = 3.2
	last_count_n = 4
	minimap.next_cp_idx = 1
	track.move_beacon_to_checkpoint(1)
	_sync_control_mode()
	_show_screen("countdown")

func _set_paused(p: bool) -> void:
	if p:
		mode = "pause"
		pause_panel.visible = true
		car.controls_enabled = false
		car.inp_steer = 0.0; car.inp_boost = false; car.inp_brake = 0.0; car.inp_throttle = 0.0
		AudioManager.set_driving(false)
	else:
		mode = "race" if countdown_t <= 0.0 else "countdown"
		pause_panel.visible = false
		car.controls_enabled = (countdown_t <= 0.0)
		AudioManager.set_driving(true)

func _show_callout(txt: String, col: Color) -> void:
	lbl_callout.text = txt
	lbl_callout.add_theme_color_override("font_color", col)
	_callout_t = 1.2

func _fmt_time(sec: float) -> String:
	var m := int(sec) / 60
	var s := fmod(sec, 60.0)
	return "%02d:%04.1f" % [m, s]

func _process(dt: float) -> void:
	if petal_fx:
		petal_fx.global_position = car.global_position + Vector3(0.0, 5.5, 0.0)

	if _callout_t > 0.0:
		_callout_t -= dt
		lbl_callout.modulate.a = clampf(_callout_t / 0.4, 0.0, 1.0)
	else:
		lbl_callout.modulate.a = 0.0

	if mode == "countdown":
		countdown_t -= dt
		var n := int(ceil(countdown_t))
		if n != last_count_n:
			last_count_n = n
			if n > 0:
				lbl_count.text = str(n)
				AudioManager.play_sfx("count")
			else:
				lbl_count.text = "GO!"
				AudioManager.play_sfx("go")
		if countdown_t <= 0.0:
			lbl_count.text = ""
			mode = "race"
			car.controls_enabled = true
		_update_hud()
	elif mode == "race":
		race_time += dt
		track.update_collectibles(dt, car.global_position,
			func():
				coins_this_run += 25
				SaveData.add_reward(25, 12)
				car.add_boost(12.0)
				AudioManager.play_sfx("coin", randf_range(0.96, 1.08)),
			func():
				car.add_boost(45.0)
				car.speed = maxf(car.speed, car.max_speed * 0.92)
				AudioManager.play_sfx("nitro_pop")
				_show_callout("NITRO PAD! +45%", Color(0.22, 1.0, 0.65)))
		_check_checkpoints()
		_update_hud()

func _check_checkpoints() -> void:
	var target_idx := track.checkpoints[next_cp % track.checkpoints.size()]
	var cp_pt := track.get_point(target_idx)
	var cp_pos: Vector3 = cp_pt["pos"]
	var dx: float = car.global_position.x - cp_pos.x
	var dz: float = car.global_position.z - cp_pos.z
	if dx * dx + dz * dz < 144.0: # generous 12m Torii archway capture!
		AudioManager.play_sfx("checkpoint")
		car.add_boost(18.0)
		next_cp += 1
		if next_cp > track.checkpoints.size():
			next_cp = 1
			if lap_num >= total_laps:
				_finish_race()
				return
			lap_num += 1
			_show_callout("FINAL LAP!", Color(1.0, 0.78, 0.24))
		minimap.next_cp_idx = next_cp % track.checkpoints.size()
		track.move_beacon_to_checkpoint(next_cp % track.checkpoints.size())

func _finish_race() -> void:
	mode = "finish"
	car.controls_enabled = false
	AudioManager.set_driving(false)
	AudioManager.play_sfx("finish")
	var total_drift := car.drift_total_score + int(car.drift_points_active * car.drift_combo)
	var bonus := 180 + mini(220, total_drift / 30)
	SaveData.add_reward(bonus, bonus)
	if SaveData.best_lap <= 0.0 or race_time < SaveData.best_lap:
		SaveData.best_lap = race_time
	if total_drift > SaveData.best_drift:
		SaveData.best_drift = total_drift
	SaveData.total_laps += total_laps
	SaveData.save_game()
	var info := finish_panel.find_child("lbl_res", true, false) as Label
	if info:
		info.text = "TIME: %s\nDRIFT SCORE: %d\nREWARD: +%d COINS (+%d RUN)" % [_fmt_time(race_time), total_drift, bonus, coins_this_run]
	_show_screen("finish")

func _update_hud() -> void:
	var kmh := int(round(absf(car.speed) * 3.6))
	lbl_speed.text = "%d km/h" % kmh
	lbl_timer.text = _fmt_time(race_time)
	lbl_lap.text = "LAP %d/%d" % [lap_num, total_laps]
	lbl_coins.text = "● %d" % SaveData.coins
	lbl_fps.text = "%d FPS" % Engine.get_frames_per_second()
	bar_boost.value = car.boost_fuel

	var turn := track.get_upcoming_turn(car.track_idx)
	lbl_turn.text = str(turn["text"])
	var sev := int(turn["severity"])
	lbl_turn.add_theme_color_override("font_color", Color(1.0, 0.28, 0.22) if sev >= 3 else (Color(1.0, 0.72, 0.20) if sev == 2 else Color(0.28, 1.0, 0.68)))

	if car.drift_points_active > 30.0:
		lbl_combo.text = "DRIFT +%d  ×%d" % [int(car.drift_points_active), car.drift_combo]
	else:
		lbl_combo.text = ""
