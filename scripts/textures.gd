extends RefCounted

static func build_all() -> Dictionary:
	return {
		"terrain": _make_terrain_textures(),
		"bark": _make_bark_textures(),
		"concrete": _make_concrete_textures(),
		"wood": _make_wood_textures(),
		"gunmetal": _make_gunmetal_textures(),
		"viper": _make_snake_textures(Color(0.20, 0.34, 0.14), Color(0.08, 0.14, 0.06), Color(0.46, 0.56, 0.24), 11),
		"rattler": _make_snake_textures(Color(0.48, 0.20, 0.10), Color(0.14, 0.06, 0.04), Color(0.75, 0.42, 0.18), 22),
		"cobra": _make_snake_textures(Color(0.11, 0.12, 0.17), Color(0.03, 0.03, 0.06), Color(0.48, 0.20, 0.56), 33),
	}

static func _make_terrain_textures() -> Dictionary:
	var size := 256
	var noise := FastNoiseLite.new()
	noise.seed = 101
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.06
	noise.fractal_octaves = 4

	var fine := FastNoiseLite.new()
	fine.seed = 202
	fine.frequency = 0.22
	fine.fractal_octaves = 3

	var albedo := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var bump := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)

	for y in size:
		for x in size:
			var n := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var f := fine.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var v := clampf(n * 0.65 + f * 0.35, 0.0, 1.0)
			# Neutral bright mottled moss/dirt value (tinted by terrain vertex colors)
			var c := Color(0.58 + v * 0.38, 0.62 + v * 0.36, 0.55 + v * 0.34, 1.0)
			albedo.set_pixel(x, y, c)
			bump.set_pixel(x, y, Color(v, v, v, 1.0))

	albedo.generate_mipmaps()
	bump.bump_map_to_normal_map(3.2)
	bump.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(albedo),
		"normal": ImageTexture.create_from_image(bump),
	}

static func _make_bark_textures() -> Dictionary:
	var size := 128
	var noise := FastNoiseLite.new()
	noise.seed = 303
	noise.frequency = 0.09
	noise.fractal_octaves = 3

	var albedo := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var bump := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)

	for y in size:
		for x in size:
			var ridge := sin(float(x) * 0.42 + noise.get_noise_2d(float(x) * 0.5, float(y) * 0.15) * 4.5) * 0.5 + 0.5
			var grain := noise.get_noise_2d(float(x) * 1.4, float(y) * 0.25) * 0.5 + 0.5
			var h := clampf(ridge * 0.65 + grain * 0.35, 0.0, 1.0)
			var moss := clampf((noise.get_noise_2d(float(x) * 0.2, float(y) * 0.2) - 0.15) * 2.0, 0.0, 1.0)
			var base_col := Color(0.16 + h * 0.16, 0.12 + h * 0.12, 0.09 + h * 0.08, 1.0)
			var col := base_col.lerp(Color(0.16, 0.28, 0.12, 1.0), moss * 0.45)
			albedo.set_pixel(x, y, col)
			bump.set_pixel(x, y, Color(h, h, h, 1.0))

	albedo.generate_mipmaps()
	bump.bump_map_to_normal_map(4.5)
	bump.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(albedo),
		"normal": ImageTexture.create_from_image(bump),
	}

static func _make_concrete_textures() -> Dictionary:
	var size := 128
	var noise := FastNoiseLite.new()
	noise.seed = 404
	noise.frequency = 0.11
	noise.fractal_octaves = 4

	var albedo := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var bump := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)

	for y in size:
		for x in size:
			var n := noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var speck := 1.0 if fmod(float(x * 37 + y * 91), 17.0) > 2.0 else 0.72
			var h := clampf(n * speck, 0.0, 1.0)
			var stain := 1.0 - clampf(float(y) / float(size) * 0.35, 0.0, 0.35)
			var g := (0.28 + h * 0.26) * stain
			albedo.set_pixel(x, y, Color(g, g * 1.02, g * 1.04, 1.0))
			bump.set_pixel(x, y, Color(h, h, h, 1.0))

	albedo.generate_mipmaps()
	bump.bump_map_to_normal_map(2.8)
	bump.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(albedo),
		"normal": ImageTexture.create_from_image(bump),
	}

