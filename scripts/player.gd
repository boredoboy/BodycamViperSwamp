extends CharacterBody3D

signal ammo_changed(ammo: int, max_ammo: int, reserve: int)
signal hp_changed(hp: float, max_hp: float)
signal hit_confirmed(is_headshot: bool, is_kill: bool)
signal died
signal pixel_cycle_requested
signal cam_mode_changed(is_bodycam: bool)

const MOVE_SPEED := 5.2
const SPRINT_SPEED := 7.6
const JUMP_VEL := 5.6
const GRAVITY := 18.0

var max_hp := 100.0
var hp := 100.0
var is_dead := false

var max_ammo := 6
var ammo := 6
var reserve_ammo := 36

# Bodycam camera state
var bodycam_mode := true
var mouse_sens := 0.0023
var aim_yaw := 0.0
var aim_pitch := 0.0
var cam_yaw := 0.0
var cam_pitch := 0.0
var cam_roll := 0.0

var bob_time := 0.0
var last_step_idx := 0
var shake_trauma := 0.0

# Weapon animation state
var fire_cooldown := 0.0
var pump_timer := 0.0
var pump_sound_played := false
var shell_ejected := false
var is_reloading := false
var reload_timer := 0.0
var reload_tilt := 0.0
var recoil_pitch := 0.0
var recoil_back := 0.0
var muzzle_flash_timer := 0.0
var flashlight_on := true
var is_aiming := false

# Nodes
var head_yaw_node: Node3D
var camera_pivot: Node3D
var camera: Camera3D
var weapon_lead_pivot: Node3D
var weapon_sway_pivot: Node3D
var pump_node: Node3D
var bolt_node: Node3D
var muzzle_point: Node3D
var ejection_port: Node3D
var muzzle_light: OmniLight3D
var muzzle_mesh: MeshInstance3D
var flashlight: SpotLight3D
var laser_dot: MeshInstance3D
var laser_line: MeshInstance3D
var side_shells: Array[Node3D] = []

# Audio
var sfx_dict: Dictionary
var p_shot: AudioStreamPlayer
var p_pump: AudioStreamPlayer
var p_reload: AudioStreamPlayer
var p_empty: AudioStreamPlayer
var p_step: AudioStreamPlayer
var p_hit: AudioStreamPlayer
var p_hurt: AudioStreamPlayer

func setup(textures: Dictionary, p_sfx: Dictionary) -> void:
    sfx_dict = p_sfx
    collision_layer = 2
    collision_mask = 1

    var col := CollisionShape3D.new()
    var cap := CapsuleShape3D.new()
    cap.radius = 0.42
    cap.height = 1.78
    col.shape = cap
    col.position = Vector3(0, 0.9, 0)
    add_child(col)

    head_yaw_node = Node3D.new()
    head_yaw_node.position = Vector3(0, 1.56, 0)
    add_child(head_yaw_node)

    camera_pivot = Node3D.new()
    head_yaw_node.add_child(camera_pivot)

    camera = Camera3D.new()
    camera.fov = 92.0
    camera.near = 0.05
    camera.far = 120.0
    camera.current = true
    camera_pivot.add_child(camera)

    weapon_lead_pivot = Node3D.new()
    camera_pivot.add_child(weapon_lead_pivot)

    weapon_sway_pivot = Node3D.new()
    weapon_sway_pivot.position = Vector3(0.22, -0.22, -0.34)
    weapon_lead_pivot.add_child(weapon_sway_pivot)

    _build_shotgun_model(textures["gunmetal"], textures["wood"])
    _build_laser_dot()
    _build_audio()

func _build_audio() -> void:
    p_shot = _make_player(sfx_dict["shotgun"], -2.0)
    p_pump = _make_player(sfx_dict["pump"], -3.0)
    p_reload = _make_player(sfx_dict["reload"], -4.0)
    p_empty = _make_player(sfx_dict["empty"], -5.0)
    p_step = _make_player(sfx_dict["footstep"], -11.0)
    p_hit = _make_player(sfx_dict["hit"], -4.0)
    p_hurt = _make_player(sfx_dict["hurt"], -1.5)

