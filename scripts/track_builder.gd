extends Node3D
class_name TrackBuilder
# Builds a 1.3 km sweeping banked Japanese Sakura Mountain Touge circuit with:
# - PolyHaven CC0 wet PBR asphalt & terrain skirt (real puddles reflecting HDRI sky!)
# - 3D glowing braking racing-line chevrons (Emerald -> Amber -> Crimson into hairpins!)
# - MultiMesh towering Sakura blossom trees (japanese_camphor_bark + alpha-cutout blossom cards)
# - CC0 Red Japanese Torii checkpoint gates + glowing sky beacon + stone lanterns + maples + bamboo + guardrails + tea house
# - Metallic beveled 3D gold Sakura medallions + apex Nitro Boost chevron pads
# - Soft volumetric-style golden sun shafts piercing the canopy!

const ROAD_WIDTH := 12.8
const SAMPLE_STEP := 2.2

var points: Array[Dictionary] = []
var total_length: float = 0.0
var checkpoints: Array[int] = []
var medallions: Array[Dictionary] = []
var nitro_pads: Array[Dictionary] = []

var road_mat: ShaderMaterial
var racing_line_mesh: MeshInstance3D
var sky_beacon: MeshInstance3D
var medallion_mm: MultiMeshInstance3D
var _medallion_xf: Array[Transform3D] = []
var _medallion_rot_t: float = 0.0
var _coin_tex: Texture2D
var _god_rays: Array[MeshInstance3D] = []

func build_world() -> void:
	_build_spline()
	_build_road_and_terrain()
	_build_racing_line()
	_build_sakura_forest()
	_build_cc0_landmarks()
	_build_collectibles()
	_build_god_rays()
	_build_sky_beacon()

func _build_spline() -> void:
	# Handcrafted sweeping mountain touge loop (wide hairpins + fast canyon sweepers + elevation waves!)
	var ctrl: Array[Vector3] = [
		Vector3(0.0, 0.0, 0.0),
		Vector3(0.0, 1.5, -82.0),
		Vector3(38.0, 5.2, -162.0),
		Vector3(118.0, 9.5, -196.0),
		Vector3(198.0, 13.0, -158.0),
		Vector3(236.0, 16.5, -86.0),
		Vector3(195.0, 14.0, -18.0),
		Vector3(212.0, 9.5, 62.0),
		Vector3(172.0, 5.0, 132.0),
		Vector3(96.0, 2.2, 168.0),
		Vector3(26.0, 0.8, 128.0),
		Vector3(-24.0, 0.0, 74.0),
	]
	var curve := Curve3D.new()
	var n := ctrl.size()
	for i in range(n):
		var p_prev := ctrl[(i - 1 + n) % n]
		var p_curr := ctrl[i]
		var p_next := ctrl[(i + 1) % n]
		var tang := (p_next - p_prev) * 0.24
		curve.add_point(p_curr, -tang, tang)
	# Close loop smoothly
	curve.add_point(ctrl[0], -(ctrl[1] - ctrl[n - 1]) * 0.24, (ctrl[1] - ctrl[n - 1]) * 0.24)
	curve.bake_interval = SAMPLE_STEP

	total_length = curve.get_baked_length()
	var count := maxi(16, int(total_length / SAMPLE_STEP))
	points.clear()
	for i in range(count):
		var d := float(i) * total_length / float(count)
		var p := curve.sample_baked(d, true)
		var p_f := curve.sample_baked(fmod(d + SAMPLE_STEP, total_length), true)
		var p_b := curve.sample_baked(fmod(d - SAMPLE_STEP + total_length, total_length), true)
		var fwd := (p_f - p_b)
		fwd.y = 0.0
		if fwd.length_squared() < 0.0001:
			fwd = Vector3.FORWARD
		fwd = fwd.normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		# Approximate signed curvature for braking color + HUD turn warnings!
		var f1 := (p_f - p).normalized()
		var f0 := (p - p_b).normalized()
		var turn_vec := f0.cross(f1)
		var curv := turn_vec.y # + left, - right
		points.append({
			"pos": p,
			"fwd": fwd,
			"right": right,
			"dist": d,
			"curv": curv,
			"idx": i,
		})

	# Place 6 evenly spaced Torii checkpoints around the loop
	checkpoints.clear()
	for c in range(6):
		checkpoints.append(int(round(float(c) * float(count) / 6.0)) % count)

