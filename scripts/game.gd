extends Control

const Textures := preload("res://scripts/textures.gd")
const Sfx := preload("res://scripts/sfx.gd")
const WorldBuilder := preload("res://scripts/world_builder.gd")
const PlayerScript := preload("res://scripts/player.gd")
const SnakeScript := preload("res://scripts/snake.gd")

const PIXEL_LEVELS: Array[int] = [4, 3, 2, 1]
var pixel_idx := 0

var textures: Dictionary
var sfx: Dictionary
var world_builder: WorldBuilder

var viewport_container: SubViewportContainer
var sub_viewport: SubViewport
var world_root: Node3D
var player: CharacterBody3D

var post_fx_rect: ColorRect
var post_fx_mat: ShaderMaterial

var beacon_light: OmniLight3D
var fire_light: OmniLight3D
var tower_strobe: OmniLight3D
var chopper_strobe: OmniLight3D
var ambience_player: AudioStreamPlayer
var pickup_player: AudioStreamPlayer

# Game state
var game_started := false
var is_paused := false
var wave := 1
var kills := 0
var score := 0
var snakes_to_spawn := 0
var spawn_timer := 0.0
var between_waves := false
var wave_cooldown := 0.0
var damage_flash := 0.0
var hitmarker_timer := 0.0
var hitmarker_col := Color.WHITE
var feed_timer := 0.0
var uptime_sec := 0.0
var last_location := "RANGER OUTPOST"
var pickups: Array[Dictionary] = []

# HUD Nodes
var hud_layer: CanvasLayer
var lbl_rec: Label
var lbl_loc: Label
var lbl_hp: Label
var bar_hp: ColorRect
var lbl_ammo: Label
var lbl_wave: Label
var lbl_mode: Label
var lbl_feed: Label
var crosshair_dot: ColorRect
var hitmarker_lbl: Label
var center_overlay: ColorRect
var lbl_title: Label
var lbl_sub: Label
var btn_action: Button

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    _setup_input_map()

    textures = Textures.build_all()
    sfx = Sfx.build_all()
    world_builder = WorldBuilder.new()

    _build_pixel_viewport()
    _build_post_shader()
    _build_hud()
    _init_world()

    ambience_player = AudioStreamPlayer.new()
    ambience_player.stream = sfx["ambience"]
    ambience_player.volume_db = -10.0
    add_child(ambience_player)
    ambience_player.play()

    pickup_player = AudioStreamPlayer.new()
    pickup_player.stream = sfx["pickup"]
    pickup_player.volume_db = -3.0
    add_child(pickup_player)

func _setup_input_map() -> void:
    _bind_key("move_forward", KEY_W)
    _bind_key("move_back", KEY_S)
    _bind_key("move_left", KEY_A)
    _bind_key("move_right", KEY_D)
    _bind_key("sprint", KEY_SHIFT)
    _bind_key("jump", KEY_SPACE)
    _bind_key("reload", KEY_R)
    _bind_key("flashlight", KEY_F)
    _bind_key("toggle_pixel", KEY_P)
    _bind_key("toggle_cam_mode", KEY_C)
    _bind_mouse("fire", MOUSE_BUTTON_LEFT)
    _bind_mouse("aim", MOUSE_BUTTON_RIGHT)

func _bind_key(action_name: String, keycode: Key) -> void:
    if not InputMap.has_action(action_name):
        InputMap.add_action(action_name)
    var ev := InputEventKey.new()
    ev.physical_keycode = keycode
    InputMap.action_add_event(action_name, ev)

func _bind_mouse(action_name: String, btn: MouseButton) -> void:
    if not InputMap.has_action(action_name):
        InputMap.add_action(action_name)
    var ev := InputEventMouseButton.new()
    ev.button_index = btn
    InputMap.action_add_event(action_name, ev)

