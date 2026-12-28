extends Node
## Footsteps from the hallway recording, plus breath, room tone, and gun sounds.

const RATE := 22050

var _breath: AudioStreamPlayer
var _drone: AudioStreamPlayer
var _room: AudioStreamPlayer
var _drip: AudioStreamPlayer3D
var _knock: AudioStreamPlayer3D
var _hum: AudioStreamPlayer
var _music: AudioStreamPlayer
var _pulse: AudioStreamPlayer
var _steps: AudioStream
var _scream: AudioStream
var _started := false
var _powered := true
var _drip_in := 1.6
var _thump_in := 3.4
var _threat := 0.0
var _close := 0.0
var _anger := 0.0
var _heart_target := 0.0
var _heart_level := 0.0
var _heart_fresh := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("audio")
	_rng.randomize()
	_breath = AudioStreamPlayer.new()
	_breath.stream = _loop(_soft_noise(1.6, 900.0), RATE)
	_breath.volume_db = -80.0
	add_child(_breath)
	_drone = AudioStreamPlayer.new()
	_drone.stream = _loop(_tone_bed(3.0), RATE)
	_drone.volume_db = -22.0
	add_child(_drone)
	_room = AudioStreamPlayer.new()
	_room.stream = _loop(_soft_noise(2.0, 500.0), RATE)
	_room.volume_db = -28.0
	add_child(_room)
	_hum = AudioStreamPlayer.new()
	_hum.stream = _loop(_hum_bed(2.0), RATE)
	_hum.volume_db = -24.0
	add_child(_hum)
	_music = AudioStreamPlayer.new()
	_music.stream = _loop(_music_bed(12.0), RATE)
	_music.volume_db = -20.0
	add_child(_music)
	_pulse = AudioStreamPlayer.new()
	_pulse.stream = _heartbeat_file()
	_pulse.bus = "Master"
	_pulse.volume_db = 8.0
	_pulse.pitch_scale = 1.0
	add_child(_pulse)
	_pulse.play()
	_steps = load("res://assets/footsteps.wav")
	_scream = load("res://assets/scream.wav")
	_drip = AudioStreamPlayer3D.new()
	_drip.position = Vector3(0.35, 2.35, -11.5)
	_drip.unit_size = 2.0
	_drip.max_distance = 28.0
	add_child(_drip)
	_knock = AudioStreamPlayer3D.new()
	_knock.unit_size = 1.4
	_knock.max_distance = 18.0
	add_child(_knock)


func _heartbeat_file() -> AudioStreamWAV:
	var f := FileAccess.open("res://assets/heartbeat.wav", FileAccess.READ)
	var bytes := f.get_buffer(f.get_length()) if f != null else PackedByteArray()
	var rate := 44100
	var channels := 1
	var bits := 16
	var pcm := PackedByteArray()
	var idx := 12
	while idx + 8 <= bytes.size():
		var id := bytes.slice(idx, idx + 4).get_string_from_ascii()
		var size := bytes.decode_u32(idx + 4)
		if id == "fmt " and idx + 8 + 16 <= bytes.size():
			channels = bytes.decode_u16(idx + 10)
			rate = bytes.decode_u32(idx + 12)
			bits = bytes.decode_u16(idx + 22)
		elif id == "data":
			pcm = bytes.slice(idx + 8, mini(idx + 8 + size, bytes.size()))
			break
		idx += 8 + size + (size % 2)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS if bits != 8 else AudioStreamWAV.FORMAT_8_BITS
	stream.mix_rate = rate
	stream.stereo = channels > 1
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.data = pcm
	return stream


func start() -> void:
	if _started:
		return
	_started = true
	_breath.play()
	_drone.play()
	_room.play()
	_hum.play()
	_music.play()
	_pulse.play()


