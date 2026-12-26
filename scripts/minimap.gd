extends Control
class_name TrackMinimap
# Clean glowing rotating minimap showing the full touge loop, checkpoint markers, and player arrow!

var track: TrackBuilder
var car: CarController
var next_cp_idx: int = 0
var _pts: PackedVector2Array = PackedVector2Array()
var _min_p: Vector2 = Vector2.ZERO
var _scale_f: float = 1.0

func setup(p_track: TrackBuilder, p_car: CarController) -> void:
	track = p_track
	car = p_car
	var min_x := INF; var max_x := -INF
	var min_z := INF; var max_z := -INF
	for p in track.points:
		var pos: Vector3 = p["pos"]
		min_x = minf(min_x, pos.x); max_x = maxf(max_x, pos.x)
		min_z = minf(min_z, pos.z); max_z = maxf(max_z, pos.z)
	_min_p = Vector2(min_x, min_z)
	var span := maxf(max_x - min_x, max_z - min_z)
	_scale_f = (size.x - 24.0) / maxf(1.0, span)
	_pts.clear()
	for i in range(0, track.points.size(), 4):
		var pos: Vector3 = track.points[i]["pos"]
		_pts.append(_map_pt(pos))
	if not _pts.is_empty():
		_pts.append(_pts[0])
	queue_redraw()

func _map_pt(wp: Vector3) -> Vector2:
	return Vector2(12.0 + (wp.x - _min_p.x) * _scale_f, 12.0 + (wp.z - _min_p.y) * _scale_f)

func _process(_dt: float) -> void:
	if visible and car:
		queue_redraw()

func _draw() -> void:
	var rad := size.x * 0.5
	draw_circle(Vector2(rad, rad), rad, Color(0.05, 0.07, 0.09, 0.62))
	draw_arc(Vector2(rad, rad), rad - 1.5, 0.0, TAU, 48, Color(1.0, 0.68, 0.78, 0.45), 2.0)
	if _pts.size() < 3:
		return
	# Dark road outline + crisp emerald/white route ribbon
	draw_polyline(_pts, Color(0.02, 0.03, 0.04, 0.85), 8.0, true)
	draw_polyline(_pts, Color(0.95, 0.94, 0.90, 0.72), 4.0, true)
	# Active next Torii checkpoint beacon dot!
	if track and not track.checkpoints.is_empty():
		var cp_pt := track.get_point(track.checkpoints[next_cp_idx % track.checkpoints.size()])
		draw_circle(_map_pt(cp_pt["pos"]), 5.5, Color(1.0, 0.34, 0.22, 0.95))
		draw_arc(_map_pt(cp_pt["pos"]), 8.5, 0.0, TAU, 16, Color(1.0, 0.78, 0.36, 0.75), 1.8)
	# Player arrow pointing along car heading!
	if car:
		var mp := _map_pt(car.global_position)
		var fwd := Vector2(-sin(car.heading), -cos(car.heading)).normalized()
		var rgt := Vector2(-fwd.y, fwd.x)
		var tri := PackedVector2Array([mp + fwd * 8.0, mp - fwd * 5.5 + rgt * 5.0, mp - fwd * 5.5 - rgt * 5.0])
		draw_colored_polygon(tri, Color(0.22, 1.0, 0.66, 1.0))
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0.04, 0.08, 0.06), 1.5, true)
