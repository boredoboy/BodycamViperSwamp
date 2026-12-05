extends RefCounted

const SAMPLE_RATE := 22050

static func build_all() -> Dictionary:
	return {
		"shotgun": _make_shotgun(),
		"pump": _make_pump(),
		"reload": _make_reload(),
		"empty": _make_empty(),
		"hiss": _make_hiss(),
		"hit": _make_hit(),
		"footstep": _make_footstep(),
		"hurt": _make_hurt(),
		"pickup": _make_pickup(),
		"ambience": _make_ambience(),
	}

static func _pack_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var s := clampi(int(samples[i] * 32767.0), -32767, 32767)
		bytes.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav

static func _make_shotgun() -> AudioStreamWAV:
	var dur := 0.58
	var count := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var lp := 0.0
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var boom_freq := lerpf(165.0, 36.0, minf(t / 0.14, 1.0))
		var boom := sin(TAU * boom_freq * t) * exp(-t * 14.0) * 0.9
		var white := randf_range(-1.0, 1.0)
		lp = lerpf(lp, white, 0.35 if t < 0.08 else 0.10)
		var crack := white * exp(-t * 28.0) * 0.85
		var tail := lp * exp(-t * 6.8) * 0.65
		var s := tanh((boom + crack + tail) * 1.45) * 0.92
		out[i] = s
	return _pack_wav(out)

static func _make_pump() -> AudioStreamWAV:
	var dur := 0.28
	var count := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var s := 0.0
		# Slide back click
		if t >= 0.01 and t < 0.09:
			var dt := t - 0.01
			s += (randf_range(-1.0, 1.0) * 0.6 + sin(TAU * 1350.0 * dt) * 0.4) * exp(-dt * 55.0)
		# Slide forward lock click
		if t >= 0.14 and t < 0.26:
			var dt := t - 0.14
			s += (randf_range(-1.0, 1.0) * 0.5 + sin(TAU * 1750.0 * dt) * 0.5) * exp(-dt * 48.0)
		out[i] = clampf(s * 0.75, -1.0, 1.0)
	return _pack_wav(out)

static func _make_reload() -> AudioStreamWAV:
	var dur := 0.14
	var count := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var s := sin(TAU * 920.0 * t) * exp(-t * 40.0) * 0.5 + randf_range(-1.0, 1.0) * exp(-t * 65.0) * 0.4
		out[i] = clampf(s * 0.7, -1.0, 1.0)
	return _pack_wav(out)

static func _make_empty() -> AudioStreamWAV:
	var dur := 0.08
	var count := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		out[i] = sin(TAU * 2200.0 * t) * exp(-t * 85.0) * 0.55
	return _pack_wav(out)

static func _make_hiss() -> AudioStreamWAV:
	var dur := 0.62
	var count := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var prev := 0.0
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var white := randf_range(-1.0, 1.0)
		# High-pass sibilance + rattle modulation
		var hp := white - prev * 0.88
		prev = white
		var env := sin(PI * clampf(t / dur, 0.0, 1.0))
		var rattle := 0.75 + 0.25 * sin(TAU * 38.0 * t)
		out[i] = clampf(hp * env * rattle * 0.65, -1.0, 1.0)
	return _pack_wav(out)

static func _make_hit() -> AudioStreamWAV:
	var dur := 0.15
	var count := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var lp := 0.0
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.25)
		var thud := sin(TAU * lerpf(240.0, 75.0, t / dur) * t) * exp(-t * 32.0)
		out[i] = clampf((lp * exp(-t * 25.0) * 0.55 + thud * 0.65), -1.0, 1.0)
	return _pack_wav(out)

static func _make_footstep() -> AudioStreamWAV:
	var dur := 0.11
	var count := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var lp := 0.0
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.15)
		var thump := sin(TAU * 85.0 * t) * exp(-t * 38.0) * 0.45
		out[i] = clampf((lp * exp(-t * 30.0) * 0.4 + thump) * 0.6, -1.0, 1.0)
	return _pack_wav(out)

static func _make_hurt() -> AudioStreamWAV:
	var dur := 0.34
	var count := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var crunch := randf_range(-1.0, 1.0) * exp(-t * 26.0) * 0.55
		var punch := sin(TAU * lerpf(190.0, 48.0, minf(t * 4.0, 1.0)) * t) * exp(-t * 11.0) * 0.75
		out[i] = clampf(crunch + punch, -1.0, 1.0)
	return _pack_wav(out)

static func _make_pickup() -> AudioStreamWAV:
	var dur := 0.20
	var count := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var freq := 680.0 if t < 0.08 else 980.0
		out[i] = sin(TAU * freq * t) * exp(-t * 18.0) * 0.42
	return _pack_wav(out)

static func _make_ambience() -> AudioStreamWAV:
	var dur := 4.0
	var count := int(dur * SAMPLE_RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var lp := 0.0
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		lp = lerpf(lp, randf_range(-1.0, 1.0), 0.025)
		var gust := 0.6 + 0.4 * sin(TAU * (t / dur))
		var cricket := sin(TAU * 4200.0 * t) * maxf(0.0, sin(TAU * 2.0 * t)) * maxf(0.0, sin(TAU * 22.0 * t)) * 0.04
		out[i] = clampf(lp * gust * 0.35 + cricket, -1.0, 1.0)
	return _pack_wav(out, true)
