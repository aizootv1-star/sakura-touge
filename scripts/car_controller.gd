extends Node3D
class_name CarController
# Ultra-fun arcade-sim Japanese drift controller designed so even a 5-year-old drifts cleanly!
# Features: Auto-gas Easy Mode, gentle Auto-Lane Assist, smooth non-spinout drift slides,
# Nitro Boost thrust + quad flames + tire smoke GPUParticles3D, suspension pitch/roll tilt,
# baked crisp 0407 plate mesh, LED headlights/tailbars, and 1-tap LANE reset!

const CAR_SPECS := {
	"kaze": {"name": "Kaze S14", "glb": "res://assets/models/widebody-drift-car.glb", "scale": 2.34, "y_off": 0.297, "max_speed": 62.0, "accel": 28.0, "drift_grip": 0.90, "cost": 0},
	"kuro": {"name": "Kuro GT", "glb": "res://assets/models/widebody-supercar.glb", "scale": 2.36, "y_off": 0.305, "max_speed": 67.0, "accel": 32.0, "drift_grip": 0.94, "cost": 450},
	"ryu":  {"name": "Ryu Hyper", "glb": "res://assets/models/track-only-hypercar.glb", "scale": 2.42, "y_off": 0.238, "max_speed": 73.0, "accel": 36.0, "drift_grip": 0.96, "cost": 950},
}

const PAINTS := [
	{"name": "Sakura Pearl", "color": Color(0.92, 0.58, 0.70)},
	{"name": "Obsidian Gold", "color": Color(0.14, 0.15, 0.18)},
	{"name": "Torii Red", "color": Color(0.82, 0.16, 0.12)},
	{"name": "Jade Emerald", "color": Color(0.10, 0.50, 0.36)},
	{"name": "Midnight Blue", "color": Color(0.12, 0.24, 0.48)},
	{"name": "Snow White", "color": Color(0.90, 0.90, 0.88)},
]

var track: TrackBuilder
var model_pivot: Node3D
var car_mesh_node: Node3D
var smoke_l: GPUParticles3D
var smoke_r: GPUParticles3D
var flame_l: MeshInstance3D
var flame_r: MeshInstance3D
var head_light: SpotLight3D
var tail_light: OmniLight3D
var plate_mesh: MeshInstance3D

# Live physics state
var track_idx: int = 0
var speed: float = 0.0 # m/s
var heading: float = 0.0
var slip_angle: float = 0.0 # rad
var steer_val: float = 0.0
var boost_fuel: float = 100.0
var boosting: bool = false
var current_car_id: String = "kaze"
var max_speed: float = 62.0
var accel_rate: float = 28.0

# Inputs (set by UI touch buttons or keyboard)
var inp_steer: float = 0.0 # -1 left, +1 right
var inp_throttle: float = 0.0
var inp_brake: float = 0.0
var inp_boost: bool = false
var inp_handbrake: bool = false
var controls_enabled: bool = false

# Telemetry
var drift_amount: float = 0.0
var drift_points_active: float = 0.0
var drift_combo: int = 1
var drift_hold_t: float = 0.0
var drift_total_score: int = 0
var lateral_offset: float = 0.0
var on_impact: Callable = Callable()
var _prev_speed: float = 0.0

func setup(p_track: TrackBuilder) -> void:
	track = p_track
	model_pivot = Node3D.new()
	add_child(model_pivot)

	_build_fx()
	load_car(SaveData.active_car)
	reset_to_track(0)

func load_car(car_id: String) -> void:
	if not CAR_SPECS.has(car_id):
		car_id = "kaze"
	current_car_id = car_id
	var spec: Dictionary = CAR_SPECS[car_id]
	max_speed = float(spec["max_speed"])
	accel_rate = float(spec["accel"])

	if car_mesh_node:
		car_mesh_node.queue_free()
		car_mesh_node = null
	var sc: float = float(spec["scale"])
	var scene := load(str(spec["glb"])) as PackedScene
	if scene:
		car_mesh_node = scene.instantiate()
		car_mesh_node.scale = Vector3.ONE * sc
		# Verified from GLB vertex bounds: +Z = low nose, -Z = tall rear spoiler -> rotate 180° to face Godot forward (-Z)!
		car_mesh_node.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		car_mesh_node.position = Vector3(0.0, float(spec["y_off"]) * sc, 0.0)
		model_pivot.add_child(car_mesh_node)
		apply_paint(SaveData.active_paint)

	# Crisp embossed 0407 Japanese license plate on rear bumper (child of unscaled model_pivot, rear = +Z!)
	if plate_mesh:
		plate_mesh.queue_free()
		plate_mesh = null
	plate_mesh = MeshInstance3D.new()
	var pq := QuadMesh.new()
	pq.size = Vector2(0.46, 0.23)
	plate_mesh.mesh = pq
	var pm := StandardMaterial3D.new()
	pm.albedo_texture = load("res://assets/textures/plate_0407.png")
	pm.roughness = 0.35
	pm.emission_enabled = true
	pm.emission = Color(0.95, 0.94, 0.90)
	pm.emission_energy_multiplier = 0.16
	plate_mesh.material_override = pm
	plate_mesh.position = Vector3(0.0, 0.56, 2.28 if car_id != "ryu" else 2.34)
	plate_mesh.rotation_degrees = Vector3(-4.0, 0.0, 0.0)
	model_pivot.add_child(plate_mesh)

