extends RefCounted
## Placeholder sounds, made in code so there are no audio files to import.
## A file at assets/placeholder/placeholder_sound_<name>.wav wins over the
## recipe of the same name, so real sounds can replace these one at a time.
##
## A recipe is a list of layers mixed together. Each layer:
##   wave    "sine", "square", "saw" or "noise"
##   from,to pitch in Hz at the start and the end (noise: how fast it changes, lower is duller)
##   len     seconds
##   at      seconds before the layer starts (default 0)
##   vol     loudness 0..1 (default 1)
##   attack  seconds of fade-in (default 0.005); the rest fades out
##   curve   shape of the fade-out, higher dies away sooner (default 2)

const RATE := 22050
const FILE_PATTERN := "res://assets/placeholder/placeholder_sound_%s.wav"

const RECIPES := {
	"click": [{"wave": "sine", "from": 900, "to": 700, "len": 0.04, "vol": 0.5}],
	"error": [{"wave": "square", "from": 160, "to": 120, "len": 0.16, "vol": 0.35}],
	"build": [{"wave": "noise", "from": 900, "to": 300, "len": 0.09, "vol": 0.7}, {"wave": "sine", "from": 190, "to": 90, "len": 0.14, "vol": 0.9}],
	"sell": [{"wave": "sine", "from": 1300, "to": 1300, "len": 0.07, "vol": 0.4}, {"wave": "sine", "from": 1750, "to": 1750, "len": 0.16, "at": 0.06, "vol": 0.4}],
	"upgrade": [{"wave": "sine", "from": 520, "to": 520, "len": 0.09, "vol": 0.4}, {"wave": "sine", "from": 660, "to": 660, "len": 0.09, "at": 0.08, "vol": 0.4},
			{"wave": "sine", "from": 880, "to": 880, "len": 0.22, "at": 0.16, "vol": 0.45}],
	"repair": [{"wave": "noise", "from": 2500, "to": 1500, "len": 0.04, "vol": 0.5}, {"wave": "sine", "from": 420, "to": 380, "len": 0.08, "vol": 0.5},
			{"wave": "noise", "from": 2500, "to": 1500, "len": 0.04, "at": 0.13, "vol": 0.5}, {"wave": "sine", "from": 420, "to": 380, "len": 0.08, "at": 0.13, "vol": 0.5}],
	"arrow": [{"wave": "noise", "from": 5000, "to": 1500, "len": 0.07, "vol": 0.3, "attack": 0.02}],
	"bolt": [{"wave": "noise", "from": 3000, "to": 500, "len": 0.16, "vol": 0.5, "attack": 0.01}, {"wave": "sine", "from": 140, "to": 60, "len": 0.14, "vol": 0.7}],
	"mortar": [{"wave": "noise", "from": 700, "to": 60, "len": 0.5, "vol": 0.9}, {"wave": "sine", "from": 90, "to": 35, "len": 0.45, "vol": 1.0}],
	"fire": [{"wave": "noise", "from": 1800, "to": 500, "len": 0.35, "vol": 0.45, "attack": 0.08, "curve": 1.2}],
	"spikes": [{"wave": "noise", "from": 6000, "to": 2500, "len": 0.05, "vol": 0.4}, {"wave": "square", "from": 1400, "to": 900, "len": 0.04, "vol": 0.15}],
	"snare": [{"wave": "saw", "from": 300, "to": 900, "len": 0.07, "vol": 0.3}, {"wave": "noise", "from": 3000, "to": 1000, "len": 0.05, "at": 0.06, "vol": 0.4}],
	"hit": [{"wave": "noise", "from": 1200, "to": 300, "len": 0.08, "vol": 0.5}, {"wave": "sine", "from": 150, "to": 70, "len": 0.09, "vol": 0.6}],
	"death": [{"wave": "saw", "from": 260, "to": 90, "len": 0.16, "vol": 0.3}, {"wave": "noise", "from": 900, "to": 300, "len": 0.08, "vol": 0.25}],
	"combo": [{"wave": "sine", "from": 1050, "to": 1050, "len": 0.06, "vol": 0.35}, {"wave": "sine", "from": 1400, "to": 1400, "len": 0.06, "at": 0.05, "vol": 0.35},
			{"wave": "sine", "from": 2100, "to": 2100, "len": 0.16, "at": 0.1, "vol": 0.3}],
	"collapse": [{"wave": "noise", "from": 1500, "to": 100, "len": 0.4, "vol": 0.8}, {"wave": "sine", "from": 110, "to": 40, "len": 0.3, "vol": 0.7}],
	"keep_hit": [{"wave": "sine", "from": 110, "to": 55, "len": 0.5, "vol": 1.0}, {"wave": "square", "from": 220, "to": 180, "len": 0.25, "vol": 0.25}, {"wave": "noise", "from": 500, "to": 100, "len": 0.25, "vol": 0.5}],
	"horn": [{"wave": "saw", "from": 147, "to": 147, "len": 0.9, "vol": 0.4, "attack": 0.12, "curve": 0.8}, {"wave": "saw", "from": 220, "to": 220, "len": 0.9, "vol": 0.3, "attack": 0.15, "curve": 0.8},
			{"wave": "sine", "from": 73, "to": 73, "len": 0.9, "vol": 0.5, "attack": 0.1, "curve": 0.8}],
	"cleared": [{"wave": "sine", "from": 392, "to": 392, "len": 0.16, "vol": 0.4}, {"wave": "sine", "from": 523, "to": 523, "len": 0.16, "at": 0.14, "vol": 0.4},
			{"wave": "sine", "from": 659, "to": 659, "len": 0.4, "at": 0.28, "vol": 0.45, "curve": 1.2}],
	"victory": [{"wave": "saw", "from": 392, "to": 392, "len": 0.22, "vol": 0.3}, {"wave": "saw", "from": 523, "to": 523, "len": 0.22, "at": 0.2, "vol": 0.3},
			{"wave": "saw", "from": 659, "to": 659, "len": 0.22, "at": 0.4, "vol": 0.3}, {"wave": "saw", "from": 784, "to": 784, "len": 0.9, "at": 0.6, "vol": 0.35, "curve": 1.0},
			{"wave": "sine", "from": 196, "to": 196, "len": 1.5, "vol": 0.4, "curve": 0.8}],
	"defeat": [{"wave": "saw", "from": 220, "to": 208, "len": 0.5, "vol": 0.35, "curve": 1.0}, {"wave": "saw", "from": 175, "to": 165, "len": 0.5, "at": 0.45, "vol": 0.35, "curve": 1.0},
			{"wave": "saw", "from": 131, "to": 98, "len": 1.2, "at": 0.9, "vol": 0.4, "curve": 0.9}, {"wave": "noise", "from": 300, "to": 60, "len": 1.4, "at": 0.9, "vol": 0.4}],
}