func _process(delta: float) -> void:
	if not _started:
		return
	_drip_in -= delta
	if _drip_in <= 0.0:
		_drip.stream = _burst(0.045, 0.16, 2400.0, true)
		_drip.pitch_scale = _rng.randf_range(0.85, 1.15)
		_drip.play()
		_drip_in = 2.8 + _rng.randf() * 6.0
	_threat = move_toward(_threat, 0.0, delta * 1.4)
	_close = move_toward(_close, 0.0, delta * 0.45)
	if _drone:
		_drone.volume_db = lerpf(-24.0, -6.0, _close)
	if _room:
		_room.volume_db = lerpf(-30.0, -12.0, _close)
	if _music:
		_music.volume_db = lerpf(-22.0, -8.0, _close)
	if _heart_fresh > 0.0:
		_heart_fresh = maxf(_heart_fresh - delta, 0.0)
	else:
		_heart_target = move_toward(_heart_target, 0.0, delta * 0.45)
	_heart_level = lerpf(_heart_level, _heart_target, 1.0 - exp(-1.6 * delta))
	if _pulse:
		if not _pulse.playing:
			_pulse.play()
		_pulse.volume_db = lerpf(8.0, 16.0, _heart_level)
		_pulse.pitch_scale = lerpf(1.0, 1.22, _heart_level)
	if _hum and _powered:
		_hum.volume_db = -17.5 + sin(Time.get_ticks_msec() * 0.003) * 1.4
	if not _powered:
		_thump_in -= delta
		if _thump_in <= 0.0:
			_play(_burst(0.1, 0.16, 220.0, false))
			_thump_in = _rng.randf_range(2.4, 5.8)


func set_breath(exert: float) -> void:
	if not _started:
		return
	var gain := 0.02 + exert * 0.09
	_breath.volume_db = linear_to_db(clampf(gain, 0.0008, 0.2))


func foot(crouch: bool) -> void:
	_play_step(-8.0 if crouch else -2.0, _rng.randf_range(0.94, 1.06))


func land() -> void:
	_play_step(-5.0, _rng.randf_range(0.82, 0.92))


func shot() -> void:
	_play(_shot_wav())


func empty() -> void:
	_play(_burst(0.03, 0.2, 2400.0, true))


func interact() -> void:
	_play(_tone(740.0, 540.0, 0.045, 0.05))


func cut() -> void:
	_play(_tone(96.0, 32.0, 0.32, 0.34))
	_play(_burst(0.07, 0.4, 2600.0, true))
	_play(_tone(48.0, 36.0, 0.45, 0.16))
	set_power(false)


func set_power(on: bool) -> void:
	_powered = on
	if _hum:
		_hum.volume_db = -17.5 if on else -38.0


func click() -> void:
	_play(_tone(1800.0, 640.0, 0.02, 0.12))
	_play(_burst(0.018, 0.08, 3200.0, true))


func pickup() -> void:
	_play(_tone(520.0, 880.0, 0.09, 0.14))
	_play(_tone(780.0, 1240.0, 0.12, 0.1))


func unlock() -> void:
	_play(_tone(360.0, 140.0, 0.07, 0.2))
	_play(_tone(120.0, 64.0, 0.32, 0.16))
	_play(_burst(0.14, 0.18, 700.0, false))


func rattle() -> void:
	_play(_burst(0.04, 0.16, 1400.0, false))
	_play(_tone(220.0, 90.0, 0.08, 0.12))
	_play(_burst(0.03, 0.1, 900.0, true))


func rustle() -> void:
	_play(_burst(0.07, 0.1, 2400.0, true))
	_play(_burst(0.05, 0.06, 1600.0, true))


func scream() -> void:
	if _scream:
		var p := AudioStreamPlayer.new()
		p.stream = _scream
		p.volume_db = 2.0
		p.pitch_scale = 0.96
		add_child(p)
		p.play()
		p.finished.connect(p.queue_free)
	_play(_tone(58.0, 26.0, 0.85, 0.16))


func shock() -> void:
	_play(_tone(880.0, 180.0, 0.12, 0.3))
	_play(_burst(0.08, 0.4, 2400.0, true))
	_play(_tone(70.0, 34.0, 0.45, 0.28))
	_play(_burst(0.22, 0.32, 1600.0, true))


func tick() -> void:
	_play(_tone(1600.0, 1100.0, 0.01, 0.03))


func attach_radio(at: Vector3) -> void:
	var radio := AudioStreamPlayer3D.new()
	radio.stream = _loop(_soft_noise(1.5, 700.0), RATE)
	radio.volume_db = -24.0
	radio.unit_size = 1.6
	radio.max_distance = 8.0
	add_child(radio)
	radio.global_position = at
	radio.play()


func sting() -> void:
	shock()


func set_anger(amount: float) -> void:
	_anger = clampf(amount, 0.0, 1.0)


func threat(dist: float) -> void:
	var near := clampf(1.0 - maxf(dist - 1.2, 0.0) / 12.0, 0.0, 1.0)
	_close = maxf(_close, near)
	_heart_target = clampf(1.0 - maxf(dist - 2.5, 0.0) / 16.0, 0.0, 1.0)
	_heart_fresh = 0.3
	if dist > 14.0:
		return
	_threat = maxf(_threat, near)


