extends Node
## Procedural footsteps, breath, room tone, and gun sounds. No imported files.

const RATE := 22050

var _breath: AudioStreamPlayer
var _drone: AudioStreamPlayer
var _room: AudioStreamPlayer
var _drip: AudioStreamPlayer3D
var _knock: AudioStreamPlayer3D
var _sfx: AudioStreamPlayer
var _started := false
var _drip_in := 1.6
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("audio")
	_rng.randomize()
	_sfx = AudioStreamPlayer.new()
	_sfx.bus = "Master"
	add_child(_sfx)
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
	_drip = AudioStreamPlayer3D.new()
	_drip.position = Vector3(0.35, 2.35, -11.5)
	_drip.unit_size = 2.0
	_drip.max_distance = 28.0
	add_child(_drip)
	_knock = AudioStreamPlayer3D.new()
	_knock.unit_size = 1.4
	_knock.max_distance = 18.0
	add_child(_knock)


func start() -> void:
	if _started:
		return
	_started = true
	_breath.play()
	_drone.play()
	_room.play()


func _process(delta: float) -> void:
	if not _started:
		return
	_drip_in -= delta
	if _drip_in <= 0.0:
		_drip.stream = _burst(0.045, 0.22, 2400.0, true)
		_drip.play()
		_drip_in = 2.6 + _rng.randf() * 5.4


func set_breath(exert: float) -> void:
	if not _started:
		return
	var gain := 0.02 + exert * 0.09
	_breath.volume_db = linear_to_db(clampf(gain, 0.0008, 0.2))


func foot(crouch: bool) -> void:
	_play(_concrete_step(crouch))


func land() -> void:
	_play(_concrete_step(false))


func shot() -> void:
	_play(_shot_wav())


func empty() -> void:
	_play(_burst(0.03, 0.2, 2400.0, true))


func interact() -> void:
	_play(_tone(740.0, 540.0, 0.045, 0.05))


func cut() -> void:
	_play(_tone(140.0, 48.0, 0.18, 0.28))
	_play(_burst(0.05, 0.22, 1800.0, true))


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
	var dur := 0.03 if crouch else 0.042
	var n := maxi(int(RATE * dur), 8)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var high := 0.0
	var dt := 1.0 / float(RATE)
	var low_a := dt / (1.0 / (TAU * 420.0) + dt)
	var high_a := dt / (1.0 / (TAU * 2800.0) + dt)
	var ring := 0.0
	var ring_f := 1450.0 + _rng.randf_range(-180.0, 220.0)
	var gain := 0.22 if crouch else 0.42
	for i in n:
		var white := _rng.randf_range(-1.0, 1.0)
		var prev_h := high
		low += low_a * (white - low)
		high += high_a * (white - high)
		var click := white - prev_h
		ring += TAU * ring_f * dt
		var k := float(i) / float(n)
		var click_env := exp(-k * 18.0)
		var ring_env := exp(-k * 9.0)
		var body_env := exp(-k * 7.0)
		out[i] = (click * click_env * 0.85 + sin(ring) * ring_env * 0.22 + low * body_env * 0.18) * gain
	return _wav(out, false)


func _shot_wav() -> AudioStreamWAV:
	var n := int(RATE * 0.11)
	var out := PackedFloat32Array()
	out.resize(n)
	var low := 0.0
	var high := 0.0
	var phase := 0.0
	var dt := 1.0 / float(RATE)
	var low_a := dt / (1.0 / (TAU * 180.0) + dt)
	var high_a := dt / (1.0 / (TAU * 3200.0) + dt)
	for i in n:
		var k := float(i) / float(n)
		var white := _rng.randf_range(-1.0, 1.0)
		var prev := high
		low += low_a * (white - low)
		high += high_a * (white - high)
		var crack := white - prev
		phase += TAU * lerpf(210.0, 70.0, k) / float(RATE)
		var crack_env := exp(-k * 28.0)
		var body_env := exp(-k * 10.0)
		var sample := crack * crack_env * 1.15 + sin(phase) * body_env * 0.55 + low * body_env * 0.2
		out[i] = clampf(sample * 1.35, -1.0, 1.0)
	return _wav(out, false)
