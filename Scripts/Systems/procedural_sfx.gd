class_name ProceduralSfx
extends RefCounted

## Projede karşılığı olmayan küçük "juice" sesleri (odun çatlaması, elma alma, katılım çanı)
## çalışma anında sentezlenip önbelleğe alınır. Gerçek ses dosyası eklenirse bu fonksiyonların
## yerine AudioStream export'ları kullanılabilir.

const MIX_RATE: int = 22050

static var _cache: Dictionary = {}


## Tok "tak" + kuru odun çatırtısı (varil/sandık darbesi). heavy=true kırılma anı içindir.
static func get_wood_crack(heavy: bool = false) -> AudioStreamWAV:
	var key: String = "wood_heavy" if heavy else "wood"
	if _cache.has(key):
		return _cache[key] as AudioStreamWAV
	var duration: float = 0.34 if heavy else 0.16
	var count: int = int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7331 if heavy else 1337
	var lp: float = 0.0
	var crackle_timer: int = 0
	var crackle_amp: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(MIX_RATE)
		# Düşük frekanslı tok gövde (aşağı kayan sinüs)
		var thump_freq: float = lerpf(170.0 if heavy else 240.0, 70.0, clampf(t / 0.09, 0.0, 1.0))
		var thump: float = sin(TAU * thump_freq * t) * exp(-t * (16.0 if heavy else 30.0))
		# Filtrelenmiş gürültü (odun lifi)
		var noise: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, noise, 0.32)
		var body_noise: float = lp * exp(-t * (11.0 if heavy else 26.0))
		# Rastgele çıtırtılar
		crackle_timer -= 1
		if crackle_timer <= 0:
			crackle_timer = rng.randi_range(160, 900 if heavy else 520)
			crackle_amp = rng.randf_range(0.35, 0.9) * exp(-t * 7.0)
		var crackle: float = noise * crackle_amp
		crackle_amp *= 0.93
		samples[i] = thump * 0.85 + body_noise * 0.55 + crackle * 0.45
	var stream: AudioStreamWAV = _build_stream(samples, 0.9)
	_cache[key] = stream
	return stream


## Yumuşak "pop" + yükselen tını (elma/ganimet alma).
static func get_pickup_pop() -> AudioStreamWAV:
	if _cache.has("pop"):
		return _cache["pop"] as AudioStreamWAV
	var duration: float = 0.22
	var count: int = int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase: float = 0.0
	for i: int in range(count):
		var t: float = float(i) / float(MIX_RATE)
		var freq: float = lerpf(520.0, 1180.0, clampf(t / 0.12, 0.0, 1.0))
		phase += TAU * freq / float(MIX_RATE)
		var env: float = minf(1.0, t / 0.008) * exp(-t * 15.0)
		samples[i] = (sin(phase) * 0.8 + sin(phase * 2.0) * 0.18) * env
	var stream: AudioStreamWAV = _build_stream(samples, 0.75)
	_cache["pop"] = stream
	return stream


## İki notalı parlak çan (oyuncuya asker katıldığında altın parlama anı).
static func get_recruit_chime() -> AudioStreamWAV:
	if _cache.has("chime"):
		return _cache["chime"] as AudioStreamWAV
	var duration: float = 0.62
	var count: int = int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var notes: Array[float] = [987.77, 1318.51]  # B5 -> E6
	var note_start: Array[float] = [0.0, 0.085]
	for i: int in range(count):
		var t: float = float(i) / float(MIX_RATE)
		var v: float = 0.0
		for n: int in range(notes.size()):
			var lt: float = t - note_start[n]
			if lt < 0.0:
				continue
			var env: float = minf(1.0, lt / 0.004) * exp(-lt * 6.5)
			var f: float = notes[n]
			v += (sin(TAU * f * lt) + sin(TAU * f * 2.0 * lt) * 0.28 + sin(TAU * f * 3.01 * lt) * 0.09) * env
		samples[i] = v * 0.42
	var stream: AudioStreamWAV = _build_stream(samples, 0.8)
	_cache["chime"] = stream
	return stream


## Hissetme modu: boğuk, derin "lub-dub" kalp atışı.
static func get_sense_heartbeat() -> AudioStreamWAV:
	if _cache.has("sense_heart"):
		return _cache["sense_heart"] as AudioStreamWAV
	var duration: float = 0.62
	var count: int = int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var beats: Array[float] = [0.0, 0.19]
	var amps: Array[float] = [1.0, 0.68]
	for i: int in range(count):
		var t: float = float(i) / float(MIX_RATE)
		var v: float = 0.0
		for b: int in range(beats.size()):
			var lt: float = t - beats[b]
			if lt < 0.0:
				continue
			var f: float = lerpf(72.0, 44.0, clampf(lt / 0.12, 0.0, 1.0))
			var env: float = minf(1.0, lt / 0.006) * exp(-lt * 17.0)
			# Küçük hoparlörlerde de duyulsun diye hafif üst harmonik
			v += (sin(TAU * f * lt) + sin(TAU * f * 2.0 * lt) * 0.32) * env * amps[b]
		samples[i] = v
	var stream: AudioStreamWAV = _build_stream(samples, 0.85)
	_cache["sense_heart"] = stream
	return stream


