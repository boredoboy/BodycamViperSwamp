extends CharacterBody3D

signal died(snake: Node3D, species: String, was_headshot: bool)
signal attacked_player(damage: float)

enum Species { VIPER, RATTLER, COBRA }
enum State { SLITHER, COIL, LUNGE, DEAD }

var species: int = Species.VIPER
var state: int = State.SLITHER

var max_hp: float = 80.0
var hp: float = 80.0
var move_speed: float = 4.6
var strike_range: float = 3.6
var bite_damage: float = 16.0
var scale_mult: float = 1.0

var player_ref: Node3D = null
var height_func: Callable

var body_visuals: Node3D
var head_pivot: Node3D
var jaw_pivot: Node3D
var tongue_pivot: Node3D
var head_col: CollisionShape3D
var mid_col: CollisionShape3D
var rear_col: CollisionShape3D
var hiss_player: AudioStreamPlayer3D

const SEG_COUNT := 16
var seg_nodes: Array[MeshInstance3D] = []
var seg_positions: PackedVector3Array = PackedVector3Array()
var seg_radii: PackedFloat32Array = PackedFloat32Array()
var seg_spacing: float = 0.24

var slither_time: float = 0.0
var state_timer: float = 0.0
var hiss_cooldown: float = 0.0
var flash_timer: float = 0.0
var death_timer: float = 0.0
var seed_offset: float = 0.0
var facing_dir: Vector3 = Vector3.FORWARD
var knockback_vel: Vector3 = Vector3.ZERO
var lunge_dir: Vector3 = Vector3.FORWARD
var did_bite_in_lunge: bool = false
var last_hit_headshot: bool = false

var body_mat: StandardMaterial3D
var eye_mat: StandardMaterial3D

func setup(
	p_species: int,
	p_player: Node3D,
	p_height_func: Callable,
	scale_tex: Dictionary,
	hiss_wav: AudioStreamWAV,
	wave_scale: float = 1.0
) -> void:
	species = p_species
	player_ref = p_player
	height_func = p_height_func
	seed_offset = randf_range(0.0, TAU)
	slither_time = randf_range(0.0, 20.0)

	match species:
		Species.VIPER:
			max_hp = 78.0 * wave_scale
			move_speed = 4.9
			strike_range = 3.4
			bite_damage = 14.0
			scale_mult = 1.0
			seg_spacing = 0.22
		Species.RATTLER:
			max_hp = 120.0 * wave_scale
			move_speed = 5.6
			strike_range = 4.0
			bite_damage = 20.0
			scale_mult = 1.18
			seg_spacing = 0.25
		Species.COBRA:
			max_hp = 260.0 * wave_scale
			move_speed = 4.3
			strike_range = 4.5
			bite_damage = 28.0
			scale_mult = 1.58
			seg_spacing = 0.30

	hp = max_hp
	collision_layer = 4
	collision_mask = 1

	body_mat = StandardMaterial3D.new()
	body_mat.albedo_texture = scale_tex["albedo"]
	body_mat.normal_enabled = true
	body_mat.normal_texture = scale_tex["normal"]
	body_mat.roughness = 0.26
	body_mat.metallic = 0.08
	body_mat.uv1_scale = Vector3(1.5, 1.5, 1.5)
	body_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS

	eye_mat = StandardMaterial3D.new()
	var e_col := Color(1.0, 0.72, 0.12) if species == Species.VIPER else (Color(1.0, 0.25, 0.1) if species == Species.RATTLER else Color(1.0, 0.12, 0.35))
	eye_mat.albedo_color = e_col
	eye_mat.emission_enabled = true
	eye_mat.emission = e_col
	eye_mat.emission_energy_multiplier = 3.0

	_build_colliders()
	_build_visuals()

	hiss_player = AudioStreamPlayer3D.new()
	hiss_player.stream = hiss_wav
	hiss_player.max_distance = 24.0
	hiss_player.unit_size = 3.5
	hiss_player.volume_db = -3.0
	add_child(hiss_player)