func get_point(idx: int) -> Dictionary:
	var n := points.size()
	return points[((idx % n) + n) % n]

func get_nearest(world_pos: Vector3, hint_idx: int = -1) -> Dictionary:
	var n := points.size()
	var best_i := 0
	var best_d2 := INF
	if hint_idx >= 0:
		for off in range(-28, 29):
			var i := ((hint_idx + off) % n + n) % n
			var ppos: Vector3 = points[i]["pos"]
			var dx: float = world_pos.x - ppos.x
			var dz: float = world_pos.z - ppos.z
			var d2: float = dx * dx + dz * dz
			if d2 < best_d2:
				best_d2 = d2
				best_i = i
		# Safety fallback if player jumped far
		if best_d2 > 900.0:
			hint_idx = -1
	if hint_idx < 0:
		for i in range(n):
			var ppos2: Vector3 = points[i]["pos"]
			var dx: float = world_pos.x - ppos2.x
			var dz: float = world_pos.z - ppos2.z
			var d2: float = dx * dx + dz * dz
			if d2 < best_d2:
				best_d2 = d2
				best_i = i
	var pt := points[best_i]
	var pt_pos: Vector3 = pt["pos"]
	var pt_right: Vector3 = pt["right"]
	var delta: Vector3 = world_pos - pt_pos
	var lateral: float = delta.dot(pt_right)
	return {
		"idx": best_i,
		"pt": pt,
		"lateral": lateral,
		"dist_sq": best_d2,
	}

func get_upcoming_turn(idx: int) -> Dictionary:
	var max_curv := 0.0
	var sum_c := 0.0
	for k in range(8, 30):
		var c: float = get_point(idx + k)["curv"]
		sum_c += c
		if absf(c) > absf(max_curv):
			max_curv = c
	var strength := absf(sum_c)
	if strength < 0.36:
		return {"text": "", "dir": 0, "severity": 0}
	var dir_s := 1 if sum_c > 0.0 else -1 # + left, - right
	if strength > 1.05:
		return {"text": "◀ HAIRPIN" if dir_s > 0 else "HAIRPIN ▶", "dir": dir_s, "severity": 3}
	if strength > 0.65:
		return {"text": "◀ SHARP" if dir_s > 0 else "SHARP ▶", "dir": dir_s, "severity": 2}
	return {"text": "↖ CURVE" if dir_s > 0 else "CURVE ↗", "dir": dir_s, "severity": 1}

