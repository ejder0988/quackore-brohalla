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