func monster_step(at: Vector3, heavy: bool) -> void:
	if _steps == null:
		return
	var weight := _anger
	if heavy:
		weight = maxf(weight, 0.72)
	_knock.global_position = at
	_knock.stream = _steps
	if weight > 0.05:
		_knock.volume_db = lerpf(1.5, 8.0, weight)
		var low := lerpf(0.78, 0.6, weight)
		var high := lerpf(0.9, 0.7, weight)
		_knock.pitch_scale = _rng.randf_range(low, high)
	else:
		_knock.volume_db = 0.0
		_knock.pitch_scale = _rng.randf_range(0.82, 0.94)
	_knock.max_distance = 22.0 + weight * 8.0
	_knock.unit_size = 3.2 + weight * 1.4
	_knock.play()


func return_sting() -> void:
	_play(_tone(42.0, 24.0, 0.85, 0.24))
	_play(_burst(0.2, 0.4, 160.0, false))
	_play(_tone(90.0, 40.0, 0.18, 0.08))


func dart_by(at: Vector3) -> void:
	monster_step(at, true)


func scuff_at(at: Vector3) -> void:
	if _steps == null:
		return
	_knock.global_position = at
	_knock.stream = _steps
	_knock.volume_db = -10.0
	_knock.pitch_scale = _rng.randf_range(0.72, 0.84)
	_knock.play()


func _play_step(db: float, pitch: float) -> void:
	if not _started or _steps == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = _steps
	p.volume_db = db
	p.pitch_scale = pitch
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func freeze_hiss() -> void:
	_play(_tone(880.0, 160.0, 0.2, 0.07))
	_play(_burst(0.11, 0.1, 2800.0, true))


func reload_click() -> void:
	_play(_tone(980.0, 700.0, 0.05, 0.16))


func knock_at(at: Vector3) -> void:
	_knock.global_position = at
	_knock.stream = _burst(0.08, 0.45, 280.0, false)
	_knock.play()