func _build_road_and_terrain() -> void:
	var n := points.size()
	var st_road := SurfaceTool.new()
	st_road.begin(Mesh.PRIMITIVE_TRIANGLES)

	var st_terr := SurfaceTool.new()
	st_terr.begin(Mesh.PRIMITIVE_TRIANGLES)

	var hw := ROAD_WIDTH * 0.5
	var uv_y := 0.0

	for i in range(n + 1):
		var p0 := points[i % n]
		var pos: Vector3 = p0["pos"]
		var right: Vector3 = p0["right"]
		var d: float = float(i) * SAMPLE_STEP

		# Road ribbon vertices (L, R)
		var l_pos := pos - right * hw
		var r_pos := pos + right * hw
		st_road.set_normal(Vector3.UP)
		st_road.set_uv(Vector2(0.0, d * 0.25))
		st_road.add_vertex(l_pos)
		st_road.set_normal(Vector3.UP)
		st_road.set_uv(Vector2(1.0, d * 0.25))
		st_road.add_vertex(r_pos)

		# Scenic Japanese valley embankment skirt (6 verts across per ring!)
		var offsets := [-62.0, -28.0, -hw - 2.4, -hw + 0.1, hw - 0.1, hw + 2.4, 28.0, 62.0]
		var h_offs := [18.0, 6.2, 0.25, -0.05, -0.05, 0.25, -3.5, -14.0]
		for k in range(offsets.size()):
			var ox: float = offsets[k]
			var oy: float = h_offs[k]
			# Natural organic mountain waviness outside shoulders
			if absf(ox) > hw + 3.0:
				oy += sin(float(i) * 0.16 + ox * 0.11) * 2.4 + cos(float(i) * 0.07) * 1.8
			st_terr.set_uv(Vector2(ox * 0.11, d * 0.11))
			st_terr.add_vertex(pos + right * ox + Vector3(0.0, oy, 0.0))

	for i in range(n):
		var b := i * 2
		st_road.add_index(b); st_road.add_index(b + 1); st_road.add_index(b + 2)
		st_road.add_index(b + 1); st_road.add_index(b + 3); st_road.add_index(b + 2)
		var tb := i * 8
		for k in range(7):
			var a0 := tb + k
			var a1 := tb + k + 1
			var c0 := tb + 8 + k
			var c1 := tb + 8 + k + 1
			st_terr.add_index(a0); st_terr.add_index(a1); st_terr.add_index(c0)
			st_terr.add_index(a1); st_terr.add_index(c1); st_terr.add_index(c0)

	st_road.generate_tangents()
	var road_mi := MeshInstance3D.new()
	road_mi.mesh = st_road.commit()
	road_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	road_mat = ShaderMaterial.new()
	road_mat.shader = load("res://assets/shaders/wet_road.gdshader")
	road_mat.set_shader_parameter("albedo_tex", load("res://assets/textures/asphalt_albedo.jpg"))
	road_mat.set_shader_parameter("normal_tex", load("res://assets/textures/asphalt_normal.jpg"))
	road_mat.set_shader_parameter("rough_tex", load("res://assets/textures/asphalt_rough.jpg"))
	road_mi.material_override = road_mat
	add_child(road_mi)

	st_terr.generate_normals()
	st_terr.generate_tangents()
	var terr_mi := MeshInstance3D.new()
	terr_mi.mesh = st_terr.commit()
	var t_mat := StandardMaterial3D.new()
	t_mat.albedo_texture = load("res://assets/textures/terrain_albedo.jpg")
	t_mat.normal_enabled = true
	t_mat.normal_texture = load("res://assets/textures/terrain_normal.jpg")
	t_mat.roughness_texture = load("res://assets/textures/terrain_rough.jpg")
	t_mat.roughness = 0.92
	t_mat.albedo_color = Color(0.84, 0.88, 0.78)
	terr_mi.material_override = t_mat
	add_child(terr_mi)

	# Distant majestic misty Kyoto mountain ring surrounding the whole valley!
	var mt_st := SurfaceTool.new()
	mt_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3(105.0, -24.0, -10.0)
	var segs := 64
	for i in range(segs + 1):
		var ang := float(i) / float(segs) * TAU
		var rad := 360.0 + sin(ang * 5.0) * 38.0
		var h := 68.0 + sin(ang * 7.0 + 1.2) * 32.0 + cos(ang * 3.0) * 24.0
		var bx := center.x + cos(ang) * rad
		var bz := center.z + sin(ang) * rad
		mt_st.set_uv(Vector2(float(i) * 0.6, 0.0))
		mt_st.add_vertex(Vector3(bx, -38.0, bz))
		mt_st.set_uv(Vector2(float(i) * 0.6, 1.0))
		mt_st.add_vertex(Vector3(bx * 0.98, h, bz * 0.98))
	for i in range(segs):
		var k := i * 2
		mt_st.add_index(k); mt_st.add_index(k + 2); mt_st.add_index(k + 1)
		mt_st.add_index(k + 1); mt_st.add_index(k + 2); mt_st.add_index(k + 3)
	mt_st.generate_normals()
	var mt_mi := MeshInstance3D.new()
	mt_mi.mesh = mt_st.commit()
	var mt_mat := StandardMaterial3D.new()
	mt_mat.albedo_texture = load("res://assets/textures/rock_albedo.jpg")
	mt_mat.albedo_color = Color(0.28, 0.34, 0.32)
	mt_mat.roughness = 0.98
	mt_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mt_mi.material_override = mt_mat
	add_child(mt_mi)

func _build_racing_line() -> void:
	# Glowing animated chevron guide strip flush on road surface (shows direction & braking!)
	var n := points.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_g := 1.25
	for i in range(n + 1):
		var p := points[i % n]
		var pos: Vector3 = p["pos"] + Vector3(0.0, 0.045, 0.0)
		var r: Vector3 = p["right"]
		var d: float = float(i) * SAMPLE_STEP
		st.set_uv(Vector2(0.0, d * 0.5))
		st.add_vertex(pos - r * half_g)
		st.set_uv(Vector2(1.0, d * 0.5))
		st.add_vertex(pos + r * half_g)
	for i in range(n):
		var b := i * 2
		st.add_index(b); st.add_index(b + 1); st.add_index(b + 2)
		st.add_index(b + 1); st.add_index(b + 3); st.add_index(b + 2)
	racing_line_mesh = MeshInstance3D.new()
	racing_line_mesh.mesh = st.commit()
	racing_line_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rm := ShaderMaterial.new()
	rm.shader = load("res://assets/shaders/racing_line.gdshader")
	rm.set_shader_parameter("guide_color", Color(0.20, 1.0, 0.64))
	racing_line_mesh.material_override = rm
	add_child(racing_line_mesh)

