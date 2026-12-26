extends Camera3D
class_name ChaseCamera
# Dynamic cinematic spring chase camera + hero showcase orbit on Start/Garage screens!

var target: CarController
var orbit_mode: bool = true
var orbit_angle: float = 2.35
var _shake: float = 0.0

func add_shake(amount: float) -> void:
	_shake = minf(0.45, _shake + amount)

func _physics_process(dt: float) -> void:
	if not target:
		return
	var car_pos := target.global_position
	if orbit_mode:
		orbit_angle += dt * 0.24
		var desired := car_pos + Vector3(sin(orbit_angle) * 6.8, 2.35, cos(orbit_angle) * 6.8)
		global_position = global_position.lerp(desired, minf(1.0, dt * 4.5))
		fov = lerpf(fov, 48.0, minf(1.0, dt * 4.0))
		look_at(car_pos + Vector3(0.0, 0.95, 0.0), Vector3.UP)
		return

	# Dynamic drift-following spring chase camera with FOV punch on Nitro!
	var cam_yaw := target.heading + target.slip_angle * 0.35
	var dist := 6.6 + (0.85 if target.boosting else 0.0)
	var height := 2.65
	var behind := Vector3(sin(cam_yaw) * dist, height, cos(cam_yaw) * dist)
	var desired_pos := car_pos + behind
	global_position = global_position.lerp(desired_pos, minf(1.0, dt * 8.2))

	_shake = maxf(0.0, _shake - dt * 1.8)
	var sh := (_shake + (0.045 if target.boosting else 0.0))
	var jitter := Vector3(randf_range(-sh, sh), randf_range(-sh, sh), 0.0)
	var target_fov := 56.0 + clampf(absf(target.speed) * 0.24, 0.0, 14.0) + (8.0 if target.boosting else 0.0)
	fov = lerpf(fov, target_fov, minf(1.0, dt * 6.0))
	look_at(car_pos + Vector3(-sin(target.heading) * 3.8, 1.15, -cos(target.heading) * 3.8) + jitter, Vector3.UP)