func _play(stream: AudioStreamWAV) -> void:
	if not _started:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.pitch_scale = _rng.randf_range(0.94, 1.06)
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func _wav(samples: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = bytes
	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream


func _loop(samples: PackedFloat32Array, _rate: int) -> AudioStreamWAV:
	return _wav(samples, true)


func _soft_noise(seconds: float, cutoff: float) -> PackedFloat32Array:
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	var dt := 1.0 / float(RATE)
	var rc := 1.0 / (TAU * cutoff)
	var alpha := dt / (rc + dt)
	for i in n:
		var white := _rng.randf_range(-1.0, 1.0)
		y += alpha * (white - y)
		var edge := 1.0
		if i < 200:
			edge = float(i) / 200.0
		elif i > n - 200:
			edge = float(n - i) / 200.0
		out[i] = y * 0.35 * edge
	return out


func _hum_bed(seconds: float) -> PackedFloat32Array:
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var noise := 0.0
	var dt := 1.0 / float(RATE)
	var alpha := dt / (1.0 / (TAU * 400.0) + dt)
	for i in n:
		var t := float(i) / float(RATE)
		var white := _rng.randf_range(-1.0, 1.0)
		noise += alpha * (white - noise)
		var s := sin(TAU * 60.0 * t) * 0.12
		s += sin(TAU * 120.0 * t) * 0.2
		s += sin(TAU * 240.0 * t) * 0.04
		s += noise * 0.08
		out[i] = s
	return out


func _music_bed(seconds: float) -> PackedFloat32Array:
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	var roots: Array[float] = [46.25, 49.0, 55.0, 51.91, 43.65, 58.27]
	var step := float(n) / float(roots.size())
	for i in n:
		var t := float(i) / float(RATE)
		var idx := mini(int(float(i) / step), roots.size() - 1)
		var f: float = roots[idx]
		var local := float(i) - float(idx) * step
		var k := clampf(local / step, 0.0, 1.0)
		var fade := sin(k * PI)
		fade = fade * fade
		var s := sin(TAU * f * t) * 0.18
		s += sin(TAU * f * 1.498 * t) * 0.08
		s += sin(TAU * (f * 2.01) * t) * 0.035
		s += sin(TAU * 32.7 * t) * 0.045
		var wobble := 0.82 + 0.18 * sin(TAU * 0.11 * t)
		out[i] = s * fade * wobble
	return out


func _tone_bed(seconds: float) -> PackedFloat32Array:
	var n := int(RATE * seconds)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / float(RATE)
		var s := sin(TAU * 55.0 * t) * 0.18
		s += sin(TAU * 82.5 * t) * 0.07
		s += sin(TAU * 110.0 * t) * 0.03
		out[i] = s
	return out


func _burst(dur: float, gain: float, cutoff: float, highpass: bool) -> AudioStreamWAV:
	var n := maxi(int(RATE * dur), 8)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	var dt := 1.0 / float(RATE)
	var rc := 1.0 / (TAU * cutoff)
	var alpha := dt / (rc + dt)
	for i in n:
		var white := _rng.randf_range(-1.0, 1.0)
		var prev := y
		y += alpha * (white - y)
		var sample := (white - prev) if highpass else y
		var env := exp(-float(i) / float(n) * 5.5)
		out[i] = sample * env * gain
	return _wav(out, false)


func _tone(f0: float, f1: float, dur: float, gain: float) -> AudioStreamWAV:
	var n := maxi(int(RATE * dur), 8)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var k := float(i) / float(n)
		var f := lerpf(f0, f1, k)
		phase += TAU * f / float(RATE)
		var env := exp(-k * 6.0)
		out[i] = sin(phase) * env * gain
	return _wav(out, false)


func _concrete_step(crouch: bool) -> AudioStreamWAV:
	var dur := 0.1 if crouch else 0.17
	var n := maxi(int(RATE * dur), 8)
	var out := PackedFloat32Array()
	out.resize(n)
	var body := 0.0
	var grit := 0.0
	var dt := 1.0 / float(RATE)
	var body_a := dt / (1.0 / (TAU * 220.0) + dt)
	var grit_a := dt / (1.0 / (TAU * 650.0) + dt)
	var phase := 0.0
	var thump_f := 86.0 + _rng.randf_range(-8.0, 10.0)
	var gain := 0.4 if crouch else 0.72
	for i in n:
		var white := _rng.randf_range(-1.0, 1.0)
		body += body_a * (white - body)
		grit += grit_a * (white - grit)
		phase += TAU * thump_f * dt
		var k := float(i) / float(n)
		var heel := exp(-k * 6.5)
		var scrape := clampf((k - 0.1) / 0.14, 0.0, 1.0) * exp(-maxf(k - 0.28, 0.0) * 6.0)
		var sample := sin(phase) * heel * 0.78 + body * exp(-k * 3.6) * 0.5
		sample += (white - grit) * scrape * 0.14
		out[i] = sample * gain
	return _wav(out, false)


func _scream_wav() -> AudioStreamWAV:
	var dur := 1.05
	var n := int(RATE * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	var phase2 := 0.0
	var noise := 0.0
	var dt := 1.0 / float(RATE)
	var lp := dt / (1.0 / (TAU * 1400.0) + dt)
	for i in n:
		var k := float(i) / float(n)
		var t := float(i) / float(RATE)
		var f := lerpf(860.0, 210.0, k * k) + sin(t * 41.0) * 55.0 + sin(t * 9.0) * 20.0
		var f2 := f * 1.37 + sin(t * 17.0) * 28.0
		phase += TAU * f * dt
		phase2 += TAU * f2 * dt
		var white := _rng.randf_range(-1.0, 1.0)
		noise += lp * (white - noise)
		var env := pow(sin(clampf(k, 0.0, 1.0) * PI), 0.35)
		var attack := clampf(k / 0.03, 0.0, 1.0)
		var s := sin(phase) * 0.42
		s += sin(phase2) * 0.24
		s += sin(phase * 2.07) * 0.1
		s += (white - noise) * 0.34
		s += sin(TAU * lerpf(92.0, 34.0, k) * t) * 0.38
		s = clampf(s * 1.7, -1.0, 1.0)
		out[i] = s * env * attack * 0.9
	return _wav(out, false)


func _shot_wav() -> AudioStreamWAV:
	var n := int(RATE * 0.22)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var high := 0.0
	var phase := 0.0
	var dt := 1.0 / float(RATE)
	var low_a := dt / (1.0 / (TAU * 160.0) + dt)
	var high_a := dt / (1.0 / (TAU * 3400.0) + dt)
	for i in n:
		var k := float(i) / float(n)
		var white := _rng.randf_range(-1.0, 1.0)
		var prev := high
		low += low_a * (white - low)
		high += high_a * (white - high)
		var crack := white - prev
		phase += TAU * lerpf(240.0, 55.0, k) / float(RATE)
		var crack_env := exp(-k * 22.0)
		var body_env := exp(-k * 7.5)
		var tail := exp(-k * 4.2)
		var sample := crack * crack_env * 1.05 + sin(phase) * body_env * 0.48 + low * tail * 0.28
		out[i] = clampf(sample * 1.25, -1.0, 1.0)
	return _wav(out, false)