func _build_sakura_forest() -> void:
	# Ghost-of-Tsushima-style Sakura trees: real scanned camphor bark trunks + layered alpha-cutout blossom cluster cards!
	# Only 2 MultiMeshInstance3D draw calls for 220 lush towering cherry blossom trees -> butter-smooth mobile FPS!
	var rng := RandomNumberGenerator.new()
	rng.seed = 4070407

	var trunk_xf: Array[Transform3D] = []
	var card_xf: Array[Transform3D] = []
	var card_colors: Array[Color] = []

	var n := points.size()
	for i in range(0, n, 4):
		var pt := points[i]
		for side in [-1.0, 1.0]:
			var off := ROAD_WIDTH * 0.5 + rng.randf_range(3.6, 13.5)
			if i % 8 == 0:
				off = ROAD_WIDTH * 0.5 + rng.randf_range(12.0, 26.0)
			var base_pos: Vector3 = pt["pos"] + pt["right"] * (side * off)
			base_pos.y += (2.1 if side < 0 else -0.6) if off > 12.0 else 0.0
			var sc := rng.randf_range(0.88, 1.38)
			var yaw := rng.randf_range(0.0, TAU)
			var pt_r: Vector3 = pt["right"]
			var lean: Vector3 = pt_r * (-side * rng.randf_range(0.18, 0.34)) # arches beautifully OVER the road!
			var basis_t := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng.randf_range(0.95, 1.18), sc))
			trunk_xf.append(Transform3D(basis_t, base_pos - Vector3(0, 0.25, 0)))

			# 6 lush crossing blossom cloud cards forming an airy full-bloom canopy arching over asphalt
			var top_pos := base_pos + Vector3(0, 5.4 * sc, 0) + lean * 6.0 * sc
			for k in range(6):
				var ca := float(k) * 1.047 + yaw
				var c_off := Vector3(cos(ca) * 1.85 * sc, rng.randf_range(-0.65, 1.35) * sc, sin(ca) * 1.85 * sc)
				var c_sz := rng.randf_range(4.4, 6.2) * sc
				var cb := Basis.from_euler(Vector3(rng.randf_range(-0.45, 0.45), ca + rng.randf_range(-0.3, 0.3), rng.randf_range(-0.25, 0.25))).scaled(Vector3(c_sz, c_sz, 1.0))
				card_xf.append(Transform3D(cb, top_pos + c_off))
				# Rich subtle pink-to-snow-blush variation per canopy card
				var t_c := rng.randf()
				card_colors.append(Color(1.0, lerpf(0.76, 0.94, t_c), lerpf(0.86, 0.96, t_c)))

	# Trunk MultiMesh
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.20
	trunk_mesh.bottom_radius = 0.42
	trunk_mesh.height = 6.2
	trunk_mesh.radial_segments = 7
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_texture = load("res://assets/textures/bark_albedo.jpg")
	trunk_mat.normal_enabled = true
	trunk_mat.normal_texture = load("res://assets/textures/bark_normal.jpg")
	trunk_mat.roughness = 0.94
	var tr_mm := MultiMesh.new()
	tr_mm.transform_format = MultiMesh.TRANSFORM_3D
	tr_mm.mesh = trunk_mesh
	tr_mm.instance_count = trunk_xf.size()
	for i in range(trunk_xf.size()):
		tr_mm.set_instance_transform(i, trunk_xf[i].translated_local(Vector3(0, 3.0, 0)))
	var tr_mmi := MultiMeshInstance3D.new()
	tr_mmi.multimesh = tr_mm
	tr_mmi.material_override = trunk_mat
	add_child(tr_mmi)

	# Sakura Blossom Card MultiMesh (double-sided alpha-cutout with gentle warm glow!)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var bl_mat := StandardMaterial3D.new()
	bl_mat.albedo_texture = load("res://assets/textures/sakura_cluster.png")
	bl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	bl_mat.alpha_scissor_threshold = 0.35
	bl_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bl_mat.vertex_color_use_as_albedo = true
	bl_mat.roughness = 0.72
	bl_mat.backlight_enabled = true
	bl_mat.backlight = Color(0.95, 0.56, 0.72)
	var bl_mm := MultiMesh.new()
	bl_mm.transform_format = MultiMesh.TRANSFORM_3D
	bl_mm.use_colors = true
	bl_mm.mesh = quad
	bl_mm.instance_count = card_xf.size()
	for i in range(card_xf.size()):
		bl_mm.set_instance_transform(i, card_xf[i])
		bl_mm.set_instance_color(i, card_colors[i])
	var bl_mmi := MultiMeshInstance3D.new()
	bl_mmi.multimesh = bl_mm
	bl_mmi.material_override = bl_mat
	bl_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bl_mmi)

