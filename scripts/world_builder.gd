extends RefCounted

var terrain_noise: FastNoiseLite
var detail_noise: FastNoiseLite

const ARENA_SIZE := 120.0
const ARENA_HALF := 60.0
const PLAY_RADIUS := 52.0
const GRID_RES := 96

const LOCATIONS := [
    {"id": "outpost", "name": "RANGER OUTPOST", "pos": Vector2(0.0, 0.0), "radius": 10.5},
    {"id": "tower", "name": "RADIO TOWER", "pos": Vector2(28.0, -26.0), "radius": 10.0},
    {"id": "chopper", "name": "CRASHED CHOPPER", "pos": Vector2(-28.0, -24.0), "radius": 10.0},
    {"id": "shack", "name": "SWAMP SHACK", "pos": Vector2(26.0, 26.0), "radius": 11.5},
    {"id": "barn", "name": "OLD BARN", "pos": Vector2(-26.0, 26.0), "radius": 10.5},
    {"id": "shrine", "name": "SERPENT SHRINE", "pos": Vector2(0.0, -37.0), "radius": 9.5},
]

func _init() -> void:
    terrain_noise = FastNoiseLite.new()
    terrain_noise.seed = 777
    terrain_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
    terrain_noise.frequency = 0.025
    terrain_noise.fractal_octaves = 3

    detail_noise = FastNoiseLite.new()
    detail_noise.seed = 888
    detail_noise.frequency = 0.10
    detail_noise.fractal_octaves = 2

func get_height(x: float, z: float) -> float:
    var p := Vector2(x, z)
    var r := p.length()

    var flat_mask := smoothstep(5.0, 14.0, r)
    for loc in LOCATIONS:
        var lp: Vector2 = loc["pos"]
        if lp.length() > 1.0:
            var d := p.distance_to(lp)
            flat_mask *= smoothstep(5.5, 13.0, d)

    var hills := (terrain_noise.get_noise_2d(x, z) * 2.5 + detail_noise.get_noise_2d(x, z) * 0.42) * flat_mask

    var shrine_d := p.distance_to(Vector2(0.0, -37.0))
    var shrine_hill := (1.0 - smoothstep(4.0, 12.0, shrine_d)) * 1.65

    var pond_d := p.distance_to(Vector2(26.0, 26.0))
    var pond_dip := (1.0 - smoothstep(4.5, 11.5, pond_d)) * 1.15

    var rim := smoothstep(47.0, 58.0, r) * 5.8
    return hills + shrine_hill - pond_dip + rim

func get_location_name(world_pos: Vector3) -> String:
    var p := Vector2(world_pos.x, world_pos.z)
    for loc in LOCATIONS:
        var lp: Vector2 = loc["pos"]
        var rad: float = loc["radius"]
        if p.distance_to(lp) <= rad:
            return String(loc["name"])
    return "DARK WILDERNESS"

func is_spawn_clear(x: float, z: float) -> bool:
    var p := Vector2(x, z)
    for loc in LOCATIONS:
        var lp: Vector2 = loc["pos"]
        if p.distance_to(lp) < 6.5:
            return false
    return true

func get_pickup_spots() -> Array[Dictionary]:
    return [
        {"pos": Vector2(-4.5, 3.8), "kind": "ammo"},
        {"pos": Vector2(4.8, -3.2), "kind": "ammo"},
        {"pos": Vector2(28.0, -21.0), "kind": "ammo"},
        {"pos": Vector2(31.5, -26.5), "kind": "med"},
        {"pos": Vector2(-24.5, -22.0), "kind": "ammo"},
        {"pos": Vector2(-31.0, -26.5), "kind": "med"},
        {"pos": Vector2(26.0, 27.0), "kind": "ammo"},
        {"pos": Vector2(20.5, 20.5), "kind": "med"},
        {"pos": Vector2(-26.0, 25.5), "kind": "ammo"},
        {"pos": Vector2(-22.5, 29.5), "kind": "med"},
        {"pos": Vector2(0.0, -37.0), "kind": "ammo"},
        {"pos": Vector2(0.0, -32.0), "kind": "med"},
    ]