func _ready() -> void:
	if player_ref != null:
		var d := player_ref.global_position - global_position
		d.y = 0.0
		if d.length_squared() > 0.01:
			facing_dir = d.normalized()

	seg_positions.resize(SEG_COUNT)
	for i in SEG_COUNT:
		var p := global_position - facing_dir * (float(i) * seg_spacing)
		p.y = float(height_func.call(p.x, p.z)) + seg_radii[i] * 0.65
		seg_positions[i] = p

func _build_colliders() -> void:
	head_col = CollisionShape3D.new()
	var s1 := SphereShape3D.new()
	s1.radius = 0.38 * scale_mult
	head_col.shape = s1
	head_col.position = Vector3(0, 0.28 * scale_mult, 0)
	add_child(head_col)

	mid_col = CollisionShape3D.new()
	var s2 := SphereShape3D.new()
	s2.radius = 0.34 * scale_mult
	mid_col.shape = s2
	add_child(mid_col)

	rear_col = CollisionShape3D.new()
	var s3 := SphereShape3D.new()
	s3.radius = 0.28 * scale_mult
	rear_col.shape = s3
	add_child(rear_col)

func _build_visuals() -> void:
	body_visuals = Node3D.new()
	body_visuals.top_level = true
	add_child(body_visuals)

	seg_radii.resize(SEG_COUNT)
	for i in SEG_COUNT:
		var t := float(i) / float(SEG_COUNT - 1)
		var r := lerpf(0.18, 0.045, pow(t, 0.85)) * scale_mult
		if i == 0:
			r = 0.16 * scale_mult
		seg_radii[i] = r

		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radial_segments = 10
		sm.rings = 6
		sm.radius = r
		sm.height = r * 2.0
		mi.mesh = sm

		var sx := 1.05
		var sy := 0.85
		var sz := 1.45
		if species == Species.COBRA and i >= 1 and i <= 4:
			# Flared cobra hood ribs
			var hood := 1.0 - absf(float(i) - 2.5) / 2.2
			sx = 1.05 + hood * 1.15
			sy = 0.62
		mi.scale = Vector3(sx, sy, sz)

		if species == Species.RATTLER and i >= SEG_COUNT - 3:
			var rattle_mat := StandardMaterial3D.new()
			rattle_mat.albedo_color = Color(0.68, 0.58, 0.38)
			rattle_mat.roughness = 0.72
			mi.material_override = rattle_mat
		else:
			mi.material_override = body_mat

		body_visuals.add_child(mi)
		seg_nodes.append(mi)

	# Detailed Viper Head Assembly
	head_pivot = Node3D.new()
	body_visuals.add_child(head_pivot)

	var skull := MeshInstance3D.new()
	var skull_mesh := BoxMesh.new()
	skull_mesh.size = Vector3(0.28, 0.13, 0.34) * scale_mult
	skull.mesh = skull_mesh
	skull.material_override = body_mat
	skull.position = Vector3(0, 0.04, -0.06) * scale_mult
	head_pivot.add_child(skull)

	# Tapered snout
	var snout := MeshInstance3D.new()
	var snout_mesh := BoxMesh.new()
	snout_mesh.size = Vector3(0.18, 0.10, 0.22) * scale_mult
	snout.mesh = snout_mesh
	snout.material_override = body_mat
	snout.position = Vector3(0, 0.025, -0.26) * scale_mult
	head_pivot.add_child(snout)

	# Brow ridges + Glowing Eyes
	for side in [-1.0, 1.0]:
		var brow := MeshInstance3D.new()
		var brow_m := BoxMesh.new()
		brow_m.size = Vector3(0.06, 0.04, 0.13) * scale_mult
		brow.mesh = brow_m
		brow.material_override = body_mat
		brow.position = Vector3(side * 0.11, 0.095, -0.15) * scale_mult
		brow.rotation.z = -side * 0.25
		head_pivot.add_child(brow)

		var eye := MeshInstance3D.new()
		var eye_m := SphereMesh.new()
		eye_m.radius = 0.036 * scale_mult
		eye_m.height = 0.06 * scale_mult
		eye.mesh = eye_m
		eye.material_override = eye_mat
		eye.position = Vector3(side * 0.115, 0.065, -0.17) * scale_mult
		head_pivot.add_child(eye)

	# Ivory Fangs attached to upper palate
	var fang_mat := StandardMaterial3D.new()
	fang_mat.albedo_color = Color(0.95, 0.93, 0.86)
	fang_mat.roughness = 0.2
	for side in [-1.0, 1.0]:
		var fang := MeshInstance3D.new()
		var fang_m := CylinderMesh.new()
		fang_m.top_radius = 0.014 * scale_mult
		fang_m.bottom_radius = 0.002 * scale_mult
		fang_m.height = 0.095 * scale_mult
		fang_m.radial_segments = 6
		fang.mesh = fang_m
		fang.material_override = fang_mat
		fang.position = Vector3(side * 0.055, -0.055, -0.30) * scale_mult
		fang.rotation.x = 0.25
		head_pivot.add_child(fang)

	# Hinged Lower Jaw
	jaw_pivot = Node3D.new()
	jaw_pivot.position = Vector3(0, -0.01, -0.04) * scale_mult
	head_pivot.add_child(jaw_pivot)

	var jaw_mat := StandardMaterial3D.new()
	jaw_mat.albedo_color = Color(0.45, 0.12, 0.15)
	jaw_mat.roughness = 0.35
	var jaw_mesh_node := MeshInstance3D.new()
	var jaw_m := BoxMesh.new()
	jaw_m.size = Vector3(0.16, 0.055, 0.32) * scale_mult
	jaw_mesh_node.mesh = jaw_m
	jaw_mesh_node.material_override = body_mat
	jaw_mesh_node.position = Vector3(0, -0.025, -0.15) * scale_mult
	jaw_pivot.add_child(jaw_mesh_node)

	var mouth_in := MeshInstance3D.new()
	var mouth_m := BoxMesh.new()
	mouth_m.size = Vector3(0.12, 0.03, 0.26) * scale_mult
	mouth_in.mesh = mouth_m
	mouth_in.material_override = jaw_mat
	mouth_in.position = Vector3(0, 0.005, -0.14) * scale_mult
	jaw_pivot.add_child(mouth_in)

	# Forked Crimson Tongue
	tongue_pivot = Node3D.new()
	tongue_pivot.position = Vector3(0, -0.015, -0.32) * scale_mult
	head_pivot.add_child(tongue_pivot)
	var t_mat := StandardMaterial3D.new()
	t_mat.albedo_color = Color(0.88, 0.12, 0.18)
	t_mat.emission_enabled = true
	t_mat.emission = Color(0.6, 0.06, 0.1)
	var t_stem := MeshInstance3D.new()
	var ts_m := BoxMesh.new()
	ts_m.size = Vector3(0.018, 0.01, 0.14) * scale_mult
	t_stem.mesh = ts_m
	t_stem.material_override = t_mat
	t_stem.position = Vector3(0, 0, -0.07) * scale_mult
	tongue_pivot.add_child(t_stem)
	for side in [-1.0, 1.0]:
		var fork := MeshInstance3D.new()
		var fk_m := BoxMesh.new()
		fk_m.size = Vector3(0.012, 0.008, 0.07) * scale_mult
		fork.mesh = fk_m
		fork.material_override = t_mat
		fork.position = Vector3(side * 0.022, 0, -0.16) * scale_mult
		fork.rotation.y = -side * 0.45
		tongue_pivot.add_child(fork)