func _extract_glb_mesh(path: String) -> Array:
	var scene := load(path) as PackedScene
	if not scene:
		return []
	var inst := scene.instantiate()
	var found: Array = []
	for c in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if mi and mi.mesh:
			found.append([mi.mesh, mi.material_override])
	inst.queue_free()
	return found

func _spawn_mm(glb_path: String, xforms: Array[Transform3D], tint: Color = Color.WHITE, emissive: bool = false, emit_col: Color = Color.BLACK) -> void:
	if xforms.is_empty():
		return
	var pairs := _extract_glb_mesh(glb_path)
	if pairs.is_empty():
		return
	var mesh: Mesh = pairs[0][0]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if tint != Color.WHITE or emissive:
		var base_mat := mesh.surface_get_material(0)
		var mat := (base_mat.duplicate() if base_mat else StandardMaterial3D.new()) as StandardMaterial3D
		if mat:
			mat.albedo_color = mat.albedo_color * tint
			if emissive:
				mat.emission_enabled = true
				mat.emission = emit_col
				mat.emission_energy_multiplier = 0.85
			mmi.material_override = mat
	add_child(mmi)

func _build_cc0_landmarks() -> void:
	var n := points.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026

	# 1. Red Japanese Torii Gates spanning the road at every checkpoint!
	var torii_xf: Array[Transform3D] = []
	for ci in checkpoints:
		var pt := get_point(ci)
		var fwd: Vector3 = pt["fwd"]
		var yaw := atan2(fwd.x, fwd.z)
		var b := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * 6.8)
		torii_xf.append(Transform3D(b, pt["pos"] + Vector3(0.0, 4.9, 0.0)))
	_spawn_mm("res://assets/models/red-japanese-torii-gate.glb", torii_xf)

	# 2. Stone Pagoda Lanterns along both shoulders (warm glowing windows!)
	var lan_xf: Array[Transform3D] = []
	for i in range(10, n, 20):
		var pt := points[i]
		for side in [-1.0, 1.0]:
			var lp: Vector3 = pt["pos"] + pt["right"] * (side * (ROAD_WIDTH * 0.5 + 1.85))
			var b := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * 1.45)
			lan_xf.append(Transform3D(b, lp + Vector3(0.0, 1.32, 0.0)))
	_spawn_mm("res://assets/models/stone-pagoda-lantern.glb", lan_xf, Color.WHITE, true, Color(1.0, 0.72, 0.34))

	# 3. Red Japanese Maple Trees (crimson pop contrasting pink Sakura!)
	var maple_xf: Array[Transform3D] = []
	for i in range(6, n, 14):
		var pt := points[i]
		var side := 1.0 if (i / 14) % 2 == 0 else -1.0
		var mp: Vector3 = pt["pos"] + pt["right"] * (side * (ROAD_WIDTH * 0.5 + rng.randf_range(5.5, 16.0)))
		var sc := rng.randf_range(3.6, 5.2)
		var b := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * sc)
		maple_xf.append(Transform3D(b, mp + Vector3(0.0, sc * 0.78, 0.0)))
	_spawn_mm("res://assets/models/red-japanese-maple.glb", maple_xf)

	# 4. Bamboo Grove Clusters along canyon road
	var bamb_xf: Array[Transform3D] = []
	for i in range(4, n, 16):
		var pt := points[i]
		var side := -1.0 if (i / 16) % 2 == 0 else 1.0
		var bp: Vector3 = pt["pos"] + pt["right"] * (side * (ROAD_WIDTH * 0.5 + rng.randf_range(4.2, 10.5)))
		var sc := rng.randf_range(3.8, 5.6)
		var b := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * sc)
		bamb_xf.append(Transform3D(b, bp + Vector3(0.0, sc * 0.85, 0.0)))
	_spawn_mm("res://assets/models/bamboo-grove-cluster.glb", bamb_xf)

	# 5. Steel Highway Guardrails on sharp outer curves (local +X runs parallel along fwd!)
	var rail_xf: Array[Transform3D] = []
	for i in range(0, n, 3):
		var pt := points[i]
		var c: float = pt["curv"]
		if absf(c) > 0.018:
			var out_side := 1.0 if c > 0.0 else -1.0
			var rp: Vector3 = pt["pos"] + pt["right"] * (out_side * (ROAD_WIDTH * 0.5 + 0.55))
			var fwd: Vector3 = pt["fwd"]
			var yaw := atan2(-fwd.z, fwd.x)
			var b := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * 3.1)
			rail_xf.append(Transform3D(b, rp + Vector3(0.0, 0.55, 0.0)))
	_spawn_mm("res://assets/models/steel-highway-guardrail.glb", rail_xf)

	# 6. Volcanic Mossy Boulders tucked into cliffs
	var rock_xf: Array[Transform3D] = []
	for i in range(12, n, 26):
		var pt := points[i]
		var side := -1.0 if (i % 52 == 12) else 1.0
		var rk: Vector3 = pt["pos"] + pt["right"] * (side * (ROAD_WIDTH * 0.5 + rng.randf_range(4.8, 9.0)))
		var sc := rng.randf_range(1.6, 3.0)
		var b := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3.ONE * sc)
		rock_xf.append(Transform3D(b, rk + Vector3(0.0, sc * 0.25, 0.0)))
	_spawn_mm("res://assets/models/mossy-boulder.glb", rock_xf, Color(0.55, 0.58, 0.52))

	# 7. Iconic Japanese Tea House beside Start/Finish straight!
	var p_start := get_point(4)
	var th_pos: Vector3 = p_start["pos"] + p_start["right"] * (ROAD_WIDTH * 0.5 + 11.5)
	var p_sr: Vector3 = p_start["right"]
	var th_b := Basis(Vector3.UP, atan2(p_sr.x, p_sr.z) + PI).scaled(Vector3.ONE * 5.2)
	_spawn_mm("res://assets/models/japanese-tea-house.glb", [Transform3D(th_b, th_pos + Vector3(0.0, 3.4, 0.0))])