func build_world(root: Node3D, textures: Dictionary) -> Dictionary:
    _setup_sky_and_lights(root)
    _build_terrain(root, textures["terrain"])
    _build_boundary_walls(root)
    _build_ruined_outpost(root, textures["concrete"], textures["wood"], textures["gunmetal"])
    _build_radio_tower(root, textures["concrete"], textures["gunmetal"])
    _build_crashed_chopper(root, textures["gunmetal"], textures["wood"])
    _build_swamp_shack(root, textures["wood"], textures["bark"])
    _build_old_barn(root, textures["wood"], textures["concrete"], textures["gunmetal"])
    _build_serpent_shrine(root, textures["concrete"])
    _build_trees(root, textures["bark"])
    _build_boulders(root, textures["concrete"])
    _build_fireflies(root)

    var beacon_light: OmniLight3D = root.get_node_or_null("BeaconPost/BeaconLight")
    var fire_light: OmniLight3D = root.get_node_or_null("Campfire/FireLight")
    var tower_strobe: OmniLight3D = root.get_node_or_null("RadioTower/TowerStrobe")
    var chopper_strobe: OmniLight3D = root.get_node_or_null("CrashedChopper/ChopperStrobe")
    return {
        "beacon_light": beacon_light,
        "fire_light": fire_light,
        "tower_strobe": tower_strobe,
        "chopper_strobe": chopper_strobe,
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
    env.ambient_light_energy = 0.50
    env.tonemap_mode = Environment.TONE_MAPPER_ACES
    env.tonemap_exposure = 1.12

    env.glow_enabled = true
    env.glow_intensity = 0.65
    env.glow_bloom = 0.24
    env.glow_hdr_threshold = 0.9

    env.fog_enabled = true
    env.fog_light_color = Color(0.11, 0.17, 0.21)
    env.fog_density = 0.020

    env.volumetric_fog_enabled = true
    env.volumetric_fog_density = 0.024
    env.volumetric_fog_albedo = Color(0.45, 0.58, 0.64)

    var world_env := WorldEnvironment.new()
    world_env.name = "WorldEnvironment"
    world_env.environment = env
    root.add_child(world_env)

    var moon := DirectionalLight3D.new()
    moon.name = "MoonLight"
    moon.light_color = Color(0.68, 0.80, 1.0)
    moon.light_energy = 1.08
    moon.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
    moon.shadow_enabled = true
    moon.directional_shadow_max_distance = 65.0
    root.add_child(moon)

func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
    var ab := b - a
    var len_sq := ab.length_squared()
    if len_sq < 0.0001:
        return p.distance_to(a)
    var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
    return p.distance_to(a + ab * t)

func _build_terrain(root: Node3D, tex: Dictionary) -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)

    var step := ARENA_SIZE / float(GRID_RES)
    var moss_col := Color(0.20, 0.29, 0.14, 1.0)
    var mud_col := Color(0.18, 0.14, 0.10, 1.0)
    var stone_col := Color(0.26, 0.28, 0.27, 1.0)
    var trail_col := Color(0.26, 0.21, 0.15, 1.0)

    var trails := [
        [Vector2(0, 0), Vector2(28, -26)],
        [Vector2(0, 0), Vector2(-28, -24)],
        [Vector2(0, 0), Vector2(20, 20)],
        [Vector2(0, 0), Vector2(-26, 26)],
        [Vector2(0, 0), Vector2(0, -37)],
    ]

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

            var pt := Vector2(wx, wz)
            var min_trail := 999.0
            for tr in trails:
                min_trail = minf(min_trail, _dist_to_segment(pt, tr[0], tr[1]))
            if min_trail < 2.4:
                col = col.lerp(trail_col, 1.0 - smoothstep(0.9, 2.4, min_trail))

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
    mat.uv1_scale = Vector3(28.0, 28.0, 28.0)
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
        Vector3(PLAY_RADIUS * 2.2, 12, 2),
        Vector3(PLAY_RADIUS * 2.2, 12, 2),
        Vector3(2, 12, PLAY_RADIUS * 2.2),
        Vector3(2, 12, PLAY_RADIUS * 2.2),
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

func _make_glow_mat(col: Color, energy: float) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = col
    mat.emission_enabled = true
    mat.emission = col
    mat.emission_energy_multiplier = energy
    return mat

func _add_static_box(parent: Node3D, pos: Vector3, size: Vector3, rot: Vector3, mat: Material) -> StaticBody3D:
    var body := StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 0
    body.position = pos
    body.rotation = rot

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
    return body

func _add_static_cyl(parent: Node3D, pos: Vector3, r_top: float, r_bot: float, h: float, rot: Vector3, mat: Material, segs: int = 10) -> StaticBody3D:
    var body := StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 0
    body.position = pos
    body.rotation = rot

    var cyl := CylinderMesh.new()
    cyl.top_radius = r_top
    cyl.bottom_radius = r_bot
    cyl.height = h
    cyl.radial_segments = segs
    var mi := MeshInstance3D.new()
    mi.mesh = cyl
    mi.material_override = mat
    body.add_child(mi)

    var cs := CollisionShape3D.new()
    var cshape := CylinderShape3D.new()
    cshape.radius = maxf(r_top, r_bot)
    cshape.height = h
    cs.shape = cshape
    body.add_child(cs)
    parent.add_child(body)
    return body