static func _make_wood_textures() -> Dictionary:
	var size := 128
	var noise := FastNoiseLite.new()
	noise.seed = 505
	noise.frequency = 0.08

	var albedo := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var bump := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)

	for y in size:
		for x in size:
			var ring := sin((float(y) * 0.35 + noise.get_noise_2d(float(x) * 0.15, float(y) * 0.6) * 3.8)) * 0.5 + 0.5
			var plank_seam := 0.25 if (y % 32 == 0 or y % 32 == 1) else 1.0
			var h := clampf(ring * plank_seam, 0.0, 1.0)
			var c := Color((0.24 + h * 0.18) * plank_seam, (0.14 + h * 0.11) * plank_seam, (0.08 + h * 0.06) * plank_seam, 1.0)
			albedo.set_pixel(x, y, c)
			bump.set_pixel(x, y, Color(h, h, h, 1.0))

	albedo.generate_mipmaps()
	bump.bump_map_to_normal_map(2.4)
	bump.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(albedo),
		"normal": ImageTexture.create_from_image(bump),
	}

static func _make_gunmetal_textures() -> Dictionary:
	var size := 128
	var noise := FastNoiseLite.new()
	noise.seed = 606
	noise.frequency = 0.18

	var albedo := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var bump := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)

	for y in size:
		for x in size:
			var brush := noise.get_noise_2d(float(x) * 0.12, float(y) * 1.9) * 0.5 + 0.5
			var wear := 0.85 + brush * 0.25
			albedo.set_pixel(x, y, Color(0.16 * wear, 0.17 * wear, 0.19 * wear, 1.0))
			bump.set_pixel(x, y, Color(brush, brush, brush, 1.0))

	albedo.generate_mipmaps()
	bump.bump_map_to_normal_map(1.6)
	bump.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(albedo),
		"normal": ImageTexture.create_from_image(bump),
	}

static func _make_snake_textures(base_col: Color, dark_col: Color, accent_col: Color, seed_val: int) -> Dictionary:
	var size := 128
	var noise := FastNoiseLite.new()
	noise.seed = seed_val
	noise.frequency = 0.09

	var albedo := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var bump := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)

	for y in size:
		for x in size:
			var u := float(x) / float(size)
			var v := float(y) / float(size)
			# Overlapping diamond reptilian scales
			var row := floorf(v * 14.0)
			var sx := fract(u * 12.0 + (0.5 if int(row) % 2 == 1 else 0.0)) - 0.5
			var sy := fract(v * 14.0) - 0.5
			var dist := absf(sx) + absf(sy) * 0.85
			var scale_dome := clampf(1.0 - dist * 1.35, 0.0, 1.0)
			scale_dome = sqrt(scale_dome)

			# Dorsal diamond pattern
			var diamond := absf(fract(v * 3.0) - 0.5) * 2.0 + absf(u - 0.5) * 2.2
			var col := base_col
			if diamond < 0.72:
				col = dark_col
			elif diamond < 0.92:
				col = accent_col

			# Lighter belly scutes on bottom UV region
			if u < 0.14 or u > 0.86:
				col = accent_col.lerp(Color(0.75, 0.72, 0.55, 1.0), 0.55)

			var shade := 0.62 + scale_dome * 0.48
			var n_var := noise.get_noise_2d(float(x), float(y)) * 0.08
			col = Color(
				clampf(col.r * shade + n_var, 0.0, 1.0),
				clampf(col.g * shade + n_var, 0.0, 1.0),
				clampf(col.b * shade + n_var, 0.0, 1.0),
				1.0
			)
			albedo.set_pixel(x, y, col)
			bump.set_pixel(x, y, Color(scale_dome, scale_dome, scale_dome, 1.0))

	albedo.generate_mipmaps()
	bump.bump_map_to_normal_map(4.8)
	bump.generate_mipmaps()
	return {
		"albedo": ImageTexture.create_from_image(albedo),
		"normal": ImageTexture.create_from_image(bump),
	}

static func fract(x: float) -> float:
	return x - floorf(x)