func _build_collectibles() -> void:
	# Sleek beveled metallic 3D gold Sakura medallions (NO cheap neon donuts!)
	medallions.clear()
	nitro_pads.clear()
	_medallion_xf.clear()

	var n := points.size()
	for i in range(14, n - 8, 12):
		var pt := points[i]
		var side := sin(float(i) * 0.22) * 2.2
		var mp: Vector3 = pt["pos"] + pt["right"] * side + Vector3(0.0, 1.05, 0.0)
		medallions.append({"pos": mp, "taken": false, "phase": float(i) * 0.3})
		_medallion_xf.append(Transform3D(Basis(), mp))

	var coin_mesh := CylinderMesh.new()
	coin_mesh.top_radius = 0.56
	coin_mesh.bottom_radius = 0.56
	coin_mesh.height = 0.14
	coin_mesh.radial_segments = 24
	var coin_mat := StandardMaterial3D.new()
	coin_mat.albedo_texture = load("res://assets/textures/medallion_gold.png")
	coin_mat.metallic = 0.92
	coin_mat.roughness = 0.22
	coin_mat.emission_enabled = true
	coin_mat.emission = Color(1.0, 0.78, 0.25)
	coin_mat.emission_energy_multiplier = 0.45

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = coin_mesh
	mm.instance_count = medallions.size()
	medallion_mm = MultiMeshInstance3D.new()
	medallion_mm.multimesh = mm
	medallion_mm.material_override = coin_mat
	medallion_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(medallion_mm)

	# Glowing Apex Nitro Chevron Pads flush on asphalt (every ~90 m!)
	var pad_mesh := BoxMesh.new()
	pad_mesh.size = Vector3(4.2, 0.08, 6.2)
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.14, 0.98, 0.62)
	pad_mat.emission_enabled = true
	pad_mat.emission = Color(0.18, 1.0, 0.66)
	pad_mat.emission_energy_multiplier = 1.65
	pad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pad_mat.albedo_color.a = 0.78
	for i in range(42, n - 20, 48):
		var pt := points[i]
		var pm := MeshInstance3D.new()
		pm.mesh = pad_mesh
		pm.material_override = pad_mat
		var p_fwd: Vector3 = pt["fwd"]
		var yaw: float = atan2(p_fwd.x, p_fwd.z)
		pm.transform = Transform3D(Basis(Vector3.UP, yaw), pt["pos"] + Vector3(0.0, 0.07, 0.0))
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pm)
		nitro_pads.append({"pos": pt["pos"], "cooldown": 0.0})