func _add_beam(parent: Node3D, a: Vector3, b: Vector3, r_bot: float, r_top: float, mat: Material) -> void:
    var y_axis := (b - a).normalized()
    var ref := Vector3.FORWARD if absf(y_axis.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
    var x_axis := y_axis.cross(ref).normalized()
    var z_axis := x_axis.cross(y_axis).normalized()
    var length := a.distance_to(b)

    var body := StaticBody3D.new()
    body.collision_layer = 1
    body.collision_mask = 0
    body.transform = Transform3D(Basis(x_axis, y_axis, z_axis), (a + b) * 0.5)

    var cyl := CylinderMesh.new()
    cyl.top_radius = r_top
    cyl.bottom_radius = r_bot
    cyl.height = length
    cyl.radial_segments = 6
    var mi := MeshInstance3D.new()
    mi.mesh = cyl
    mi.material_override = mat
    body.add_child(mi)

    var cs := CollisionShape3D.new()
    var cshape := CylinderShape3D.new()
    cshape.radius = maxf(r_top, r_bot)
    cshape.height = length
    cs.shape = cshape
    body.add_child(cs)
    parent.add_child(body)

func _add_vis_box(parent: Node3D, pos: Vector3, size: Vector3, rot: Vector3, mat: Material) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    mi.mesh = bm
    mi.material_override = mat
    mi.position = pos
    mi.rotation = rot
    parent.add_child(mi)
    return mi

func _build_ruined_outpost(root: Node3D, concrete_tex: Dictionary, wood_tex: Dictionary, metal_tex: Dictionary) -> void:
    var concrete_mat := _make_pbr_mat(concrete_tex, Color(0.68, 0.70, 0.68), 0.90, 0.0, 2.0)
    var wood_mat := _make_pbr_mat(wood_tex, Color(0.75, 0.68, 0.58), 0.85, 0.0, 1.5)
    var rust_mat := _make_pbr_mat(metal_tex, Color(0.55, 0.30, 0.22), 0.58, 0.72, 1.0)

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
        _add_static_box(root, Vector3(p.x, y, p.z), sz, Vector3(0, float(w[2]), 0), concrete_mat)

    var pillars := [Vector2(-4.2, -5.7), Vector2(8.1, -3.5), Vector2(5.4, 6.9), Vector2(-3.8, 6.6)]
    for pt in pillars:
        var p2: Vector2 = pt
        var y := get_height(p2.x, p2.y) + 1.35 - 0.15
        _add_static_box(root, Vector3(p2.x, y, p2.y), Vector3(0.7, 2.7, 0.7), Vector3(0, 0.15, 0), concrete_mat)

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
        _add_static_box(root, Vector3(p.x, y, p.z), sz, Vector3(0, float(cr[2]), 0), wood_mat)

    var barrels := [Vector2(3.6, -2.7), Vector2(4.7, -0.9), Vector2(-7.2, 4.9)]
    for bp in barrels:
        var b2: Vector2 = bp
        var by := get_height(b2.x, b2.y) + 0.55 - 0.05
        _add_static_cyl(root, Vector3(b2.x, by, b2.y), 0.36, 0.36, 1.1, Vector3.ZERO, rust_mat, 10)

    var fire_root := Node3D.new()
    fire_root.name = "Campfire"
    var fx := -2.2
    var fz := -3.4
    fire_root.position = Vector3(fx, get_height(fx, fz), fz)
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

    var ember_mi := MeshInstance3D.new()
    var ember_mesh := SphereMesh.new()
    ember_mesh.radius = 0.24
    ember_mesh.height = 0.3
    ember_mi.mesh = ember_mesh
    ember_mi.material_override = _make_glow_mat(Color(1.0, 0.45, 0.08), 3.2)
    ember_mi.position = Vector3(0, 0.14, 0)
    fire_root.add_child(ember_mi)

    var fire_light := OmniLight3D.new()
    fire_light.name = "FireLight"
    fire_light.light_color = Color(1.0, 0.56, 0.20)
    fire_light.light_energy = 2.8
    fire_light.omni_range = 14.0
    fire_light.position = Vector3(0, 0.75, 0)
    fire_root.add_child(fire_light)
    root.add_child(fire_root)

    var post_root := Node3D.new()
    post_root.name = "BeaconPost"
    var bx := 6.0
    var bz := 4.4
    post_root.position = Vector3(bx, get_height(bx, bz), bz)
    _add_static_cyl(post_root, Vector3(0, 1.4, 0), 0.06, 0.08, 2.8, Vector3.ZERO, rust_mat, 8)
    var bulb := MeshInstance3D.new()
    var bulb_mesh := SphereMesh.new()
    bulb_mesh.radius = 0.14
    bulb.mesh = bulb_mesh
    bulb.material_override = _make_glow_mat(Color(1.0, 0.14, 0.08), 4.0)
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

func _build_radio_tower(root: Node3D, concrete_tex: Dictionary, metal_tex: Dictionary) -> void:
    var tower_root := Node3D.new()
    tower_root.name = "RadioTower"
    var tx := 28.0
    var tz := -26.0
    var ty := get_height(tx, tz)
    tower_root.position = Vector3(tx, ty, tz)
    root.add_child(tower_root)

    var steel_mat := _make_pbr_mat(metal_tex, Color(0.45, 0.48, 0.52), 0.55, 0.75, 1.0)
    var red_paint := _make_pbr_mat(metal_tex, Color(0.65, 0.18, 0.16), 0.65, 0.4, 1.0)
    var conc_mat := _make_pbr_mat(concrete_tex, Color(0.58, 0.62, 0.60), 0.9, 0.0, 2.0)

    var corners := [Vector2(-1.6, -1.6), Vector2(1.6, -1.6), Vector2(-1.6, 1.6), Vector2(1.6, 1.6)]
    for c in corners:
        var c2: Vector2 = c
        _add_static_box(tower_root, Vector3(c2.x, 0.35, c2.y), Vector3(0.65, 0.9, 0.65), Vector3.ZERO, conc_mat)
        _add_beam(tower_root, Vector3(c2.x, 0.4, c2.y), Vector3(c2.x * 0.42, 13.8, c2.y * 0.42), 0.13, 0.08, red_paint)

    for lvl in range(1, 5):
        var h := float(lvl) * 3.2
        var frac := clampf((h - 0.4) / 13.4, 0.0, 1.0)
        var w := lerpf(3.2, 1.35, frac)
        _add_vis_box(tower_root, Vector3(0, h, -w * 0.5), Vector3(w, 0.12, 0.12), Vector3.ZERO, steel_mat)
        _add_vis_box(tower_root, Vector3(0, h, w * 0.5), Vector3(w, 0.12, 0.12), Vector3.ZERO, steel_mat)
        _add_vis_box(tower_root, Vector3(-w * 0.5, h, 0), Vector3(0.12, 0.12, w), Vector3.ZERO, steel_mat)
        _add_vis_box(tower_root, Vector3(w * 0.5, h, 0), Vector3(0.12, 0.12, w), Vector3.ZERO, steel_mat)

    _add_vis_box(tower_root, Vector3(0, 13.8, 0), Vector3(1.5, 0.18, 1.5), Vector3.ZERO, steel_mat)
    _add_static_cyl(tower_root, Vector3(0, 15.6, 0), 0.04, 0.08, 3.6, Vector3.ZERO, steel_mat, 6)
    var top_bulb := MeshInstance3D.new()
    var tbm := SphereMesh.new()
    tbm.radius = 0.22
    top_bulb.mesh = tbm
    top_bulb.material_override = _make_glow_mat(Color(1.0, 0.12, 0.08), 5.0)
    top_bulb.position = Vector3(0, 17.5, 0)
    tower_root.add_child(top_bulb)

    var strobe := OmniLight3D.new()
    strobe.name = "TowerStrobe"
    strobe.light_color = Color(1.0, 0.18, 0.12)
    strobe.light_energy = 3.2
    strobe.omni_range = 16.0
    strobe.position = Vector3(0, 17.6, 0)
    tower_root.add_child(strobe)

    var bk := Vector3(4.5, 0.0, 1.0)
    _add_static_box(tower_root, bk + Vector3(0, 0.05, 0), Vector3(4.4, 0.35, 4.4), Vector3.ZERO, conc_mat)
    _add_static_box(tower_root, bk + Vector3(0, 2.75, 0), Vector3(4.6, 0.35, 4.6), Vector3.ZERO, conc_mat)
    _add_static_box(tower_root, bk + Vector3(0, 1.4, -2.0), Vector3(4.4, 2.5, 0.35), Vector3.ZERO, conc_mat)
    _add_static_box(tower_root, bk + Vector3(-2.0, 1.4, 0), Vector3(0.35, 2.5, 4.0), Vector3.ZERO, conc_mat)
    _add_static_box(tower_root, bk + Vector3(2.0, 1.4, 0), Vector3(0.35, 2.5, 4.0), Vector3.ZERO, conc_mat)
    _add_static_box(tower_root, bk + Vector3(-1.35, 1.4, 2.0), Vector3(1.6, 2.5, 0.35), Vector3.ZERO, conc_mat)
    _add_static_box(tower_root, bk + Vector3(1.35, 1.4, 2.0), Vector3(1.6, 2.5, 0.35), Vector3.ZERO, conc_mat)
    _add_static_box(tower_root, bk + Vector3(0, 0.7, -1.2), Vector3(1.8, 0.9, 0.7), Vector3.ZERO, steel_mat)
    _add_vis_box(tower_root, bk + Vector3(-0.35, 1.35, -1.25), Vector3(0.55, 0.4, 0.25), Vector3.ZERO, _make_glow_mat(Color(0.2, 1.0, 0.4), 2.5))
    _add_vis_box(tower_root, bk + Vector3(0.35, 1.35, -1.25), Vector3(0.55, 0.4, 0.25), Vector3.ZERO, _make_glow_mat(Color(0.15, 0.85, 0.35), 2.0))

    var bunker_light := OmniLight3D.new()
    bunker_light.light_color = Color(0.35, 1.0, 0.55)
    bunker_light.light_energy = 1.9
    bunker_light.omni_range = 9.0
    bunker_light.position = bk + Vector3(0, 2.2, 0.2)
    tower_root.add_child(bunker_light)

func _build_crashed_chopper(root: Node3D, metal_tex: Dictionary, wood_tex: Dictionary) -> void:
    var ch_root := Node3D.new()
    ch_root.name = "CrashedChopper"
    var cx := -28.0
    var cz := -24.0
    var cy := get_height(cx, cz)
    ch_root.position = Vector3(cx, cy + 0.15, cz)
    ch_root.rotation = Vector3(0.14, 0.75, -0.24)
    root.add_child(ch_root)

    var hull_mat := _make_pbr_mat(metal_tex, Color(0.22, 0.28, 0.24), 0.48, 0.65, 1.5)
    var dark_steel := _make_pbr_mat(metal_tex, Color(0.14, 0.15, 0.17), 0.4, 0.85, 1.0)
    var wood_mat := _make_pbr_mat(wood_tex, Color(0.7, 0.62, 0.52), 0.85, 0.0, 1.5)

    var glass_mat := StandardMaterial3D.new()
    glass_mat.albedo_color = Color(0.15, 0.45, 0.65, 0.78)
    glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    glass_mat.roughness = 0.12
    glass_mat.metallic = 0.3
    glass_mat.emission_enabled = true
    glass_mat.emission = Color(0.08, 0.24, 0.38)

    _add_static_box(ch_root, Vector3(0, 1.15, 0), Vector3(1.9, 1.65, 4.4), Vector3.ZERO, hull_mat)
    _add_static_box(ch_root, Vector3(0, 0.92, -2.5), Vector3(1.55, 1.2, 1.5), Vector3(0.28, 0, 0), hull_mat)
    _add_vis_box(ch_root, Vector3(0, 1.45, -2.25), Vector3(1.48, 0.85, 1.35), Vector3(-0.35, 0, 0), glass_mat)

    _add_static_cyl(ch_root, Vector3(-1.05, 0.25, -0.2), 0.06, 0.06, 4.6, Vector3(PI * 0.5, 0, 0), dark_steel, 8)
    _add_static_cyl(ch_root, Vector3(1.05, 0.25, -0.2), 0.06, 0.06, 4.6, Vector3(PI * 0.5, 0, 0), dark_steel, 8)

    _add_static_box(ch_root, Vector3(0, 1.35, 4.2), Vector3(0.48, 0.52, 4.5), Vector3(-0.08, 0, 0), hull_mat)
    _add_vis_box(ch_root, Vector3(0, 2.05, 6.2), Vector3(0.14, 1.45, 0.85), Vector3(0.25, 0, 0), hull_mat)
    _add_vis_box(ch_root, Vector3(0.18, 1.75, 6.25), Vector3(0.06, 1.1, 0.14), Vector3(0.5, 0, 0), dark_steel)

    _add_static_cyl(ch_root, Vector3(0, 2.25, -0.2), 0.22, 0.26, 0.55, Vector3.ZERO, dark_steel, 8)
    for b in 4:
        var ang := float(b) * PI * 0.5 + 0.35
        var z_tilt := -0.14 if b % 2 == 0 else 0.08
        _add_vis_box(ch_root, Vector3(cos(ang) * 2.1, 2.38, -0.2 + sin(ang) * 2.1), Vector3(4.2, 0.05, 0.24), Vector3(0.08, -ang, z_tilt), dark_steel)

    var strobe_bulb := MeshInstance3D.new()
    var sb_m := SphereMesh.new()
    sb_m.radius = 0.16
    strobe_bulb.mesh = sb_m
    strobe_bulb.material_override = _make_glow_mat(Color(0.25, 0.65, 1.0), 4.5)
    strobe_bulb.position = Vector3(0, 2.05, 2.2)
    ch_root.add_child(strobe_bulb)

    var strobe := OmniLight3D.new()
    strobe.name = "ChopperStrobe"
    strobe.light_color = Color(0.32, 0.72, 1.0)
    strobe.light_energy = 3.0
    strobe.omni_range = 14.0
    strobe.position = Vector3(0, 2.25, 2.2)
    ch_root.add_child(strobe)

    var smoke := CPUParticles3D.new()
    smoke.amount = 24
    smoke.lifetime = 3.2
    smoke.position = Vector3(0.2, 1.9, 0.5)
    smoke.direction = Vector3(0.15, 1.0, 0.1)
    smoke.spread = 22.0
    smoke.initial_velocity_min = 1.0
    smoke.initial_velocity_max = 2.2
    smoke.gravity = Vector3(0, 0.3, 0)
    smoke.scale_amount_min = 0.25
    smoke.scale_amount_max = 0.75
    var sm_mesh := BoxMesh.new()
    sm_mesh.size = Vector3.ONE
    var sm_mat := StandardMaterial3D.new()
    sm_mat.albedo_color = Color(0.14, 0.15, 0.16, 0.55)
    sm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    sm_mesh.material = sm_mat
    smoke.mesh = sm_mesh
    ch_root.add_child(smoke)

    _add_static_box(root, Vector3(cx + 3.8, get_height(cx + 3.8, cz + 2.0) + 0.45, cz + 2.0), Vector3(1.1, 0.9, 1.0), Vector3(0, 0.4, 0), wood_mat)
    _add_static_box(root, Vector3(cx - 3.6, get_height(cx - 3.6, cz - 2.4) + 0.4, cz - 2.4), Vector3(0.9, 0.8, 0.9), Vector3(0, -0.5, 0), wood_mat)

func _build_swamp_shack(root: Node3D, wood_tex: Dictionary, bark_tex: Dictionary) -> void:
    var sh_root := Node3D.new()
    sh_root.name = "SwampShack"
    var sx := 26.0
    var sz := 26.0
    var water_y := -0.45
    sh_root.position = Vector3(sx, 0.0, sz)
    root.add_child(sh_root)

    var wood_mat := _make_pbr_mat(wood_tex, Color(0.62, 0.52, 0.42), 0.86, 0.0, 2.0)
    var log_mat := _make_pbr_mat(bark_tex, Color(0.58, 0.52, 0.46), 0.90, 0.0, 1.5)

    var water_mi := MeshInstance3D.new()
    var wm := PlaneMesh.new()
    wm.size = Vector2(21.0, 21.0)
    water_mi.mesh = wm
    var w_mat := StandardMaterial3D.new()
    w_mat.albedo_color = Color(0.05, 0.12, 0.09, 0.88)
    w_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    w_mat.roughness = 0.08
    w_mat.metallic = 0.25
    water_mi.material_override = w_mat
    water_mi.position = Vector3(0, water_y, 0)
    sh_root.add_child(water_mi)

    var deck_y := 0.85
    for px in [-2.6, 0.0, 2.6]:
        for pz in [-3.0, 0.0, 3.0]:
            _add_static_cyl(sh_root, Vector3(px, deck_y * 0.5 - 0.6, pz), 0.14, 0.16, 2.8, Vector3.ZERO, log_mat, 8)

    _add_static_box(sh_root, Vector3(0, deck_y, 0), Vector3(5.8, 0.24, 6.8), Vector3.ZERO, wood_mat)

    var ramp_start := Vector3(-6.2, get_height(sx - 6.2, sz - 6.2) - 0.05, -6.2)
    var ramp_end := Vector3(-1.4, deck_y + 0.02, -3.3)
    var ramp_mid := (ramp_start + ramp_end) * 0.5
    var ramp_len := ramp_start.distance_to(ramp_end)
    var ramp_dir := (ramp_end - ramp_start).normalized()
    var ramp_yaw := atan2(ramp_dir.x, ramp_dir.z)
    var horiz_len := Vector2(ramp_dir.x, ramp_dir.z).length()
    var ramp_pitch := -atan2(ramp_dir.y, horiz_len)
    _add_static_box(sh_root, ramp_mid, Vector3(1.9, 0.18, ramp_len), Vector3(ramp_pitch, ramp_yaw, 0.0), wood_mat)

    _add_static_box(sh_root, Vector3(0, deck_y + 1.45, 3.15), Vector3(5.4, 2.6, 0.24), Vector3.ZERO, wood_mat)
    _add_static_box(sh_root, Vector3(-2.6, deck_y + 1.45, 1.1), Vector3(0.24, 2.6, 4.2), Vector3.ZERO, wood_mat)
    _add_static_box(sh_root, Vector3(2.6, deck_y + 1.45, 1.1), Vector3(0.24, 2.6, 4.2), Vector3.ZERO, wood_mat)
    _add_static_box(sh_root, Vector3(-1.75, deck_y + 1.45, -0.95), Vector3(1.85, 2.6, 0.24), Vector3.ZERO, wood_mat)
    _add_static_box(sh_root, Vector3(1.75, deck_y + 1.45, -0.95), Vector3(1.85, 2.6, 0.24), Vector3.ZERO, wood_mat)
    _add_static_box(sh_root, Vector3(0, deck_y + 2.45, -0.95), Vector3(1.8, 0.65, 0.24), Vector3.ZERO, wood_mat)

    _add_vis_box(sh_root, Vector3(-1.55, deck_y + 3.25, 1.1), Vector3(3.4, 0.18, 5.0), Vector3(0, 0, 0.36), wood_mat)
    _add_vis_box(sh_root, Vector3(1.55, deck_y + 3.25, 1.1), Vector3(3.4, 0.18, 5.0), Vector3(0, 0, -0.36), wood_mat)

    _add_static_box(sh_root, Vector3(-2.6, deck_y + 1.3, -3.1), Vector3(0.2, 2.5, 0.2), Vector3.ZERO, log_mat)
    _add_static_box(sh_root, Vector3(2.6, deck_y + 1.3, -3.1), Vector3(0.2, 2.5, 0.2), Vector3.ZERO, log_mat)

    var lantern := MeshInstance3D.new()
    var lm := BoxMesh.new()
    lm.size = Vector3(0.22, 0.32, 0.22)
    lantern.mesh = lm
    lantern.material_override = _make_glow_mat(Color(1.0, 0.72, 0.22), 3.6)
    lantern.position = Vector3(2.35, deck_y + 2.1, -3.1)
    sh_root.add_child(lantern)

    var sh_light := OmniLight3D.new()
    sh_light.light_color = Color(1.0, 0.68, 0.24)
    sh_light.light_energy = 2.6
    sh_light.omni_range = 14.0
    sh_light.position = Vector3(1.8, deck_y + 2.1, -2.5)
    sh_root.add_child(sh_light)

func _build_old_barn(root: Node3D, wood_tex: Dictionary, concrete_tex: Dictionary, metal_tex: Dictionary) -> void:
    var b_root := Node3D.new()
    b_root.name = "OldBarn"
    var bx := -26.0
    var bz := 26.0
    var by := get_height(bx, bz)
    b_root.position = Vector3(bx, by, bz)
    b_root.rotation.y = 0.55
    root.add_child(b_root)

    var barn_wood := _make_pbr_mat(wood_tex, Color(0.55, 0.22, 0.16), 0.88, 0.0, 2.2)
    var dark_wood := _make_pbr_mat(wood_tex, Color(0.45, 0.35, 0.26), 0.90, 0.0, 2.0)
    var rust_mat := _make_pbr_mat(metal_tex, Color(0.52, 0.34, 0.26), 0.55, 0.75, 1.5)
    var tire_mat := _make_pbr_mat(concrete_tex, Color(0.14, 0.14, 0.15), 0.95, 0.0, 1.0)

    _add_static_box(b_root, Vector3(0, 0.05, 0), Vector3(7.2, 0.2, 8.6), Vector3.ZERO, dark_wood)
    _add_static_box(b_root, Vector3(-3.45, 1.9, 0), Vector3(0.3, 3.6, 8.4), Vector3.ZERO, barn_wood)
    _add_static_box(b_root, Vector3(3.45, 1.9, 0), Vector3(0.3, 3.6, 8.4), Vector3.ZERO, barn_wood)
    _add_static_box(b_root, Vector3(0, 1.9, 4.05), Vector3(6.8, 3.6, 0.3), Vector3.ZERO, barn_wood)
    _add_static_box(b_root, Vector3(-2.35, 1.9, -4.05), Vector3(2.2, 3.6, 0.3), Vector3.ZERO, barn_wood)
    _add_static_box(b_root, Vector3(2.35, 1.9, -4.05), Vector3(2.2, 3.6, 0.3), Vector3.ZERO, barn_wood)
    _add_static_box(b_root, Vector3(0, 3.45, -4.05), Vector3(2.6, 0.7, 0.3), Vector3.ZERO, barn_wood)

    _add_vis_box(b_root, Vector3(-2.0, 4.4, 0), Vector3(4.5, 0.2, 9.0), Vector3(0, 0, 0.42), dark_wood)
    _add_vis_box(b_root, Vector3(2.0, 4.4, 0), Vector3(4.5, 0.2, 9.0), Vector3(0, 0, -0.42), dark_wood)

    _add_static_cyl(b_root, Vector3(5.6, 2.8, 1.5), 1.45, 1.45, 5.6, Vector3.ZERO, rust_mat, 12)
    _add_static_cyl(b_root, Vector3(5.6, 6.2, 1.5), 0.15, 1.55, 1.4, Vector3.ZERO, rust_mat, 12)

    _add_static_box(b_root, Vector3(-5.2, 0.85, -2.5), Vector3(1.2, 0.9, 2.2), Vector3.ZERO, rust_mat)
    _add_static_cyl(b_root, Vector3(-5.95, 0.65, -1.7), 0.65, 0.65, 0.35, Vector3(0, 0, PI * 0.5), tire_mat, 10)
    _add_static_cyl(b_root, Vector3(-4.45, 0.65, -1.7), 0.65, 0.65, 0.35, Vector3(0, 0, PI * 0.5), tire_mat, 10)
    _add_static_cyl(b_root, Vector3(-5.85, 0.42, -3.4), 0.42, 0.42, 0.28, Vector3(0, 0, PI * 0.5), tire_mat, 10)
    _add_static_cyl(b_root, Vector3(-4.55, 0.42, -3.4), 0.42, 0.42, 0.28, Vector3(0, 0, PI * 0.5), tire_mat, 10)

    var barn_light := OmniLight3D.new()
    barn_light.light_color = Color(1.0, 0.62, 0.25)
    barn_light.light_energy = 2.4
    barn_light.omni_range = 14.0
    barn_light.position = Vector3(0, 3.0, -0.5)
    b_root.add_child(barn_light)

func _build_serpent_shrine(root: Node3D, concrete_tex: Dictionary) -> void:
    var s_root := Node3D.new()
    s_root.name = "SerpentShrine"
    var sx := 0.0
    var sz := -37.0
    var sy := get_height(sx, sz)
    s_root.position = Vector3(sx, sy, sz)
    root.add_child(s_root)

    var stone_mat := _make_pbr_mat(concrete_tex, Color(0.28, 0.34, 0.29), 0.92, 0.0, 2.0)
    var rune_mat := _make_glow_mat(Color(0.22, 1.0, 0.48), 3.4)

    _add_static_cyl(s_root, Vector3(0, 0.2, 0), 2.1, 2.4, 0.5, Vector3.ZERO, stone_mat, 8)
    _add_static_box(s_root, Vector3(0, 0.75, 0), Vector3(1.3, 0.7, 0.8), Vector3.ZERO, stone_mat)
    _add_vis_box(s_root, Vector3(0, 1.12, 0), Vector3(0.85, 0.06, 0.45), Vector3.ZERO, rune_mat)

    for i in 7:
        var ang := float(i) * TAU / 7.0
        var r := 5.4
        var mx := cos(ang) * r
        var mz := sin(ang) * r
        var mh := 3.2 + float(i % 3) * 0.65
        var tilt := Vector3(sin(ang) * 0.08, -ang, -cos(ang) * 0.08)
        _add_static_box(s_root, Vector3(mx, mh * 0.45, mz), Vector3(0.85, mh, 0.55), tilt, stone_mat)
        _add_vis_box(s_root, Vector3(mx * 0.93, mh * 0.55, mz * 0.93), Vector3(0.24, 0.8, 0.1), Vector3(0, -ang + PI * 0.5, 0), rune_mat)

    var shrine_light := OmniLight3D.new()
    shrine_light.light_color = Color(0.24, 1.0, 0.52)
    shrine_light.light_energy = 2.8
    shrine_light.omni_range = 15.0
    shrine_light.position = Vector3(0, 2.2, 0)
    s_root.add_child(shrine_light)

func _is_clear_of_structures(x: float, z: float) -> bool:
    var p := Vector2(x, z)
    for loc in LOCATIONS:
        var lp: Vector2 = loc["pos"]
        var rad: float = float(loc["radius"]) + 1.5
        if p.distance_to(lp) < rad:
            return false
    return true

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
    while placed < 50 and attempts < 400:
        attempts += 1
        var ang := rng.randf_range(0.0, TAU)
        var dist := rng.randf_range(12.0, 48.0)
        var tx := cos(ang) * dist
        var tz := sin(ang) * dist
        if not _is_clear_of_structures(tx, tz):
            continue
        var ty := get_height(tx, tz)

        var tree := StaticBody3D.new()
        tree.collision_layer = 1
        tree.collision_mask = 0
        tree.position = Vector3(tx, ty - 0.25, tz)
        tree.rotation.y = rng.randf_range(0.0, TAU)

        var h := rng.randf_range(5.4, 9.0)
        var trunk_r := rng.randf_range(0.28, 0.45)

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

        for c in 4:
            var fol := MeshInstance3D.new()
            var fol_mesh := SphereMesh.new()
            fol_mesh.radial_segments = 7
            fol_mesh.rings = 5
            fol_mesh.radius = rng.randf_range(1.4, 2.4)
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

    var placed := 0
    var attempts := 0
    while placed < 28 and attempts < 250:
        attempts += 1
        var ang := rng.randf_range(0.0, TAU)
        var dist := rng.randf_range(11.0, 47.0)
        var rx := cos(ang) * dist
        var rz := sin(ang) * dist
        if not _is_clear_of_structures(rx, rz):
            continue
        var ry := get_height(rx, rz)

        var body := StaticBody3D.new()
        body.collision_layer = 1
        body.collision_mask = 0
        body.position = Vector3(rx, ry - 0.15, rz)
        body.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0, TAU), rng.randf_range(-0.2, 0.2))

        var rad := rng.randf_range(0.75, 1.85)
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
        placed += 1

func _build_fireflies(root: Node3D) -> void:
    var p := CPUParticles3D.new()
    p.name = "SwampFireflies"
    p.amount = 85
    p.lifetime = 5.5
    p.preprocess = 3.0
    p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
    p.emission_box_extents = Vector3(44.0, 3.2, 44.0)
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