## Hissetme modu: içe çekilen hava (swell) + uzaklara yayılan yumuşak sonar tınısı ve yankısı.
static func get_sense_sonar() -> AudioStreamWAV:
	if _cache.has("sense_sonar"):
		return _cache["sense_sonar"] as AudioStreamWAV
	var duration: float = 1.9
	var count: int = int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var lp: float = 0.0
	var lp2: float = 0.0
	var swell_end: float = 0.26
	for i: int in range(count):
		var t: float = float(i) / float(MIX_RATE)
		# Hava emişi: yükselip aniden kesilen filtreli gürültü
		var noise: float = rng.randf_range(-1.0, 1.0)
		var cutoff: float = lerpf(0.04, 0.22, clampf(t / swell_end, 0.0, 1.0))
		lp = lerpf(lp, noise, cutoff)
		lp2 = lerpf(lp2, lp, cutoff)
		var swell_env: float = pow(clampf(t / swell_end, 0.0, 1.0), 2.2) * (1.0 if t < swell_end else exp(-(t - swell_end) * 22.0))
		var v: float = lp2 * swell_env * 0.9
		# Sonar tınısı + iki yankı
		var echoes: Array[float] = [0.0, 0.33, 0.66]
		var echo_amp: Array[float] = [1.0, 0.36, 0.14]
		for e: int in range(echoes.size()):
			var lt: float = t - swell_end - echoes[e]
			if lt < 0.0:
				continue
			var env: float = minf(1.0, lt / 0.01) * exp(-lt * 3.2)
			var f: float = 660.0 * (1.0 - 0.015 * float(e))
			var tone: float = sin(TAU * f * lt) * 0.75 + sin(TAU * f * 1.502 * lt) * 0.22 + sin(TAU * (f * 0.5) * lt) * 0.3
			v += tone * env * echo_amp[e] * 0.55
		samples[i] = v
	var stream: AudioStreamWAV = _build_stream(samples, 0.8)
	_cache["sense_sonar"] = stream
	return stream


## Hissetme modu: tehdit bulunduğunda kısa, cam gibi "ting".
static func get_sense_ping() -> AudioStreamWAV:
	if _cache.has("sense_ping"):
		return _cache["sense_ping"] as AudioStreamWAV
	var duration: float = 0.5
	var count: int = int(duration * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i: int in range(count):
		var t: float = float(i) / float(MIX_RATE)
		var env: float = minf(1.0, t / 0.003) * exp(-t * 8.5)
		var f: float = 1318.51
		samples[i] = (sin(TAU * f * t) + sin(TAU * f * 2.76 * t) * 0.18 * exp(-t * 20.0) + sin(TAU * f * 0.5 * t) * 0.25) * env
	var stream: AudioStreamWAV = _build_stream(samples, 0.7)
	_cache["sense_ping"] = stream
	return stream


static func _build_stream(samples: PackedFloat32Array, peak: float) -> AudioStreamWAV:
	var max_abs: float = 0.0001
	for s: float in samples:
		max_abs = maxf(max_abs, absf(s))
	var gain: float = peak / max_abs
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i: int in range(samples.size()):
		var v: int = clampi(int(samples[i] * gain * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, v)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream


## AudioManager üzerinden konumsal çalma (yoksa sessizce atlar).
static func play_at(stream: AudioStream, world_pos: Vector3, vol_db: float = -4.0, pitch_variation: float = 0.08) -> void:
	if stream == null or not is_instance_valid(AudioManager):
		return
	var base_db: float = float(AudioManager.get("sfx_volume_db")) if AudioManager.get("sfx_volume_db") != null else 0.0
	var pitch: float = randf_range(1.0 - pitch_variation, 1.0 + pitch_variation)
	AudioManager.play_3d_stream(stream, world_pos, base_db + vol_db, pitch, 30.0, 6.0, maxf(3.0, base_db + vol_db + 3.0))


## AudioManager üzerinden konumsuz (UI) çalma.
static func play_ui(stream: AudioStream, vol_db: float = -4.0, pitch_variation: float = 0.0) -> void:
	if stream == null or not is_instance_valid(AudioManager):
		return
	var base_db: float = float(AudioManager.get("sfx_volume_db")) if AudioManager.get("sfx_volume_db") != null else 0.0
	AudioManager.call("_play_2d_sfx", stream, base_db + vol_db, pitch_variation)