func apply_paint(paint_idx: int) -> void:
	if not car_mesh_node:
		return
	var p: Dictionary = PAINTS[clampi(paint_idx, 0, PAINTS.size() - 1)]
	var col: Color = p["color"]
	# Apply glossy showroom clearcoat reflection over existing CC0 textured PBR body!
	for c in car_mesh_node.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi.mesh and mi.mesh.get_surface_count() > 0:
			var orig := mi.mesh.surface_get_material(0)
			if orig is StandardMaterial3D:
				var m := orig.duplicate() as StandardMaterial3D
				# Subtle tint blend keeps wheels/windows/carbon intact while updating showroom finish!
				m.metallic = maxf(m.metallic, 0.52)
				m.roughness = minf(m.roughness, 0.28)
				m.clearcoat_enabled = true
				m.clearcoat = 0.92
				m.clearcoat_roughness = 0.10
				if paint_idx != 0:
					m.albedo_color = Color.WHITE.lerp(col, 0.55)
				mi.material_override = m

func _build_fx() -> void:
	# Thick smooth drift tire smoke puffs (GPUParticles3D!)
	var sm_mat := ParticleProcessMaterial.new()
	sm_mat.direction = Vector3(0.0, 0.45, 1.0)
	sm_mat.spread = 28.0
	sm_mat.initial_velocity_min = 1.6
	sm_mat.initial_velocity_max = 3.8
	sm_mat.gravity = Vector3(0.0, 1.4, 0.0)
	sm_mat.scale_min = 0.75
	sm_mat.scale_max = 2.4
	sm_mat.color = Color(0.95, 0.92, 0.94, 0.42)
	var sm_quad := QuadMesh.new()
	sm_quad.size = Vector2(1.0, 1.0)
	var sm_draw := StandardMaterial3D.new()
	sm_draw.albedo_texture = load("res://assets/textures/smoke_puff.png")
	sm_draw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm_draw.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm_draw.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm_quad.material = sm_draw

	smoke_l = GPUParticles3D.new()
	smoke_l.process_material = sm_mat
	smoke_l.draw_pass_1 = sm_quad
	smoke_l.amount = 28
	smoke_l.lifetime = 0.85
	smoke_l.emitting = false
	smoke_l.position = Vector3(-0.85, 0.25, 1.55)
	add_child(smoke_l)

	smoke_r = smoke_l.duplicate() as GPUParticles3D
	smoke_r.position = Vector3(0.85, 0.25, 1.55)
	add_child(smoke_r)

	# Glowing Nitro Afterburner Cones!
	var fl_mesh := CylinderMesh.new()
	fl_mesh.top_radius = 0.16
	fl_mesh.bottom_radius = 0.02
	fl_mesh.height = 1.35
	var fl_mat := StandardMaterial3D.new()
	fl_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fl_mat.albedo_color = Color(0.18, 1.0, 0.68, 0.92)
	fl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fl_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame_l = MeshInstance3D.new()
	flame_l.mesh = fl_mesh
	flame_l.material_override = fl_mat
	flame_l.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	flame_l.position = Vector3(-0.46, 0.34, 2.75)
	flame_l.visible = false
	model_pivot.add_child(flame_l)

	flame_r = flame_l.duplicate() as MeshInstance3D
	flame_r.position = Vector3(0.46, 0.34, 2.75)
	model_pivot.add_child(flame_r)

	# Headlight beam + tail red glow (makes Moonlit Night & Rain jaw-dropping!)
	head_light = SpotLight3D.new()
	head_light.position = Vector3(0.0, 0.82, -2.0)
	head_light.spot_range = 42.0
	head_light.spot_angle = 36.0
	head_light.light_energy = 2.6
	head_light.light_color = Color(1.0, 0.96, 0.88)
	add_child(head_light)

	tail_light = OmniLight3D.new()
	tail_light.position = Vector3(0.0, 0.68, 2.35)
	tail_light.omni_range = 6.5
	tail_light.light_energy = 1.4
	tail_light.light_color = Color(1.0, 0.22, 0.16)
	add_child(tail_light)