func _make_player(stream: AudioStreamWAV, vol_db: float) -> AudioStreamPlayer:
    var ap := AudioStreamPlayer.new()
    ap.stream = stream
    ap.volume_db = vol_db
    add_child(ap)
    return ap

func _build_shotgun_model(metal_tex: Dictionary, wood_tex: Dictionary) -> void:
    var steel_mat := StandardMaterial3D.new()
    steel_mat.albedo_color = Color(0.55, 0.58, 0.62)
    steel_mat.albedo_texture = metal_tex["albedo"]
    steel_mat.normal_enabled = true
    steel_mat.normal_texture = metal_tex["normal"]
    steel_mat.metallic = 0.88
    steel_mat.roughness = 0.28
    steel_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS

    var dark_polymer := StandardMaterial3D.new()
    dark_polymer.albedo_color = Color(0.09, 0.095, 0.105)
    dark_polymer.normal_enabled = true
    dark_polymer.normal_texture = metal_tex["normal"]
    dark_polymer.roughness = 0.68

    var walnut_mat := StandardMaterial3D.new()
    walnut_mat.albedo_color = Color(0.68, 0.52, 0.40)
    walnut_mat.albedo_texture = wood_tex["albedo"]
    walnut_mat.normal_enabled = true
    walnut_mat.normal_texture = wood_tex["normal"]
    walnut_mat.roughness = 0.55
    walnut_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS

    var chrome_mat := StandardMaterial3D.new()
    chrome_mat.albedo_color = Color(0.78, 0.80, 0.84)
    chrome_mat.metallic = 0.95
    chrome_mat.roughness = 0.16

    var glove_mat := StandardMaterial3D.new()
    glove_mat.albedo_color = Color(0.11, 0.12, 0.11)
    glove_mat.roughness = 0.88

    var sleeve_mat := StandardMaterial3D.new()
    sleeve_mat.albedo_color = Color(0.14, 0.17, 0.15)
    sleeve_mat.roughness = 0.92

    var gun := Node3D.new()
    weapon_sway_pivot.add_child(gun)

    _add_box(gun, Vector3(0, 0, 0), Vector3(0.052, 0.072, 0.22), steel_mat)
    _add_box(gun, Vector3(0, 0.042, -0.02), Vector3(0.026, 0.012, 0.17), dark_polymer)
    ejection_port = Node3D.new()
    ejection_port.position = Vector3(0.028, 0.012, -0.02)
    gun.add_child(ejection_port)
    bolt_node = _add_box(gun, Vector3(0.016, 0.012, -0.015), Vector3(0.026, 0.022, 0.075), chrome_mat)

    var barrel := MeshInstance3D.new()
    var b_m := CylinderMesh.new()
    b_m.top_radius = 0.016
    b_m.bottom_radius = 0.017
    b_m.height = 0.54
    b_m.radial_segments = 12
    barrel.mesh = b_m
    barrel.material_override = steel_mat
    barrel.rotation.x = PI * 0.5
    barrel.position = Vector3(0, 0.018, -0.37)
    gun.add_child(barrel)

    var mag_tube := MeshInstance3D.new()
    var mt_m := CylinderMesh.new()
    mt_m.top_radius = 0.014
    mt_m.bottom_radius = 0.014
    mt_m.height = 0.44
    mt_m.radial_segments = 10
    mag_tube.mesh = mt_m
    mag_tube.material_override = steel_mat
    mag_tube.rotation.x = PI * 0.5
    mag_tube.position = Vector3(0, -0.015, -0.32)
    gun.add_child(mag_tube)

    _add_box(gun, Vector3(0, 0.002, -0.49), Vector3(0.036, 0.058, 0.028), dark_polymer)
    var sight_mat := StandardMaterial3D.new()
    sight_mat.albedo_color = Color(0.25, 1.0, 0.35)
    sight_mat.emission_enabled = true
    sight_mat.emission = Color(0.2, 1.0, 0.3)
    sight_mat.emission_energy_multiplier = 3.2
    _add_box(gun, Vector3(0, 0.042, -0.61), Vector3(0.008, 0.012, 0.016), sight_mat)

    var stock := _add_box(gun, Vector3(0, -0.028, 0.21), Vector3(0.044, 0.085, 0.24), walnut_mat)
    stock.rotation.x = 0.14
    var grip := _add_box(gun, Vector3(0, -0.065, 0.11), Vector3(0.038, 0.105, 0.048), walnut_mat)
    grip.rotation.x = -0.35
    _add_box(gun, Vector3(0, -0.052, 0.055), Vector3(0.014, 0.035, 0.055), dark_polymer)

    _add_box(gun, Vector3(-0.031, -0.002, 0.01), Vector3(0.012, 0.042, 0.155), dark_polymer)
    var shell_red := StandardMaterial3D.new()
    shell_red.albedo_color = Color(0.75, 0.12, 0.10)
    shell_red.roughness = 0.42
    var brass_mat := StandardMaterial3D.new()
    brass_mat.albedo_color = Color(0.85, 0.68, 0.28)
    brass_mat.metallic = 0.9
    brass_mat.roughness = 0.25

    for i in 6:
        var sh := Node3D.new()
        sh.position = Vector3(-0.038, 0.0, -0.045 + float(i) * 0.022)
        var sh_body := MeshInstance3D.new()
        var sc := CylinderMesh.new()
        sc.top_radius = 0.008
        sc.bottom_radius = 0.008
        sc.height = 0.042
        sc.radial_segments = 8
        sh_body.mesh = sc
        sh_body.material_override = shell_red
        sh.add_child(sh_body)
        var sh_rim := MeshInstance3D.new()
        var sr := CylinderMesh.new()
        sr.top_radius = 0.009
        sr.bottom_radius = 0.009
        sr.height = 0.014
        sr.radial_segments = 8
        sh_rim.mesh = sr
        sh_rim.material_override = brass_mat
        sh_rim.position = Vector3(0, -0.024, 0)
        sh.add_child(sh_rim)
        gun.add_child(sh)
        side_shells.append(sh)

    pump_node = Node3D.new()
    pump_node.position = Vector3(0, -0.015, -0.26)
    gun.add_child(pump_node)
    for r in 6:
        var rib := MeshInstance3D.new()
        var rm := CylinderMesh.new()
        rm.top_radius = 0.026 if r % 2 == 0 else 0.023
        rm.bottom_radius = 0.026 if r % 2 == 0 else 0.023
        rm.height = 0.022
        rm.radial_segments = 10
        rib.mesh = rm
        rib.material_override = walnut_mat
        rib.rotation.x = PI * 0.5
        rib.position = Vector3(0, 0, -0.055 + float(r) * 0.024)
        pump_node.add_child(rib)

    var l_hand := _add_box(pump_node, Vector3(-0.015, -0.028, 0.01), Vector3(0.068, 0.055, 0.085), glove_mat)
    l_hand.rotation.z = 0.2
    var l_arm := _add_box(pump_node, Vector3(-0.085, -0.095, 0.14), Vector3(0.078, 0.072, 0.28), sleeve_mat)
    l_arm.rotation = Vector3(-0.32, -0.35, 0.2)

    var r_hand := _add_box(gun, Vector3(0.015, -0.068, 0.12), Vector3(0.062, 0.064, 0.082), glove_mat)
    r_hand.rotation.x = -0.35
    var r_arm := _add_box(gun, Vector3(0.075, -0.135, 0.27), Vector3(0.082, 0.075, 0.30), sleeve_mat)
    r_arm.rotation = Vector3(-0.35, 0.22, -0.15)

    var light_body := MeshInstance3D.new()
    var lb_m := CylinderMesh.new()
    lb_m.top_radius = 0.016
    lb_m.bottom_radius = 0.015
    lb_m.height = 0.11
    lb_m.radial_segments = 10
    light_body.mesh = lb_m
    light_body.material_override = dark_polymer
    light_body.rotation.x = PI * 0.5
    light_body.position = Vector3(0.024, -0.016, -0.47)
    gun.add_child(light_body)

    flashlight = SpotLight3D.new()
    flashlight.position = Vector3(0.024, -0.016, -0.53)
    flashlight.light_color = Color(0.95, 0.97, 1.0)
    flashlight.light_energy = 6.2
    flashlight.spot_range = 38.0
    flashlight.spot_angle = 32.0
    flashlight.spot_attenuation = 1.2
    flashlight.spot_angle_attenuation = 1.6
    flashlight.shadow_enabled = true
    gun.add_child(flashlight)

    muzzle_point = Node3D.new()
    muzzle_point.position = Vector3(0, 0.018, -0.65)
    gun.add_child(muzzle_point)

    muzzle_light = OmniLight3D.new()
    muzzle_light.light_color = Color(1.0, 0.68, 0.25)
    muzzle_light.light_energy = 0.0
    muzzle_light.omni_range = 10.0
    muzzle_point.add_child(muzzle_light)

    var mf_mat := StandardMaterial3D.new()
    mf_mat.albedo_color = Color(1.0, 0.85, 0.45)
    mf_mat.emission_enabled = true
    mf_mat.emission = Color(1.0, 0.72, 0.2)
    mf_mat.emission_energy_multiplier = 6.0
    mf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    muzzle_mesh = MeshInstance3D.new()
    var mf_sphere := SphereMesh.new()
    mf_sphere.radius = 0.09
    mf_sphere.height = 0.16
    muzzle_mesh.mesh = mf_sphere
    muzzle_mesh.material_override = mf_mat
    muzzle_mesh.visible = false
    muzzle_point.add_child(muzzle_mesh)