func _build_pixel_viewport() -> void:
    viewport_container = SubViewportContainer.new()
    viewport_container.name = "ViewportContainer"
    viewport_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    viewport_container.stretch = true
    viewport_container.stretch_shrink = PIXEL_LEVELS[pixel_idx]
    viewport_container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(viewport_container)

    sub_viewport = SubViewport.new()
    sub_viewport.name = "SubViewport"
    sub_viewport.process_mode = Node.PROCESS_MODE_PAUSABLE
    sub_viewport.handle_input_locally = false
    sub_viewport.positional_shadow_atlas_size = 1024
    sub_viewport.audio_listener_enable_3d = true
    viewport_container.add_child(sub_viewport)

    world_root = Node3D.new()
    world_root.name = "WorldRoot"
    sub_viewport.add_child(world_root)

func _build_post_shader() -> void:
    var shader := Shader.new()
    shader.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float pixel_scale = 4.0;
uniform float damage_pulse = 0.0;
uniform float time_sec = 0.0;

float bayer4(vec2 pos) {
    int x = int(mod(pos.x, 4.0));
    int y = int(mod(pos.y, 4.0));
    int idx = x + y * 4;
    if (idx == 0) return 0.0 / 16.0;
    if (idx == 1) return 8.0 / 16.0;
    if (idx == 2) return 2.0 / 16.0;
    if (idx == 3) return 10.0 / 16.0;
    if (idx == 4) return 12.0 / 16.0;
    if (idx == 5) return 4.0 / 16.0;
    if (idx == 6) return 14.0 / 16.0;
    if (idx == 7) return 6.0 / 16.0;
    if (idx == 8) return 3.0 / 16.0;
    if (idx == 9) return 11.0 / 16.0;
    if (idx == 10) return 1.0 / 16.0;
    if (idx == 11) return 9.0 / 16.0;
    if (idx == 12) return 15.0 / 16.0;
    if (idx == 13) return 7.0 / 16.0;
    if (idx == 14) return 13.0 / 16.0;
    return 5.0 / 16.0;
}