func reset_to_track(idx: int) -> void:
	var pt := track.get_point(idx)
	track_idx = pt["idx"]
	global_position = pt["pos"]
	var fwd: Vector3 = pt["fwd"]
	heading = atan2(-fwd.x, -fwd.z) # Godot -Z is forward!
	rotation = Vector3(0.0, heading, 0.0)
	speed = 0.0
	slip_angle = 0.0
	drift_amount = 0.0
	lateral_offset = 0.0
	boost_fuel = maxf(boost_fuel, 60.0)

func lane_recover() -> void:
	# 1-tap rescue button: plants car neatly centered on track facing forward with gentle rolling speed!
	var near := track.get_nearest(global_position, track_idx)
	var pt: Dictionary = near["pt"]
	track_idx = pt["idx"]
	global_position = pt["pos"]
	var fwd: Vector3 = pt["fwd"]
	heading = atan2(-fwd.x, -fwd.z)
	rotation = Vector3(0.0, heading, 0.0)
	slip_angle = 0.0
	speed = maxf(speed * 0.55, 10.0)
	AudioManager.play_sfx("reset")

func add_boost(amount: float) -> void:
	boost_fuel = clampf(boost_fuel + amount, 0.0, 100.0)

func _physics_process(dt: float) -> void:
	if not track:
		return
	var easy := (SaveData.drive_mode == "easy")
	var throttle := inp_throttle
	var brake := inp_brake
	var steer_in := inp_steer

	# Keyboard convenience (testing / Bluetooth keyboard)
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): steer_in = -1.0
	elif Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): steer_in = 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): throttle = 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): brake = 1.0
	var boost_in := inp_boost or Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_B)

	# Optional Tilt steering
	if SaveData.tilt_steer and controls_enabled and absf(steer_in) < 0.05:
		var grav := Input.get_accelerometer()
		if grav.length() > 1.0:
			steer_in = clampf(grav.x / 4.2, -1.0, 1.0)

	if not controls_enabled:
		throttle = 0.0; brake = 1.0; steer_in = 0.0; boost_in = false
	elif easy and brake < 0.2 and not inp_handbrake:
		throttle = maxf(throttle, 0.92) # Kid-friendly auto-gas!

	# Smooth responsive steering
	steer_val = lerpf(steer_val, steer_in, minf(1.0, dt * (9.5 if easy else 8.0)))

	# Nitro Boost logic
	boosting = controls_enabled and boost_in and boost_fuel > 1.5
	if boosting:
		throttle = 1.0
		boost_fuel = maxf(0.0, boost_fuel - 26.0 * dt)
	else:
		boost_fuel = minf(100.0, boost_fuel + (3.2 + drift_amount * 20.0) * dt)

	# Acceleration & top speed
	var target_max := max_speed * (1.28 if boosting else 1.0)
	var thrust := (throttle * accel_rate * (1.62 if boosting else 1.0)) - brake * 36.0
	var drag := speed * (0.34 if throttle > 0.1 else 0.72)
	speed = clampf(speed + (thrust - drag) * dt, -12.0, target_max)

	# Arcade-sim drift yaw + forgiving counter-steer!
	var spd_factor := clampf(absf(speed) / 14.0, 0.0, 1.0)
	var turn_rate := lerpf(2.25, 1.55, clampf(absf(speed) / 60.0, 0.0, 1.0))
	if inp_handbrake:
		turn_rate *= 1.38
		speed = maxf(0.0, speed - 10.0 * dt)

	var near := track.get_nearest(global_position, track_idx)
	track_idx = int(near["idx"])
	var pt: Dictionary = near["pt"]
	lateral_offset = float(near["lateral"])

	# Gentle Auto-Lane Assist: softly steers car around corners & keeps kids cleanly inside road!
	var assist_steer := 0.0
	if controls_enabled and SaveData.auto_lane and speed > 8.0:
		var look_pt := track.get_point(track_idx + 8)
		var look_fwd: Vector3 = look_pt["fwd"]
		var track_h := atan2(-look_fwd.x, -look_fwd.z)
		var h_err := wrapf(track_h - heading, -PI, PI)
		var pull := clampf(-lateral_offset / 6.5, -1.0, 1.0) * (0.36 if easy else 0.16)
		assist_steer = clampf(-h_err * (0.48 if easy else 0.22) - pull, -0.45, 0.45)

	heading -= (steer_val * turn_rate - assist_steer * (1.0 - absf(steer_val) * 0.5)) * spd_factor * dt

	# Slip angle gives that buttery, smoky Japanese touge drift feel WITHOUT spinning out!
	var target_slip := steer_val * (0.58 if inp_handbrake else 0.40) * spd_factor
	slip_angle = lerpf(slip_angle, target_slip, minf(1.0, dt * 6.5))
	drift_amount = clampf((absf(slip_angle) - 0.10) / 0.36, 0.0, 1.0) if speed > 14.0 else 0.0

	# Move along heading + slip vector
	var move_h := heading + slip_angle * 0.55
	var move_dir := Vector3(-sin(move_h), 0.0, -cos(move_h))
	global_position += move_dir * speed * dt

	# Soft forgiving guardrail clamp (never falls off cliff, never glitches into trees!)
	near = track.get_nearest(global_position, track_idx)
	track_idx = int(near["idx"])
	pt = near["pt"]
	lateral_offset = float(near["lateral"])
	var max_lat := TrackBuilder.ROAD_WIDTH * 0.5 - 1.05
	if absf(lateral_offset) > max_lat:
		var sgn := signf(lateral_offset)
		global_position = pt["pos"] + pt["right"] * (sgn * max_lat)
		if _prev_speed > 18.0 and on_impact.is_valid():
			on_impact.call()
		speed *= 0.86
		slip_angle *= 0.5
		AudioManager.play_sfx("crash", 0.95, -5.0)
		if SaveData.haptics:
			Input.vibrate_handheld(22)

	# Hug road elevation smoothly
	global_position.y = lerpf(global_position.y, pt["pos"].y, minf(1.0, dt * 16.0))
	rotation.y = heading

	# Suspension body roll, squat & dive visual juice!
	var accel_g := (speed - _prev_speed) / maxf(dt, 0.001)
	_prev_speed = speed
	if model_pivot:
		model_pivot.rotation.z = lerpf(model_pivot.rotation.z, -steer_val * 0.065 * spd_factor - slip_angle * 0.04, minf(1.0, dt * 9.0))
		model_pivot.rotation.x = lerpf(model_pivot.rotation.x, clampf(accel_g * 0.0032, -0.055, 0.055), minf(1.0, dt * 8.0))
		model_pivot.position.y = lerpf(model_pivot.position.y, (0.04 if boosting else 0.0), minf(1.0, dt * 10.0))

	# Particles & Nitro flames
	if smoke_l and smoke_r:
		var smoke_on := drift_amount > 0.22 and speed > 14.0
		smoke_l.emitting = smoke_on
		smoke_r.emitting = smoke_on
	if flame_l and flame_r:
		flame_l.visible = boosting
		flame_r.visible = boosting
		if boosting:
			var flicker := 0.85 + randf() * 0.45
			flame_l.scale = Vector3(1.0, flicker, 1.0)
			flame_r.scale = Vector3(1.0, flicker * 0.95, 1.0)

	# Drift combo score engine!
	if controls_enabled and drift_amount > 0.20:
		drift_hold_t = 2.6
		drift_points_active += drift_amount * speed * 14.0 * dt
		drift_combo = mini(10, 1 + int(drift_points_active / 380.0))
	elif drift_hold_t > 0.0:
		drift_hold_t -= dt
		if drift_hold_t <= 0.0 and drift_points_active > 50.0:
			drift_total_score += int(drift_points_active * drift_combo)
			drift_points_active = 0.0
			drift_combo = 1

	# Feed live multi-layer Vorbis engine/drift/nitro audio!
	var rpm_norm := clampf(fmod(absf(speed) * 3.6, 52.0) / 52.0 * 0.72 + (absf(speed) / target_max) * 0.42, 0.08, 1.0)
	AudioManager.update_car(rpm_norm, throttle, drift_amount, boosting, absf(speed) * 3.6)

func set_headlight_power(energy: float) -> void:
	if head_light:
		head_light.light_energy = energy