func _build_god_rays() -> void:
	# Soft slanted golden volumetric light shafts piercing the Sakura canopy!
	var cone := CylinderMesh.new()
	cone.top_radius = 1.4
	cone.bottom_radius = 4.6
	cone.height = 24.0
	cone.radial_segments = 12
	var gmat := ShaderMaterial.new()
	gmat.shader = load("res://assets/shaders/god_ray.gdshader")
	_god_rays.clear()
	var n := points.size()
	for i in range(8, n, 26):
		var pt := points[i]
		var gr := MeshInstance3D.new()
		gr.mesh = cone
		gr.material_override = gmat
		gr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gr.position = pt["pos"] + Vector3(-4.0, 10.5, 0.0)
		gr.rotation_degrees = Vector3(14.0, 0.0, -34.0)
		add_child(gr)
		_god_rays.append(gr)

func _build_sky_beacon() -> void:
	# Tall translucent vermilion-gold pillar glowing above the NEXT active Torii checkpoint!
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.45
	cyl.bottom_radius = 1.8
	cyl.height = 64.0
	cyl.radial_segments = 16
	sky_beacon = MeshInstance3D.new()
	sky_beacon.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.42, 0.28, 0.24)
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sky_beacon.material_override = mat
	sky_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sky_beacon)
	move_beacon_to_checkpoint(1)

func move_beacon_to_checkpoint(cp_slot: int) -> void:
	if checkpoints.is_empty():
		return
	var idx := checkpoints[cp_slot % checkpoints.size()]
	var pt := get_point(idx)
	sky_beacon.position = pt["pos"] + Vector3(0.0, 32.0, 0.0)

func reset_collectibles() -> void:
	for m in medallions:
		m["taken"] = false
	for p in nitro_pads:
		p["cooldown"] = 0.0

func set_weather_visuals(mode: String) -> void:
	if road_mat:
		road_mat.set_shader_parameter("wetness", 0.92 if mode == "rain" else (0.58 if mode == "golden" else (0.35 if mode == "day" else 0.72)))
	var show_rays := (mode == "golden" or mode == "day")
	for gr in _god_rays:
		gr.visible = show_rays

func update_collectibles(dt: float, car_pos: Vector3, on_coin: Callable, on_nitro: Callable) -> void:
	_medallion_rot_t += dt
	var mm := medallion_mm.multimesh
	var spin_basis := Basis(Vector3.UP, _medallion_rot_t * 2.5) * Basis(Vector3.RIGHT, PI * 0.5)
	for i in range(medallions.size()):
		var m := medallions[i]
		if m["taken"]:
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -200, 0)))
			continue
		var mp: Vector3 = m["pos"]
		var dx := mp.x - car_pos.x
		var dz := mp.z - car_pos.z
		if dx * dx + dz * dz < 18.5: # generous 4.3m magnetic pickup!
			m["taken"] = true
			mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -200, 0)))
			on_coin.call()
		else:
			var bob := sin(_medallion_rot_t * 2.8 + float(m["phase"])) * 0.16
			mm.set_instance_transform(i, Transform3D(spin_basis, mp + Vector3(0, bob, 0)))

	for pad in nitro_pads:
		if pad["cooldown"] > 0.0:
			pad["cooldown"] = maxf(0.0, float(pad["cooldown"]) - dt)
			continue
		var pp: Vector3 = pad["pos"]
		if (pp.x - car_pos.x) * (pp.x - car_pos.x) + (pp.z - car_pos.z) * (pp.z - car_pos.z) < 22.0:
			pad["cooldown"] = 8.0
			on_nitro.call()