void fragment() {
    vec2 uv = SCREEN_UV - 0.5;
    float r2 = dot(uv, uv);
    vec2 d_uv = uv * (1.0 + 0.14 * r2) + 0.5;

    if (d_uv.x < 0.0 || d_uv.x > 1.0 || d_uv.y < 0.0 || d_uv.y > 1.0) {
        COLOR = vec4(0.01, 0.01, 0.015, 1.0);
    } else {
        float ca = r2 * 0.0055;
        float r = texture(screen_tex, d_uv + vec2(ca, 0.0)).r;
        float g = texture(screen_tex, d_uv).g;
        float b = texture(screen_tex, d_uv - vec2(ca, 0.0)).b;
        vec3 col = vec3(r, g, b);

        vec2 px = floor(FRAGCOORD.xy / max(pixel_scale, 1.0));
        float dither = (bayer4(px) - 0.5) * 0.045;
        col = floor((col + dither) * 28.0 + 0.5) / 28.0;

        float grain = fract(sin(dot(px, vec2(12.9898, 78.233)) + time_sec * 17.0) * 43758.5453);
        col += (grain - 0.5) * 0.025;

        float vig = smoothstep(0.74, 0.24, length(uv));
        col *= mix(0.32, 1.0, vig);

        col = mix(col, vec3(0.75, 0.04, 0.04), damage_pulse * (0.45 + 0.45 * (1.0 - vig)));
        COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
}
"""
    post_fx_mat = ShaderMaterial.new()
    post_fx_mat.shader = shader
    post_fx_mat.set_shader_parameter("pixel_scale", float(PIXEL_LEVELS[pixel_idx]))

    post_fx_rect = ColorRect.new()
    post_fx_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    post_fx_rect.material = post_fx_mat
    post_fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(post_fx_rect)

func _build_hud() -> void:
    hud_layer = CanvasLayer.new()
    hud_layer.layer = 5
    add_child(hud_layer)

    var mono := SystemFont.new()
    mono.font_names = PackedStringArray(["Consolas", "Courier New", "monospace"])

    lbl_rec = Label.new()
    lbl_rec.position = Vector2(24, 18)
    lbl_rec.mouse_filter = Control.MOUSE_FILTER_IGNORE
    lbl_rec.add_theme_font_override("font", mono)
    lbl_rec.add_theme_font_size_override("font_size", 18)
    lbl_rec.add_theme_color_override("font_color", Color(0.95, 0.96, 0.94))
    lbl_rec.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
    lbl_rec.add_theme_constant_override("shadow_offset_x", 2)
    lbl_rec.add_theme_constant_override("shadow_offset_y", 2)
    hud_layer.add_child(lbl_rec)

    lbl_loc = Label.new()
    lbl_loc.position = Vector2(24, 44)
    lbl_loc.mouse_filter = Control.MOUSE_FILTER_IGNORE
    lbl_loc.add_theme_font_override("font", mono)
    lbl_loc.add_theme_font_size_override("font_size", 15)
    lbl_loc.add_theme_color_override("font_color", Color(0.65, 0.88, 0.72))
    lbl_loc.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
    lbl_loc.add_theme_constant_override("shadow_offset_x", 2)
    lbl_loc.add_theme_constant_override("shadow_offset_y", 2)
    hud_layer.add_child(lbl_loc)

    lbl_wave = Label.new()
    lbl_wave.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    lbl_wave.position = Vector2(-340, 18)
    lbl_wave.size = Vector2(316, 60)
    lbl_wave.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    lbl_wave.mouse_filter = Control.MOUSE_FILTER_IGNORE
    lbl_wave.add_theme_font_override("font", mono)
    lbl_wave.add_theme_font_size_override("font_size", 18)
    lbl_wave.add_theme_color_override("font_color", Color(0.85, 0.96, 0.78))
    lbl_wave.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
    lbl_wave.add_theme_constant_override("shadow_offset_x", 2)
    lbl_wave.add_theme_constant_override("shadow_offset_y", 2)
    hud_layer.add_child(lbl_wave)

    var hp_bg := ColorRect.new()
    hp_bg.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
    hp_bg.position = Vector2(24, -46)
    hp_bg.size = Vector2(220, 16)
    hp_bg.color = Color(0.08, 0.08, 0.08, 0.8)
    hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_layer.add_child(hp_bg)

    bar_hp = ColorRect.new()
    bar_hp.position = Vector2(2, 2)
    bar_hp.size = Vector2(216, 12)
    bar_hp.color = Color(0.28, 0.90, 0.45)
    bar_hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hp_bg.add_child(bar_hp)

    lbl_hp = Label.new()
    lbl_hp.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
    lbl_hp.position = Vector2(24, -74)
    lbl_hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
    lbl_hp.add_theme_font_override("font", mono)
    lbl_hp.add_theme_font_size_override("font_size", 18)
    lbl_hp.add_theme_color_override("font_color", Color(0.92, 0.96, 0.92))
    hud_layer.add_child(lbl_hp)

    lbl_ammo = Label.new()
    lbl_ammo.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
    lbl_ammo.position = Vector2(-290, -82)
    lbl_ammo.size = Vector2(266, 36)
    lbl_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    lbl_ammo.mouse_filter = Control.MOUSE_FILTER_IGNORE
    lbl_ammo.add_theme_font_override("font", mono)
    lbl_ammo.add_theme_font_size_override("font_size", 26)
    lbl_ammo.add_theme_color_override("font_color", Color(1.0, 0.84, 0.38))
    hud_layer.add_child(lbl_ammo)

    lbl_mode = Label.new()
    lbl_mode.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
    lbl_mode.position = Vector2(-460, -44)
    lbl_mode.size = Vector2(436, 28)
    lbl_mode.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    lbl_mode.mouse_filter = Control.MOUSE_FILTER_IGNORE
    lbl_mode.add_theme_font_override("font", mono)
    lbl_mode.add_theme_font_size_override("font_size", 14)
    lbl_mode.add_theme_color_override("font_color", Color(0.75, 0.80, 0.78, 0.85))
    hud_layer.add_child(lbl_mode)

    lbl_feed = Label.new()
    lbl_feed.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
    lbl_feed.position = Vector2(-240, 82)
    lbl_feed.size = Vector2(480, 32)
    lbl_feed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    lbl_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
    lbl_feed.add_theme_font_override("font", mono)
    lbl_feed.add_theme_font_size_override("font_size", 18)
    lbl_feed.add_theme_color_override("font_color", Color(1.0, 0.75, 0.25))
    hud_layer.add_child(lbl_feed)

    crosshair_dot = ColorRect.new()
    crosshair_dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    crosshair_dot.position = Vector2(-2, -2)
    crosshair_dot.size = Vector2(4, 4)
    crosshair_dot.color = Color(1, 1, 1, 0.35)
    crosshair_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hud_layer.add_child(crosshair_dot)

    hitmarker_lbl = Label.new()
    hitmarker_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    hitmarker_lbl.position = Vector2(-20, -20)
    hitmarker_lbl.size = Vector2(40, 40)
    hitmarker_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    hitmarker_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    hitmarker_lbl.text = "✕"
    hitmarker_lbl.visible = false
    hitmarker_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
    hitmarker_lbl.add_theme_font_size_override("font_size", 24)
    hud_layer.add_child(hitmarker_lbl)

    center_overlay = ColorRect.new()
    center_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    center_overlay.color = Color(0.02, 0.03, 0.04, 0.72)
    hud_layer.add_child(center_overlay)

    var vbox := VBoxContainer.new()
    vbox.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    vbox.position = Vector2(-310, -155)
    vbox.size = Vector2(620, 310)
    vbox.alignment = BoxContainer.ALIGNMENT_CENTER
    vbox.add_theme_constant_override("separation", 14)
    center_overlay.add_child(vbox)

    lbl_title = Label.new()
    lbl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    lbl_title.add_theme_font_override("font", mono)
    lbl_title.add_theme_font_size_override("font_size", 30)
    lbl_title.add_theme_color_override("font_color", Color(0.95, 0.97, 0.90))
    lbl_title.text = "BODYCAM // VIPER SWAMP"
    vbox.add_child(lbl_title)

    lbl_sub = Label.new()
    lbl_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    lbl_sub.add_theme_font_override("font", mono)
    lbl_sub.add_theme_font_size_override("font_size", 15)
    lbl_sub.add_theme_color_override("font_color", Color(0.75, 0.84, 0.78))
    lbl_sub.text = "WASD — Ходьба  |  SHIFT — Бег  |  ЛКМ — Выстрел  |  ПКМ — Прицел\nR — Перезарядка  |  F — Фонарик  |  P — Пиксели  |  C — Камера\nИсследуйте локации: Вышка (NE), Вертолёт (NW), Хижина (SE), Амбар (SW), Алтарь (N)"
    vbox.add_child(lbl_sub)

    btn_action = Button.new()
    btn_action.text = "[ НАЧАТЬ ПАТРУЛЬ ]"
    btn_action.custom_minimum_size = Vector2(260, 48)
    btn_action.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    btn_action.add_theme_font_override("font", mono)
    btn_action.add_theme_font_size_override("font_size", 18)
    btn_action.pressed.connect(_on_overlay_button)
    vbox.add_child(btn_action)

func _init_world() -> void:
    for child in world_root.get_children():
        world_root.remove_child(child)
        child.queue_free()
    pickups.clear()

    var refs := world_builder.build_world(world_root, textures)
    beacon_light = refs["beacon_light"]
    fire_light = refs["fire_light"]
    tower_strobe = refs["tower_strobe"]
    chopper_strobe = refs["chopper_strobe"]

    player = PlayerScript.new()
    player.name = "Player"
    player.setup(textures, sfx)
    player.position = Vector3(0.0, world_builder.get_height(0.0, 0.0) + 0.1, 0.0)
    player.ammo_changed.connect(_on_ammo_changed)
    player.hp_changed.connect(_on_hp_changed)
    player.hit_confirmed.connect(_on_hit_confirmed)
    player.died.connect(_on_player_died)
    player.pixel_cycle_requested.connect(_cycle_pixels)
    player.cam_mode_changed.connect(_on_cam_mode_changed)
    world_root.add_child(player)

    _spawn_pickups()

    wave = 1
    kills = 0
    score = 0
    between_waves = false
    last_location = "RANGER OUTPOST"
    _start_wave(1)
    _on_ammo_changed(player.ammo, player.max_ammo, player.reserve_ammo)
    _on_hp_changed(player.hp, player.max_hp)
    _update_mode_label()

func _spawn_pickups() -> void:
    var spots := world_builder.get_pickup_spots()
    for sp in spots:
        var pt: Vector2 = sp["pos"]
        var kind: String = sp["kind"]
        var node := Node3D.new()
        var py := world_builder.get_height(pt.x, pt.y) + 0.45
        if kind == "ammo" and pt.distance_to(Vector2(26.0, 26.0)) < 3.0:
            py = 1.35 # On Swamp Shack porch floor
        node.position = Vector3(pt.x, py, pt.y)

        var mi := MeshInstance3D.new()
        var bm := BoxMesh.new()
        bm.size = Vector3(0.42, 0.28, 0.30)
        mi.mesh = bm
        var mat := StandardMaterial3D.new()
        var col := Color(0.95, 0.65, 0.15) if kind == "ammo" else Color(0.20, 0.95, 0.45)
        mat.albedo_color = col
        mat.emission_enabled = true
        mat.emission = col
        mat.emission_energy_multiplier = 1.6
        mi.material_override = mat
        node.add_child(mi)

        var light := OmniLight3D.new()
        light.light_color = col
        light.light_energy = 1.4
        light.omni_range = 4.5
        node.add_child(light)

        world_root.add_child(node)
        pickups.append({
            "node": node,
            "kind": kind,
            "active": true,
            "respawn": 0.0,
            "base_y": py,
        })

func _start_wave(w: int) -> void:
    wave = w
    snakes_to_spawn = 4 + w * 3
    spawn_timer = 0.6
    between_waves = false
    _show_feed("ВОЛНА %d — ПРИГОТОВЬТЕСЬ (%d ЗМЕЙ)" % [wave, snakes_to_spawn])

func _spawn_one_snake() -> void:
    var sx := 0.0
    var sz := 0.0
    for _try in 8:
        var ang := randf_range(0.0, TAU)
        var dist := randf_range(18.0, 32.0)
        sx = clampf(player.global_position.x + cos(ang) * dist, -46.0, 46.0)
        sz = clampf(player.global_position.z + sin(ang) * dist, -46.0, 46.0)
        if world_builder.is_spawn_clear(sx, sz):
            break
    var sy := world_builder.get_height(sx, sz)

    var species := SnakeScript.Species.VIPER
    var r := randf()
    if wave >= 3 and r > 0.82:
        species = SnakeScript.Species.COBRA
    elif wave >= 2 and r > 0.50:
        species = SnakeScript.Species.RATTLER

    var tex_key := "viper" if species == SnakeScript.Species.VIPER else ("rattler" if species == SnakeScript.Species.RATTLER else "cobra")
    var snake := SnakeScript.new()
    snake.setup(species, player, Callable(world_builder, "get_height"), textures[tex_key], sfx["hiss"], 1.0 + float(wave - 1) * 0.12)
    snake.position = Vector3(sx, sy, sz)
    snake.died.connect(_on_snake_died)
    snake.attacked_player.connect(_on_snake_attack)
    world_root.add_child(snake)

func _on_snake_died(_snake: Node3D, species_name: String, was_headshot: bool) -> void:
    kills += 1
    var pts := 100
    if species_name == "RATTLER":
        pts = 150
    elif species_name == "COBRA":
        pts = 350
    if was_headshot:
        pts *= 2
        _show_feed("ХЕДШОТ! %s (+%d)" % [species_name, pts])
    score += pts

func _on_snake_attack(dmg: float) -> void:
    damage_flash = 1.0
    player.take_bite(dmg)

func _on_hit_confirmed(is_headshot: bool, is_kill: bool) -> void:
    hitmarker_timer = 0.18
    hitmarker_col = Color(1.0, 0.2, 0.15) if is_kill else (Color(1.0, 0.85, 0.2) if is_headshot else Color.WHITE)

func _on_ammo_changed(cur: int, max_a: int, res: int) -> void:
    lbl_ammo.text = "12G  %d / %d  [%d]" % [cur, max_a, res]

func _on_hp_changed(cur: float, max_h: float) -> void:
    var ratio := clampf(cur / max_h, 0.0, 1.0)
    bar_hp.size.x = 216.0 * ratio
    bar_hp.color = Color(0.28, 0.90, 0.45) if ratio > 0.45 else (Color(0.95, 0.65, 0.15) if ratio > 0.22 else Color(0.95, 0.18, 0.15))
    lbl_hp.text = "БИОМЕТРИЯ: %d%%" % int(ceilf(cur))

func _on_player_died() -> void:
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    get_tree().paused = true
    lbl_title.text = "СИГНАЛ ПОТЕРЯН // KIA"
    lbl_sub.text = "Пройдено волн: %d  |  Убито змей: %d  |  Счёт: %d" % [wave, kills, score]
    btn_action.text = "[ НОВЫЙ ВЫЛЕТ ]"
    center_overlay.visible = true
    center_overlay.mouse_filter = Control.MOUSE_FILTER_STOP

func _cycle_pixels() -> void:
    pixel_idx = (pixel_idx + 1) % PIXEL_LEVELS.size()
    var sc: int = PIXEL_LEVELS[pixel_idx]
    viewport_container.stretch_shrink = sc
    post_fx_mat.set_shader_parameter("pixel_scale", float(sc))
    _update_mode_label()
    _show_feed("ПИКСЕЛИЗАЦИЯ: %dX" % sc)

func _on_cam_mode_changed(_is_bodycam: bool) -> void:
    _update_mode_label()

func _update_mode_label() -> void:
    var cam_txt: String = "BODYCAM" if player.bodycam_mode else "CLASSIC"
    var sc: int = PIXEL_LEVELS[pixel_idx]
    lbl_mode.text = "КАМЕРА[C]: %s  |  ПИКСЕЛИ[P]: %dX  |  ФОНАРЬ[F]" % [cam_txt, sc]

func _show_feed(txt: String) -> void:
    lbl_feed.text = txt
    feed_timer = 2.6

func _on_overlay_button() -> void:
    if player.is_dead:
        get_tree().paused = false
        _init_world()
    game_started = true
    is_paused = false
    get_tree().paused = false
    center_overlay.visible = false
    center_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and game_started and not is_paused and not player.is_dead:
        if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
            player.apply_mouse_delta(event.relative)
            return

    if event is InputEventMouseButton and event.pressed and game_started and not is_paused and not player.is_dead:
        if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
            Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_ESCAPE and game_started and not player.is_dead:
            is_paused = not is_paused
            get_tree().paused = is_paused
            if is_paused:
                Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
                lbl_title.text = "ПАУЗА // ЗАПИСЬ ПРИОСТАНОВЛЕНА"
                lbl_sub.text = "Волна: %d  |  Убито змей: %d  |  Счёт: %d" % [wave, kills, score]
                btn_action.text = "[ ПРОДОЛЖИТЬ ]"
                center_overlay.visible = true
                center_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
            else:
                center_overlay.visible = false
                center_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
                Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _get_compass_dir(yaw: float) -> String:
    var deg := fmod(-rad_to_deg(yaw) + 360.0, 360.0)
    var dirs := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
    var idx := int(roundf(deg / 45.0)) % 8
    return "%s %03d°" % [dirs[idx], int(deg)]

func _process(delta: float) -> void:
    uptime_sec += delta
    post_fx_mat.set_shader_parameter("time_sec", uptime_sec)
    damage_flash = maxf(0.0, damage_flash - delta * 2.4)
    post_fx_mat.set_shader_parameter("damage_pulse", damage_flash)

    var mins := int(uptime_sec) / 60
    var secs := int(uptime_sec) % 60
    var rec_dot := "●" if fmod(uptime_sec, 1.0) < 0.55 else "○"
    lbl_rec.text = "%s REC  AXON-CAM 04  00:%02d:%02d" % [rec_dot, mins, secs]

    if player != null and is_instance_valid(player):
        var loc := world_builder.get_location_name(player.global_position)
        if loc != last_location:
            last_location = loc
            if loc != "DARK WILDERNESS":
                _show_feed("ЛОКАЦИЯ: %s" % loc)
        lbl_loc.text = "HDG %s  |  %s" % [_get_compass_dir(player.cam_yaw), loc]

    if feed_timer > 0.0:
        feed_timer -= delta
        if feed_timer <= 0.0:
            lbl_feed.text = ""

    if hitmarker_timer > 0.0:
        hitmarker_timer -= delta
        hitmarker_lbl.visible = true
        hitmarker_lbl.add_theme_color_override("font_color", hitmarker_col)
    else:
        hitmarker_lbl.visible = false

    if not game_started or get_tree().paused:
        return

    if fire_light != null:
        fire_light.light_energy = 2.6 + sin(uptime_sec * 11.0) * 0.35 + sin(uptime_sec * 27.0) * 0.25
    if beacon_light != null:
        beacon_light.light_energy = 2.8 if fmod(uptime_sec, 1.4) < 0.35 else 0.25
    if tower_strobe != null:
        tower_strobe.light_energy = 4.2 if fmod(uptime_sec, 2.0) < 0.4 else 0.15
    if chopper_strobe != null:
        chopper_strobe.light_energy = 3.6 if fmod(uptime_sec + 0.6, 1.1) < 0.22 else 0.2

    var alive_snakes := 0
    for c in world_root.get_children():
        if c.has_method("take_damage") and c.state != SnakeScript.State.DEAD:
            alive_snakes += 1

    lbl_wave.text = "ВОЛНА %d  |  УГРОЗЫ: %d\nУБИТО: %d  |  СЧЁТ: %d" % [wave, alive_snakes + snakes_to_spawn, kills, score]

    if snakes_to_spawn > 0:
        spawn_timer -= delta
        if spawn_timer <= 0.0 and alive_snakes < 14:
            _spawn_one_snake()
            snakes_to_spawn -= 1
            spawn_timer = maxf(0.45, 1.45 - float(wave) * 0.10)
    elif alive_snakes == 0:
        if not between_waves:
            between_waves = true
            wave_cooldown = 4.2
            player.add_ammo(6)
            _show_feed("ВОЛНА %d ЗАЧИЩЕНА! +6 ПАТРОНОВ" % wave)
        else:
            wave_cooldown -= delta
            if wave_cooldown <= 0.0:
                _start_wave(wave + 1)

    for pk in pickups:
        var node: Node3D = pk["node"]
        if pk["active"]:
            node.rotation.y += delta * 1.8
            node.position.y = float(pk["base_y"]) + sin(uptime_sec * 3.0) * 0.08
            if node.global_position.distance_to(player.global_position + Vector3(0, 0.7, 0)) < 1.95:
                if pk["kind"] == "ammo":
                    player.add_ammo(8)
                    _show_feed("+8 ПАТРОНОВ 12G")
                else:
                    if player.hp >= player.max_hp:
                        continue
                    player.heal(35.0)
                    _show_feed("+35 ЗДОРОВЬЯ")
                pickup_player.play()
                pk["active"] = false
                pk["respawn"] = 24.0
                node.visible = false
        else:
            pk["respawn"] -= delta
            if pk["respawn"] <= 0.0:
                pk["active"] = true
                node.visible = true