func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    var bm := BoxMesh.new()
    bm.size = size
    mi.mesh = bm
    mi.material_override = mat
    mi.position = pos
    parent.add_child(mi)
    return mi

func _build_laser_dot() -> void:
    var dot_mat := StandardMaterial3D.new()
    dot_mat.albedo_color = Color(1.0, 0.12, 0.12)
    dot_mat.emission_enabled = true
    dot_mat.emission = Color(1.0, 0.08, 0.08)
    dot_mat.emission_energy_multiplier = 5.5
    dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

    laser_dot = MeshInstance3D.new()
    laser_dot.top_level = true
    var dm := SphereMesh.new()
    dm.radius = 0.032
    dm.height = 0.064
    laser_dot.mesh = dm
    laser_dot.material_override = dot_mat
    add_child(laser_dot)

    laser_line = MeshInstance3D.new()
    var lm := CylinderMesh.new()
    lm.top_radius = 0.0022
    lm.bottom_radius = 0.0022
    lm.height = 1.0
    laser_line.mesh = lm
    var beam_mat := StandardMaterial3D.new()
    beam_mat.albedo_color = Color(1.0, 0.08, 0.08, 0.35)
    beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    beam_mat.emission_enabled = true
    beam_mat.emission = Color(1.0, 0.05, 0.05)
    beam_mat.emission_energy_multiplier = 2.0
    beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    laser_line.material_override = beam_mat
    laser_line.top_level = true
    add_child(laser_line)