static var _cache := {}


static func names() -> Array:
	return RECIPES.keys()


## The stream for a sound name, or null when there is neither file nor recipe.
static func find(sound_name: String) -> AudioStream:
	if not _cache.has(sound_name):
		var stream: AudioStream = null
		var file_path := FILE_PATTERN % sound_name
		if FileAccess.file_exists(file_path):
			stream = AudioStreamWAV.load_from_file(file_path)
		if stream == null and RECIPES.has(sound_name):
			stream = render(RECIPES[sound_name], hash(sound_name))
		_cache[sound_name] = stream
	return _cache[sound_name]


static func render(layers: Array, noise_seed: int = 1) -> AudioStreamWAV:
	var seconds := 0.0
	for layer: Dictionary in layers:
		seconds = maxf(seconds, float(layer.get("at", 0.0)) + float(layer.len))
	var samples := PackedFloat32Array()
	samples.resize(int(seconds * RATE) + 1)
	var rng := RandomNumberGenerator.new()
	rng.seed = noise_seed
	for layer: Dictionary in layers:
		var count := int(float(layer.len) * RATE)
		var first := int(float(layer.get("at", 0.0)) * RATE)
		var volume := float(layer.get("vol", 1.0))
		var attack := maxf(float(layer.get("attack", 0.005)), 0.0005)
		var curve := float(layer.get("curve", 2.0))
		var shape: String = layer.get("wave", "sine")
		var phase := 0.0
		var held := 0.0
		var smooth := 0.0
		for i in count:
			var along := float(i) / count
			var pitch := lerpf(float(layer.from), float(layer.to), along)
			var value := 0.0
			match shape:
				"noise":
					# White noise through a one-pole low-pass that follows the pitch.
					held = rng.randf_range(-1.0, 1.0)
					smooth += (held - smooth) * clampf(pitch / (RATE * 0.5), 0.01, 1.0)
					value = smooth * 1.6
				"square":
					value = 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
				"saw":
					value = fmod(phase, 1.0) * 2.0 - 1.0
				_:
					value = sin(phase * TAU)
			phase += pitch / RATE
			var time := float(i) / RATE
			var loudness := minf(time / attack, 1.0) * pow(1.0 - along, curve)
			samples[first + i] += value * loudness * volume
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = bytes
	return stream