func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		death_timer += delta
		if flash_timer > 0.0:
			flash_timer -= delta
			body_mat.emission_enabled = flash_timer > 0.0
		if death_timer > 2.0:
			body_visuals.position.y -= delta * 0.25
		if death_timer > 4.5:
			queue_free()
		return

	if flash_timer > 0.0:
		flash_timer -= delta
		if flash_timer <= 0.0:
			body_mat.emission_enabled = false

	hiss_cooldown = maxf(0.0, hiss_cooldown - delta)
	slither_time += delta * (10.5 if state == State.LUNGE else 7.2)

	var target_pos := global_position
	var dist := 999.0
	if player_ref != null and is_instance_valid(player_ref):
		target_pos = player_ref.global_position
		dist = Vector2(target_pos.x - global_position.x, target_pos.z - global_position.z).length()

	var jaw_target := 0.08
	var rear_height := 0.0

	match state:
		State.SLITHER:
			var to_player := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
			if to_player.length_squared() > 0.01:
				var dir := to_player.normalized()
				var weave := sin(slither_time * 0.45 + seed_offset) * 0.55
				dir = dir.rotated(Vector3.UP, weave).normalized()
				facing_dir = facing_dir.lerp(dir, clampf(delta * 6.0, 0.0, 1.0)).normalized()
			velocity.x = facing_dir.x * move_speed + knockback_vel.x
			velocity.z = facing_dir.z * move_speed + knockback_vel.z

			if dist <= strike_range:
				state = State.COIL
				state_timer = 0.42
				if hiss_cooldown <= 0.0:
					hiss_player.pitch_scale = randf_range(0.85, 1.18)
					hiss_player.play()
					hiss_cooldown = 1.6
			elif dist < 13.0 and hiss_cooldown <= 0.0 and randf() < delta * 0.35:
				hiss_player.pitch_scale = randf_range(0.82, 1.15)
				hiss_player.play()
				hiss_cooldown = 2.8

		State.COIL:
			state_timer -= delta
			var to_p := Vector3(target_pos.x - global_position.x, 0.0, target_pos.z - global_position.z)
			if to_p.length_squared() > 0.01:
				facing_dir = to_p.normalized()
			velocity.x = knockback_vel.x - facing_dir.x * 0.8
			velocity.z = knockback_vel.z - facing_dir.z * 0.8
			jaw_target = 0.72
			rear_height = 0.38 * scale_mult
			if state_timer <= 0.0:
				state = State.LUNGE
				state_timer = 0.28
				lunge_dir = facing_dir
				did_bite_in_lunge = false

		State.LUNGE:
			state_timer -= delta
			var lunge_spd := move_speed * 2.75
			velocity.x = lunge_dir.x * lunge_spd + knockback_vel.x
			velocity.z = lunge_dir.z * lunge_spd + knockback_vel.z
			jaw_target = 0.88
			rear_height = 0.28 * scale_mult
			if not did_bite_in_lunge and dist < 1.85 * scale_mult:
				did_bite_in_lunge = true
				attacked_player.emit(bite_damage)
			if state_timer <= 0.0:
				state = State.SLITHER

	knockback_vel = knockback_vel.lerp(Vector3.ZERO, clampf(delta * 8.0, 0.0, 1.0))
	velocity.y = 0.0
	move_and_slide()

	# Snap root to terrain height
	var gy := float(height_func.call(global_position.x, global_position.z))
	global_position.y = gy

	# Update articulated spine segments
	var head_weave := Vector3(-facing_dir.z, 0.0, facing_dir.x) * (sin(slither_time) * 0.14 * scale_mult)
	var head_pos := global_position + head_weave
	head_pos.y = gy + seg_radii[0] * 0.9 + rear_height
	seg_positions[0] = head_pos

	var slither_amp := 0.24 * scale_mult if state == State.SLITHER else 0.10 * scale_mult
	for i in range(1, SEG_COUNT):
		var prev := seg_positions[i - 1]
		var curr := seg_positions[i]
		var diff := Vector3(curr.x - prev.x, 0.0, curr.z - prev.z)
		if diff.length_squared() < 0.0001:
			diff = -facing_dir
		var dir := diff.normalized()
		var perp := Vector3(-dir.z, 0.0, dir.x)
		var wave := sin(slither_time - float(i) * 0.55 + seed_offset) * slither_amp
		var target_xz := Vector3(prev.x, 0.0, prev.z) + dir * seg_spacing + perp * (wave * delta * 14.0)
		var dir_c := Vector3(target_xz.x - prev.x, 0.0, target_xz.z - prev.z)
		if dir_c.length_squared() < 0.0001:
			dir_c = -facing_dir
		var constrained := Vector3(prev.x, 0.0, prev.z) + dir_c.normalized() * seg_spacing
		var sy := float(height_func.call(constrained.x, constrained.z)) + seg_radii[i] * 0.65
		if i <= 3 and rear_height > 0.0:
			sy += rear_height * (1.0 - float(i) / 4.0)
		constrained.y = sy
		seg_positions[i] = constrained

	# Apply transforms to meshes
	for i in SEG_COUNT:
		var node := seg_nodes[i]
		node.global_position = seg_positions[i]
		var look_target := seg_positions[i - 1] if i > 0 else (seg_positions[0] + facing_dir)
		_safe_look_at(node, look_target)
		if species == Species.RATTLER and i >= SEG_COUNT - 3 and state == State.COIL:
			node.position.x += randf_range(-0.02, 0.02)

	head_pivot.global_position = seg_positions[0]
	var head_look := seg_positions[0] + facing_dir + Vector3(0, rear_height * 0.35, 0)
	_safe_look_at(head_pivot, head_look)

	jaw_pivot.rotation.x = lerpf(jaw_pivot.rotation.x, jaw_target, clampf(delta * 18.0, 0.0, 1.0))
	var flick := maxf(0.0, sin(slither_time * 1.15))
	tongue_pivot.position.z = lerpf(-0.22, -0.36, flick) * scale_mult
	tongue_pivot.rotation.x = sin(slither_time * 4.5) * 0.25

	# Keep physics hitboxes aligned with head, mid, and rear body
	head_col.global_position = seg_positions[0]
	mid_col.global_position = seg_positions[4]
	rear_col.global_position = seg_positions[9]

func _safe_look_at(node: Node3D, target: Vector3) -> void:
	var diff := target - node.global_position
	if diff.length_squared() > 0.0001:
		var dir := diff.normalized()
		if absf(dir.dot(Vector3.UP)) < 0.995:
			node.look_at(target, Vector3.UP)

func is_headshot(hit_pos: Vector3) -> bool:
	return hit_pos.distance_to(seg_positions[0]) <= 0.45 * scale_mult

func take_damage(amount: float, hit_dir: Vector3, was_headshot: bool) -> bool:
	if state == State.DEAD:
		return false
	hp -= amount
	last_hit_headshot = was_headshot
	flash_timer = 0.09
	body_mat.emission_enabled = true
	body_mat.emission = Color(1.0, 0.25, 0.15)
	body_mat.emission_energy_multiplier = 2.0

	var flat_dir := Vector3(hit_dir.x, 0.0, hit_dir.z).normalized()
	knockback_vel += flat_dir * (5.2 / scale_mult)

	if hp <= 0.0:
		_die()
		return true
	return false

func _die() -> void:
	state = State.DEAD
	collision_layer = 0
	collision_mask = 0
	eye_mat.emission_energy_multiplier = 0.1
	# Collapse segments flat onto terrain
	for i in SEG_COUNT:
		var p := seg_positions[i]
		p.y = float(height_func.call(p.x, p.z)) + seg_radii[i] * 0.35
		seg_positions[i] = p
		seg_nodes[i].global_position = p
	head_pivot.global_position = seg_positions[0]
	jaw_pivot.rotation.x = 0.55

	var sp_name := "VIPER" if species == Species.VIPER else ("RATTLER" if species == Species.RATTLER else "COBRA")
	died.emit(self, sp_name, last_hit_headshot)