func _unhandled_input(event: InputEvent) -> void:
    if is_dead or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
        return
    if event is InputEventMouseMotion:
        var rel: Vector2 = event.relative
        var sens := mouse_sens * (0.68 if is_aiming else 1.0)
        aim_yaw -= rel.x * sens
        aim_pitch = clampf(aim_pitch - rel.y * sens, -1.32, 1.32)

func _physics_process(delta: float) -> void:
    if is_dead:
        return

    if Input.is_action_just_pressed("toggle_pixel"):
        pixel_cycle_requested.emit()
    if Input.is_action_just_pressed("toggle_cam_mode"):
        bodycam_mode = not bodycam_mode
        cam_mode_changed.emit(bodycam_mode)
    if Input.is_action_just_pressed("flashlight"):
        flashlight_on = not flashlight_on
        flashlight.visible = flashlight_on
        p_empty.play()

    is_aiming = Input.is_action_pressed("aim")

    var smooth_rate := 10.5 if bodycam_mode else 55.0
    var k := 1.0 - exp(-smooth_rate * delta)
    var prev_yaw := cam_yaw
    cam_yaw = lerp_angle(cam_yaw, aim_yaw, k)
    cam_pitch = lerpf(cam_pitch, aim_pitch, k)

    var in_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
    var yaw_vel := wrapf(cam_yaw - prev_yaw, -PI, PI) / maxf(delta, 0.001)
    var target_roll := clampf(-yaw_vel * 0.022, -0.095, 0.095) - in_vec.x * 0.028
    if not bodycam_mode:
        target_roll = -in_vec.x * 0.015
    cam_roll = lerpf(cam_roll, target_roll, 1.0 - exp(-11.0 * delta))

    var sprinting := Input.is_action_pressed("sprint") and in_vec.y < -0.1 and not is_aiming
    var spd := SPRINT_SPEED if sprinting else MOVE_SPEED
    if is_aiming:
        spd *= 0.72

    var cam_basis := Basis(Vector3.UP, cam_yaw)
    var move_dir := (cam_basis * Vector3(in_vec.x, 0.0, in_vec.y))
    move_dir.y = 0.0
    if move_dir.length_squared() > 0.001:
        move_dir = move_dir.normalized()

    var accel := 12.0 if is_on_floor() else 4.5
    velocity.x = lerpf(velocity.x, move_dir.x * spd, clampf(accel * delta, 0.0, 1.0))
    velocity.z = lerpf(velocity.z, move_dir.z * spd, clampf(accel * delta, 0.0, 1.0))

    if not is_on_floor():
        velocity.y -= GRAVITY * delta
    elif Input.is_action_just_pressed("jump"):
        velocity.y = JUMP_VEL

    move_and_slide()

    var horiz_speed := Vector2(velocity.x, velocity.z).length()
    var bob_amp := 0.0
    if is_on_floor() and horiz_speed > 0.45:
        bob_time += delta * horiz_speed * 1.95
        bob_amp = clampf(horiz_speed / SPRINT_SPEED, 0.25, 1.0) * (0.048 if bodycam_mode else 0.022)
        var step_idx := int(floorf(bob_time / PI))
        if step_idx != last_step_idx:
            last_step_idx = step_idx
            p_step.pitch_scale = randf_range(0.86, 1.15)
            p_step.play()
    else:
        bob_time += delta * 1.6
        bob_amp = 0.004

    var bob_x := cos(bob_time) * bob_amp * 0.85
    var bob_y := sin(bob_time * 2.0) * bob_amp
    var step_jolt := cos(bob_time * 2.0) * bob_amp * 0.35

    shake_trauma = maxf(0.0, shake_trauma - delta * 2.8)
    var shake_val := shake_trauma * shake_trauma
    var sx := randf_range(-1.0, 1.0) * shake_val * 0.055
    var sy := randf_range(-1.0, 1.0) * shake_val * 0.055

    head_yaw_node.rotation.y = cam_yaw
    camera_pivot.position = Vector3(bob_x + sx, bob_y + sy, 0.0)
    camera_pivot.rotation.x = cam_pitch + recoil_pitch * 0.38 + step_jolt
    camera_pivot.rotation.z = cam_roll + bob_x * 0.45

    var yaw_lead := clampf(wrapf(aim_yaw - cam_yaw, -PI, PI) * 0.92, -0.28, 0.28)
    var pitch_lead := clampf((aim_pitch - cam_pitch) * 0.92, -0.22, 0.22)
    weapon_lead_pivot.rotation = Vector3(pitch_lead, yaw_lead, -yaw_lead * 0.45)

    camera.fov = lerpf(camera.fov, 76.0 if is_aiming else 92.0, clampf(delta * 10.0, 0.0, 1.0))

    fire_cooldown = maxf(0.0, fire_cooldown - delta)
    if Input.is_action_just_pressed("reload") and not is_reloading and ammo < max_ammo and reserve_ammo > 0 and pump_timer <= 0.0:
        is_reloading = true
        reload_timer = 0.38

    if is_reloading:
        reload_timer -= delta
        reload_tilt = lerpf(reload_tilt, 0.55, clampf(delta * 12.0, 0.0, 1.0))
        if reload_timer <= 0.0:
            if ammo < max_ammo and reserve_ammo > 0:
                ammo += 1
                reserve_ammo -= 1
                p_reload.pitch_scale = randf_range(0.95, 1.08)
                p_reload.play()
                ammo_changed.emit(ammo, max_ammo, reserve_ammo)
                if ammo >= max_ammo or reserve_ammo <= 0:
                    is_reloading = false
                else:
                    reload_timer = 0.38
            else:
                is_reloading = false
    else:
        reload_tilt = lerpf(reload_tilt, 0.0, clampf(delta * 12.0, 0.0, 1.0))

    if Input.is_action_just_pressed("fire") and fire_cooldown <= 0.0:
        if ammo > 0:
            is_reloading = false
            _fire_shotgun()
        else:
            fire_cooldown = 0.28
            p_empty.play()
            if reserve_ammo > 0:
                is_reloading = true
                reload_timer = 0.32

    if pump_timer > 0.0:
        pump_timer -= delta
        var elapsed := 0.44 - pump_timer
        if elapsed >= 0.12 and not pump_sound_played:
            pump_sound_played = true
            p_pump.play()
        if elapsed >= 0.20 and not shell_ejected:
            shell_ejected = true
            _eject_shell()
        var slide := 0.0
        if elapsed > 0.12 and elapsed < 0.38:
            slide = sin(((elapsed - 0.12) / 0.26) * PI)
        pump_node.position.z = -0.26 + slide * 0.105
        bolt_node.position.z = -0.015 + slide * 0.075
    else:
        pump_node.position.z = lerpf(pump_node.position.z, -0.26, clampf(delta * 16.0, 0.0, 1.0))
        bolt_node.position.z = lerpf(bolt_node.position.z, -0.015, clampf(delta * 16.0, 0.0, 1.0))

    recoil_pitch = lerpf(recoil_pitch, 0.0, clampf(delta * 11.0, 0.0, 1.0))
    recoil_back = lerpf(recoil_back, 0.0, clampf(delta * 14.0, 0.0, 1.0))
    if muzzle_flash_timer > 0.0:
        muzzle_flash_timer -= delta
        muzzle_light.light_energy = 7.5 * (muzzle_flash_timer / 0.07)
        muzzle_mesh.visible = true
        muzzle_mesh.scale = Vector3.ONE * randf_range(0.85, 1.35)
    else:
        muzzle_light.light_energy = 0.0
        muzzle_mesh.visible = false

    var rest_pos := Vector3(0.06, -0.175, -0.30) if is_aiming else Vector3(0.21, -0.22, -0.35)
    var target_gun_pos := rest_pos + Vector3(bob_x * 0.45, bob_y * 0.45, recoil_back)
    weapon_sway_pivot.position = weapon_sway_pivot.position.lerp(target_gun_pos, clampf(delta * 14.0, 0.0, 1.0))
    weapon_sway_pivot.rotation = Vector3(recoil_pitch, 0.0, reload_tilt)

    for i in side_shells.size():
        side_shells[i].visible = i < mini(reserve_ammo, 6)

    _update_laser()

func _update_laser() -> void:
    var space := get_world_3d().direct_space_state
    var forward := -muzzle_point.global_transform.basis.z.normalized()
    var origin := muzzle_point.global_position
    var end_pos := origin + forward * 45.0

    var query := PhysicsRayQueryParameters3D.create(origin, end_pos, 1 | 4, [get_rid()])
    var hit := space.intersect_ray(query)
    if not hit.is_empty():
        end_pos = hit["position"]
        laser_dot.visible = true
        laser_dot.global_position = end_pos - forward * 0.03
    else:
        laser_dot.visible = false

    var dist := origin.distance_to(end_pos)
    if dist > 0.2:
        laser_line.visible = true
        laser_line.global_position = (origin + end_pos) * 0.5
        laser_line.scale = Vector3.ONE
        if absf((end_pos - origin).normalized().dot(Vector3.UP)) < 0.995:
            laser_line.look_at(end_pos, Vector3.UP)
            laser_line.rotate_object_local(Vector3.RIGHT, PI * 0.5)
        laser_line.scale = Vector3(1.0, dist, 1.0)
    else:
        laser_line.visible = false

func _fire_shotgun() -> void:
    ammo -= 1
    ammo_changed.emit(ammo, max_ammo, reserve_ammo)

    fire_cooldown = 0.68
    pump_timer = 0.44
    pump_sound_played = false
    shell_ejected = false

    muzzle_flash_timer = 0.07
    recoil_pitch = 0.24
    recoil_back = 0.11
    shake_trauma = minf(1.0, shake_trauma + 0.65)
    aim_pitch = clampf(aim_pitch + 0.035, -1.32, 1.32)

    p_shot.pitch_scale = randf_range(0.94, 1.06)
    p_shot.play()
    _spawn_muzzle_smoke()

    var space := get_world_3d().direct_space_state
    var forward := -muzzle_point.global_transform.basis.z.normalized()
    var right := muzzle_point.global_transform.basis.x.normalized()
    var up := muzzle_point.global_transform.basis.y.normalized()
    var ray_start := muzzle_point.global_position - forward * 0.45
    var spread := deg_to_rad(2.2 if is_aiming else 3.8)

    var snake_dmg: Dictionary = {}
    var snake_head: Dictionary = {}
    var snake_dir: Dictionary = {}

    for p in 9:
        var ang := randf_range(0.0, TAU)
        var rad := sqrt(randf()) * spread
        var dir := (forward + right * (cos(ang) * rad) + up * (sin(ang) * rad)).normalized()
        var query := PhysicsRayQueryParameters3D.create(ray_start, ray_start + dir * 48.0, 1 | 4, [get_rid()])
        var hit := space.intersect_ray(query)
        if hit.is_empty():
            continue
        var collider: Object = hit["collider"]
        var hit_pos: Vector3 = hit["position"]
        if collider != null and collider.has_method("take_damage"):
            var is_hs: bool = collider.is_headshot(hit_pos)
            var dmg := 34.0 if is_hs else 17.0
            var id := collider.get_instance_id()
            snake_dmg[id] = float(snake_dmg.get(id, 0.0)) + dmg
            snake_head[id] = bool(snake_head.get(id, false)) or is_hs
            snake_dir[id] = dir
            _spawn_hit_particles(hit_pos, Color(0.55, 0.08, 0.06))
        else:
            _spawn_hit_particles(hit_pos, Color(0.85, 0.78, 0.55))

    var any_hit := false
    var any_hs := false
    var any_kill := false
    for id in snake_dmg:
        var obj: Object = instance_from_id(id)
        if obj != null and obj.has_method("take_damage"):
            any_hit = true
            var hs: bool = snake_head[id]
            any_hs = any_hs or hs
            if obj.take_damage(snake_dmg[id], snake_dir[id], hs):
                any_kill = true

    if any_hit:
        p_hit.pitch_scale = randf_range(0.92, 1.12)
        p_hit.play()
        hit_confirmed.emit(any_hs, any_kill)

