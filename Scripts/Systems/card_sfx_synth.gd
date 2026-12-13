class_name CardSfxSynth
extends RefCounted

## Kart ekranı için ses dosyası atanmadığında kullanılan, kodla üretilmiş kısa sesler.
## (SoundLibrary'de card_deal / card_land / card_hover / card_select dizileri doluysa onlar çalar.)

const MIX_RATE: int = 22050

static var _cache: Dictionary = {}


static func deal() -> AudioStreamWAV:
	return _cached(&"deal", _make_deal)


static func land() -> AudioStreamWAV:
	return _cached(&"land", _make_land)


static func hover() -> AudioStreamWAV:
	return _cached(&"hover", _make_hover)


static func select() -> AudioStreamWAV:
	return _cached(&"select", _make_select)


static func _cached(key: StringName, maker: Callable) -> AudioStreamWAV:
	if not _cache.has(key):
		_cache[key] = maker.call()
	return _cache[key] as AudioStreamWAV


## Savrulma: filtre frekansı yükselip alçalan beyaz gürültü ("fşşt").
static func _make_deal() -> AudioStreamWAV:
	var dur: float = 0.22
	var n: int = int(dur * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var lp: float = 0.0
	var lp2: float = 0.0
	for i: int in range(n):
		var t: float = float(i) / float(n)
		var sweep: float = sin(t * PI)
		var coef: float = lerpf(0.04, 0.55, sweep)
		var noise: float = randf_range(-1.0, 1.0)
		lp += (noise - lp) * coef
		lp2 += (lp - lp2) * 0.06
		var band: float = lp - lp2
		var env: float = pow(sweep, 1.6)
		samples[i] = band * env * 1.6
	return _to_wav(samples)


## Sert çarpma: alçalan bas "güm" + kısa kağıt şaklaması.
static func _make_land() -> AudioStreamWAV:
	var dur: float = 0.26
	var n: int = int(dur * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase: float = 0.0
	var lp: float = 0.0
	for i: int in range(n):
		var ts: float = float(i) / float(MIX_RATE)
		var freq: float = lerpf(150.0, 48.0, minf(1.0, ts / 0.12))
		phase += TAU * freq / float(MIX_RATE)
		var thump: float = sin(phase) * exp(-ts * 22.0)
		var noise: float = randf_range(-1.0, 1.0)
		lp += (noise - lp) * 0.35
		var slap: float = lp * exp(-ts * 70.0) * 0.9
		var click: float = noise * exp(-ts * 900.0) * 0.5
		samples[i] = clampf(thump * 0.95 + slap + click, -1.0, 1.0)
	return _to_wav(samples)


## Mouse üzerine gelince: kısa, yumuşak "tık".
static func _make_hover() -> AudioStreamWAV:
	var dur: float = 0.07
	var n: int = int(dur * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase: float = 0.0
	for i: int in range(n):
		var ts: float = float(i) / float(MIX_RATE)
		var freq: float = lerpf(1500.0, 1100.0, ts / dur)
		phase += TAU * freq / float(MIX_RATE)
		samples[i] = sin(phase) * exp(-ts * 60.0) * 0.55
	return _to_wav(samples)


## Seçim: yükselen iki notalı parlak çınlama + hafif savrulma.
static func _make_select() -> AudioStreamWAV:
	var dur: float = 0.55
	var n: int = int(dur * MIX_RATE)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var notes: Array[float] = [523.25, 783.99, 1046.5]
	var starts: Array[float] = [0.0, 0.07, 0.14]
	var lp: float = 0.0
	for i: int in range(n):
		var ts: float = float(i) / float(MIX_RATE)
		var s: float = 0.0
		for k: int in range(notes.size()):
			var lt: float = ts - starts[k]
			if lt < 0.0:
				continue
			var env: float = minf(1.0, lt / 0.006) * exp(-lt * 7.0)
			s += (sin(TAU * notes[k] * lt) + 0.3 * sin(TAU * notes[k] * 2.0 * lt)) * env * 0.28
		lp += (randf_range(-1.0, 1.0) - lp) * 0.25
		s += lp * exp(-ts * 18.0) * 0.35
		samples[i] = clampf(s, -1.0, 1.0)
	return _to_wav(samples)


static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i: int in range(samples.size()):
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav
