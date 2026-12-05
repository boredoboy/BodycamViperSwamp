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