func _spawn_muzzle_smoke() -> void:
    var p := CPUParticles3D.new()
    p.one_shot = true
    p.explosiveness = 0.95
    p.amount = 10
    p.lifetime = 0.35
    p.initial_velocity_min = 2.0
    p.initial_velocity_max = 5.0
    p.direction = -muzzle_point.global_transform.basis.z
    p.spread = 28.0
    p.gravity = Vector3(0, 0.8, 0)
    p.scale_amount_min = 0.03
    p.scale_amount_max = 0.08
    var m := BoxMesh.new()
    m.size = Vector3.ONE
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.75, 0.75, 0.75, 0.65)
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    m.material = mat
    p.mesh = m
    p.global_position = muzzle_point.global_position
    _attach_lifetime_cleaner(p, 0.5)
    get_tree().current_scene.get_node("ViewportContainer/SubViewport/WorldRoot").add_child(p)
    p.emitting = true

func _spawn_hit_particles(pos: Vector3, col: Color) -> void:
    var p := CPUParticles3D.new()
    p.one_shot = true
    p.explosiveness = 1.0
    p.amount = 6
    p.lifetime = 0.30
    p.initial_velocity_min = 1.8
    p.initial_velocity_max = 4.2
    p.spread = 180.0
    p.gravity = Vector3(0, -9.0, 0)
    p.scale_amount_min = 0.035
    p.scale_amount_max = 0.06
    var m := BoxMesh.new()
    m.size = Vector3.ONE
    var mat := StandardMaterial3D.new()
    mat.albedo_color = col
    mat.emission_enabled = true
    mat.emission = col * 0.6
    m.material = mat
    p.mesh = m
    p.global_position = pos
    _attach_lifetime_cleaner(p, 0.45)
    get_tree().current_scene.get_node("ViewportContainer/SubViewport/WorldRoot").add_child(p)
    p.emitting = true

