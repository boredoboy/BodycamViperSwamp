extends RefCounted

var terrain_noise: FastNoiseLite
var detail_noise: FastNoiseLite

const ARENA_SIZE := 92.0
const ARENA_HALF := 46.0
const PLAY_RADIUS := 39.0
const GRID_RES := 76

func _init() -> void:
	terrain_noise = FastNoiseLite.new()
	terrain_noise.seed = 777
	terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	terrain_noise.frequency = 0.028
	terrain_noise.fractal_octaves = 3

	detail_noise = FastNoiseLite.new()
	detail_noise.seed = 888
	detail_noise.frequency = 0.11
	detail_noise.fractal_octaves = 2

func get_height(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var center_flat := smoothstep(5.0, 16.0, r)
	var hills := (terrain_noise.get_noise_2d(x, z) * 2.4 + detail_noise.get_noise_2d(x, z) * 0.45) * center_flat
	var rim := smoothstep(35.0, 45.0, r) * 5.2
	return hills + rim

func build_world(root: Node3D, textures: Dictionary) -> Dictionary:
	_setup_sky_and_lights(root)
	_build_terrain(root, textures["terrain"])
	_build_boundary_walls(root)
	_build_ruined_outpost(root, textures["concrete"], textures["wood"], textures["gunmetal"])
	_build_trees(root, textures["bark"])
	_build_boulders(root, textures["concrete"])
	_build_fireflies(root)
	var beacon_light: OmniLight3D = root.get_node_or_null("BeaconPost/BeaconLight")
	var fire_light: OmniLight3D = root.get_node_or_null("Campfire/FireLight")
	return {
		"beacon_light": beacon_light,
		"fire_light": fire_light,
	}

func _setup_sky_and_lights(root: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.03, 0.06, 0.11)
	sky_mat.sky_horizon_color = Color(0.13, 0.22, 0.28)
	sky_mat.ground_bottom_color = Color(0.03, 0.04, 0.05)
	sky_mat.ground_horizon_color = Color(0.09, 0.14, 0.16)
	sky_mat.sun_angle_max = 16.0
	sky_mat.sun_curve = 0.18
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.48
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.12

	env.glow_enabled = true
	env.glow_intensity = 0.65
	env.glow_bloom = 0.24
	env.glow_hdr_threshold = 0.9

	env.fog_enabled = true
	env.fog_light_color = Color(0.11, 0.17, 0.21)
	env.fog_density = 0.022

	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.028
	env.volumetric_fog_albedo = Color(0.45, 0.58, 0.64)

	var world_env := WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	root.add_child(world_env)

	var moon := DirectionalLight3D.new()
	moon.name = "MoonLight"
	moon.light_color = Color(0.68, 0.80, 1.0)
	moon.light_energy = 1.05
	moon.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 55.0
	root.add_child(moon)

func _build_terrain(root: Node3D, tex: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step := ARENA_SIZE / float(GRID_RES)
	var moss_col := Color(0.20, 0.28, 0.14, 1.0)
	var mud_col := Color(0.18, 0.14, 0.10, 1.0)
	var stone_col := Color(0.25, 0.27, 0.26, 1.0)

	for iz in range(GRID_RES + 1):
		for ix in range(GRID_RES + 1):
			var wx := -ARENA_HALF + float(ix) * step
			var wz := -ARENA_HALF + float(iz) * step
			var wy := get_height(wx, wz)
			var h_dx := get_height(wx + 0.5, wz) - get_height(wx - 0.5, wz)
			var h_dz := get_height(wx, wz + 0.5) - get_height(wx, wz - 0.5)
			var slope := clampf(Vector2(h_dx, h_dz).length() * 1.1, 0.0, 1.0)

			var col := moss_col.lerp(mud_col, clampf(0.5 - wy * 0.25, 0.0, 1.0))
			col = col.lerp(stone_col, slope * 0.85)

			st.set_color(col)
			st.set_uv(Vector2(float(ix) / float(GRID_RES), float(iz) / float(GRID_RES)))
			st.add_vertex(Vector3(wx, wy, wz))

	var row_len := GRID_RES + 1
	for iz in range(GRID_RES):
		for ix in range(GRID_RES):
			var i00 := iz * row_len + ix
			var i10 := i00 + 1
			var i01 := i00 + row_len
			var i11 := i01 + 1
			st.add_index(i00)
			st.add_index(i10)
			st.add_index(i01)
			st.add_index(i10)
			st.add_index(i11)
			st.add_index(i01)

	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit()

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = tex["normal"]
	mat.roughness = 0.88
	mat.uv1_scale = Vector3(22.0, 22.0, 22.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS

	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	mi.material_override = mat

	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var col_shape := CollisionShape3D.new()
	col_shape.shape = mesh.create_trimesh_shape()
	body.add_child(col_shape)
	body.add_child(mi)
	root.add_child(body)

func _build_boundary_walls(root: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "ArenaBoundary"
	body.collision_layer = 1
	body.collision_mask = 0
	var offsets := [
		Vector3(0, 4, -PLAY_RADIUS),
		Vector3(0, 4, PLAY_RADIUS),
		Vector3(-PLAY_RADIUS, 4, 0),
		Vector3(PLAY_RADIUS, 4, 0),
	]
	var sizes := [
		Vector3(PLAY_RADIUS * 2.2, 10, 2),
		Vector3(PLAY_RADIUS * 2.2, 10, 2),
		Vector3(2, 10, PLAY_RADIUS * 2.2),
		Vector3(2, 10, PLAY_RADIUS * 2.2),
	]
	for i in 4:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = sizes[i]
		cs.shape = box
		cs.position = offsets[i]
		body.add_child(cs)
	root.add_child(body)

func _make_pbr_mat(tex: Dictionary, tint: Color, rough: float, metal: float = 0.0, uv_scale: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = tex["albedo"]
	mat.normal_enabled = true
	mat.normal_texture = tex["normal"]
	mat.roughness = rough
	mat.metallic = metal
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	return mat

func _add_static_box(parent: Node3D, pos: Vector3, size: Vector3, rot_y: float, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	body.rotation.y = rot_y

	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)

func _build_ruined_outpost(root: Node3D, concrete_tex: Dictionary, wood_tex: Dictionary, metal_tex: Dictionary) -> void:
	var concrete_mat := _make_pbr_mat(concrete_tex, Color(0.68, 0.70, 0.68), 0.90, 0.0, 2.0)
	var wood_mat := _make_pbr_mat(wood_tex, Color(0.75, 0.68, 0.58), 0.85, 0.0, 1.5)
	var rust_mat := _make_pbr_mat(metal_tex, Color(0.55, 0.30, 0.22), 0.58, 0.72, 1.0)

	# Low concrete cover walls forming an abandoned perimeter around (0, 0)
	var walls := [
		[Vector3(-6.2, 0.0, -5.0), Vector3(4.5, 1.4, 0.55), 0.25],
		[Vector3(6.4, 0.0, -4.2), Vector3(3.8, 1.8, 0.55), -0.35],
		[Vector3(-5.8, 0.0, 6.2), Vector3(4.2, 1.25, 0.55), -0.2],
		[Vector3(6.8, 0.0, 5.8), Vector3(3.2, 2.1, 0.60), 0.45],
		[Vector3(0.5, 0.0, -9.0), Vector3(5.0, 1.1, 0.55), 0.05],
	]
	for w in walls:
		var p: Vector3 = w[0]
		var sz: Vector3 = w[1]
		var y := get_height(p.x, p.z) + sz.y * 0.5 - 0.15
		_add_static_box(root, Vector3(p.x, y, p.z), sz, w[2], concrete_mat)

	# Concrete pillars
	var pillars := [Vector2(-4.2, -5.7), Vector2(8.1, -3.5), Vector2(5.4, 6.9), Vector2(-3.8, 6.6)]
	for pt in pillars:
		var y := get_height(pt.x, pt.y) + 1.35 - 0.15
		_add_static_box(root, Vector3(pt.x, y, pt.y), Vector3(0.7, 2.7, 0.7), 0.15, concrete_mat)

	# Wooden supply crates
	var crates := [
		[Vector3(-3.2, 0.0, 2.6), Vector3(1.1, 1.0, 1.1), 0.3],
		[Vector3(-2.5, 0.0, 3.6), Vector3(0.85, 0.85, 0.85), -0.4],
		[Vector3(4.2, 0.0, -1.8), Vector3(1.2, 1.05, 1.0), 0.5],
		[Vector3(-7.8, 0.0, -1.5), Vector3(1.1, 1.1, 1.1), 0.15],
	]
	for cr in crates:
		var p: Vector3 = cr[0]
		var sz: Vector3 = cr[1]
		var y := get_height(p.x, p.z) + sz.y * 0.5 - 0.05
		_add_static_box(root, Vector3(p.x, y, p.z), sz, cr[2], wood_mat)

	# Rusty barrels
	var barrels := [Vector2(3.6, -2.7), Vector2(4.7, -0.9), Vector2(-7.2, 4.9)]
	for bp in barrels:
		var by := get_height(bp.x, bp.y) + 0.55 - 0.05
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = Vector3(bp.x, by, bp.y)
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.36
		cyl.bottom_radius = 0.36
		cyl.height = 1.1
		cyl.radial_segments = 12
		var mi := MeshInstance3D.new()
		mi.mesh = cyl
		mi.material_override = rust_mat
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var cshape := CylinderShape3D.new()
		cshape.radius = 0.38
		cshape.height = 1.1
		cs.shape = cshape
		body.add_child(cs)
		root.add_child(body)

	# Warm Campfire pit near outpost
	var fire_root := Node3D.new()
	fire_root.name = "Campfire"
	var fx := -2.2
	var fz := -3.4
	var fy := get_height(fx, fz)
	fire_root.position = Vector3(fx, fy, fz)
	for i in 5:
		var ang := float(i) * TAU / 5.0
		var log_mi := MeshInstance3D.new()
		var log_mesh := CylinderMesh.new()
		log_mesh.top_radius = 0.08
		log_mesh.bottom_radius = 0.10
		log_mesh.height = 0.9
		log_mesh.radial_segments = 6
		log_mi.mesh = log_mesh
		log_mi.material_override = wood_mat
		log_mi.position = Vector3(cos(ang) * 0.22, 0.14, sin(ang) * 0.22)
		log_mi.rotation = Vector3(sin(ang) * 0.9, ang, -cos(ang) * 0.9)
		fire_root.add_child(log_mi)

	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(1.0, 0.45, 0.1)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.45, 0.08)
	ember_mat.emission_energy_multiplier = 3.2
	var ember_mi := MeshInstance3D.new()
	var ember_mesh := SphereMesh.new()
	ember_mesh.radius = 0.24
	ember_mesh.height = 0.3
	ember_mi.mesh = ember_mesh
	ember_mi.material_override = ember_mat
	ember_mi.position = Vector3(0, 0.14, 0)
	fire_root.add_child(ember_mi)

	var fire_light := OmniLight3D.new()
	fire_light.name = "FireLight"
	fire_light.light_color = Color(1.0, 0.56, 0.20)
	fire_light.light_energy = 2.8
	fire_light.omni_range = 14.0
	fire_light.shadow_enabled = true
	fire_light.position = Vector3(0, 0.75, 0)
	fire_root.add_child(fire_light)
	root.add_child(fire_root)

	# Red emergency beacon post on opposite side
	var post_root := Node3D.new()
	post_root.name = "BeaconPost"
	var bx := 6.0
	var bz := 4.4
	post_root.position = Vector3(bx, get_height(bx, bz), bz)
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.06
	pole_mesh.bottom_radius = 0.08
	pole_mesh.height = 2.8
	pole.mesh = pole_mesh
	pole.material_override = rust_mat
	pole.position = Vector3(0, 1.4, 0)
	post_root.add_child(pole)

	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.albedo_color = Color(1.0, 0.18, 0.12)
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color(1.0, 0.14, 0.08)
	bulb_mat.emission_energy_multiplier = 4.0
	var bulb := MeshInstance3D.new()
	var bulb_mesh := SphereMesh.new()
	bulb_mesh.radius = 0.14
	bulb.mesh = bulb_mesh
	bulb.material_override = bulb_mat
	bulb.position = Vector3(0, 2.85, 0)
	post_root.add_child(bulb)

	var beacon_light := OmniLight3D.new()
	beacon_light.name = "BeaconLight"
	beacon_light.light_color = Color(1.0, 0.22, 0.14)
	beacon_light.light_energy = 2.2
	beacon_light.omni_range = 12.0
	beacon_light.position = Vector3(0, 2.9, 0)
	post_root.add_child(beacon_light)
	root.add_child(post_root)

func _build_trees(root: Node3D, bark_tex: Dictionary) -> void:
	var bark_mat := _make_pbr_mat(bark_tex, Color(0.85, 0.80, 0.74), 0.92, 0.0, 2.0)
	var leaf_mat_dark := StandardMaterial3D.new()
	leaf_mat_dark.albedo_color = Color(0.09, 0.17, 0.10)
	leaf_mat_dark.roughness = 0.85
	var leaf_mat_mid := StandardMaterial3D.new()
	leaf_mat_mid.albedo_color = Color(0.13, 0.23, 0.12)
	leaf_mat_mid.roughness = 0.82

	var rng := RandomNumberGenerator.new()
	rng.seed = 4242

	var placed := 0
	var attempts := 0
	while placed < 34 and attempts < 200:
		attempts += 1
		var ang := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(11.5, 36.5)
		var tx := cos(ang) * dist
		var tz := sin(ang) * dist
		var ty := get_height(tx, tz)

		var tree := StaticBody3D.new()
		tree.collision_layer = 1
		tree.collision_mask = 0
		tree.position = Vector3(tx, ty - 0.25, tz)
		tree.rotation.y = rng.randf_range(0.0, TAU)

		var h := rng.randf_range(5.2, 8.6)
		var trunk_r := rng.randf_range(0.28, 0.44)

		var trunk := MeshInstance3D.new()
		var trunk_mesh := CylinderMesh.new()
		trunk_mesh.bottom_radius = trunk_r * 1.35
		trunk_mesh.top_radius = trunk_r * 0.55
		trunk_mesh.height = h
		trunk_mesh.radial_segments = 8
		trunk.mesh = trunk_mesh
		trunk.material_override = bark_mat
		trunk.position = Vector3(0, h * 0.5, 0)
		tree.add_child(trunk)

		# 2 Angled branches
		for b in 2:
			var br := MeshInstance3D.new()
			var br_mesh := CylinderMesh.new()
			br_mesh.bottom_radius = trunk_r * 0.45
			br_mesh.top_radius = trunk_r * 0.15
			br_mesh.height = h * 0.42
			br_mesh.radial_segments = 6
			br.mesh = br_mesh
			br.material_override = bark_mat
			var b_ang := float(b) * PI + rng.randf_range(-0.5, 0.5)
			br.position = Vector3(cos(b_ang) * 0.5, h * 0.62, sin(b_ang) * 0.5)
			br.rotation = Vector3(sin(b_ang) * 0.65, 0.0, -cos(b_ang) * 0.65)
			tree.add_child(br)

		# Layered pine/swamp canopy clusters
		for c in 4:
			var fol := MeshInstance3D.new()
			var fol_mesh := SphereMesh.new()
			fol_mesh.radial_segments = 7
			fol_mesh.rings = 5
			fol_mesh.radius = rng.randf_range(1.4, 2.3)
			fol_mesh.height = fol_mesh.radius * 1.25
			fol.mesh = fol_mesh
			fol.material_override = leaf_mat_dark if c % 2 == 0 else leaf_mat_mid
			var ox := rng.randf_range(-1.1, 1.1)
			var oz := rng.randf_range(-1.1, 1.1)
			var oy := h * rng.randf_range(0.68, 1.04)
			fol.position = Vector3(ox, oy, oz)
			tree.add_child(fol)

		var cs := CollisionShape3D.new()
		var cshape := CylinderShape3D.new()
		cshape.radius = trunk_r * 1.1
		cshape.height = h * 0.8
		cs.shape = cshape
		cs.position = Vector3(0, h * 0.4, 0)
		tree.add_child(cs)

		root.add_child(tree)
		placed += 1

func _build_boulders(root: Node3D, concrete_tex: Dictionary) -> void:
	var rock_mat := _make_pbr_mat(concrete_tex, Color(0.26, 0.30, 0.25), 0.94, 0.0, 1.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001

	for i in 22:
		var ang := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(10.0, 35.0)
		var rx := cos(ang) * dist
		var rz := sin(ang) * dist
		var ry := get_height(rx, rz)

		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = Vector3(rx, ry - 0.15, rz)
		body.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0, TAU), rng.randf_range(-0.2, 0.2))

		var rad := rng.randf_range(0.75, 1.75)
		var rock_mesh := SphereMesh.new()
		rock_mesh.radial_segments = 7
		rock_mesh.rings = 4
		rock_mesh.radius = rad
		rock_mesh.height = rad * rng.randf_range(1.1, 1.5)
		var mi := MeshInstance3D.new()
		mi.mesh = rock_mesh
		mi.scale = Vector3(1.15, 0.78, 1.0)
		mi.material_override = rock_mat
		body.add_child(mi)

		var cs := CollisionShape3D.new()
		var shape := SphereShape3D.new()
		shape.radius = rad * 0.85
		cs.shape = shape
		body.add_child(cs)
		root.add_child(body)

func _build_fireflies(root: Node3D) -> void:
	var p := CPUParticles3D.new()
	p.name = "SwampFireflies"
	p.amount = 75
	p.lifetime = 5.5
	p.preprocess = 3.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(32.0, 3.0, 32.0)
	p.position = Vector3(0.0, 2.2, 0.0)
	p.gravity = Vector3(0.0, 0.04, 0.0)
	p.initial_velocity_min = 0.15
	p.initial_velocity_max = 0.55
	p.direction = Vector3(0.0, 1.0, 0.0)
	p.spread = 180.0
	p.scale_amount_min = 0.03
	p.scale_amount_max = 0.06

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 1.0, 0.35)
	mat.emission_enabled = true
	mat.emission = Color(0.75, 1.0, 0.30)
	mat.emission_energy_multiplier = 3.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	mesh.material = mat
	p.mesh = mesh
	root.add_child(p)