func _eject_shell() -> void:
    var shell := RigidBody3D.new()
    shell.collision_layer = 0
    shell.collision_mask = 1
    var mesh := MeshInstance3D.new()
    var cm := CylinderMesh.new()
    cm.top_radius = 0.011
    cm.bottom_radius = 0.011
    cm.height = 0.055
    cm.radial_segments = 6
    mesh.mesh = cm
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.82, 0.14, 0.12)
    mat.roughness = 0.4
    mesh.material_override = mat
    shell.add_child(mesh)

    var cs := CollisionShape3D.new()
    var bs := BoxShape3D.new()
    bs.size = Vector3(0.02, 0.05, 0.02)
    cs.shape = bs
    shell.add_child(cs)

    shell.global_transform = ejection_port.global_transform
    var eject_dir := (ejection_port.global_transform.basis.x * 2.2 + ejection_port.global_transform.basis.y * 1.4 + ejection_port.global_transform.basis.z * 0.6)
    shell.linear_velocity = eject_dir
    shell.angular_velocity = Vector3(randf_range(-14, 14), randf_range(-14, 14), randf_range(-14, 14))
    _attach_lifetime_cleaner(shell, 2.2)
    get_tree().current_scene.get_node("ViewportContainer/SubViewport/WorldRoot").add_child(shell)

func _attach_lifetime_cleaner(node: Node, sec: float) -> void:
    var t := Timer.new()
    t.one_shot = true
    t.autostart = true
    t.wait_time = sec
    t.timeout.connect(node.queue_free)
    node.add_child(t)

func take_bite(damage: float) -> void:
    if is_dead:
        return
    hp = maxf(0.0, hp - damage)
    shake_trauma = minf(1.0, shake_trauma + 0.78)
    p_hurt.play()
    hp_changed.emit(hp, max_hp)
    if hp <= 0.0:
        is_dead = true
        died.emit()

func add_ammo(amount: int) -> void:
    reserve_ammo += amount
    ammo_changed.emit(ammo, max_ammo, reserve_ammo)

func heal(amount: float) -> void:
    hp = minf(max_hp, hp + amount)
    hp_changed.emit(hp, max_hp)
