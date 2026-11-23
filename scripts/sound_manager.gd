extends Node

var player: AudioStreamPlayer
var playback: AudioStreamGeneratorPlayback
var sample_rate: float = 22050.0
var master_volume: float = 1.0
var sfx_volume: float = 1.0

var sfx_queue: Array = []

func _ready() -> void:
	player = AudioStreamPlayer.new()
	var generator = AudioStreamGenerator.new()
	generator.mix_rate = sample_rate
	generator.buffer_length = 0.2
	player.stream = generator
	player.bus = "Master"
	add_child(player)
	player.play()
	playback = player.get_stream_playback() as AudioStreamGeneratorPlayback

func _process(_delta: float) -> void:
	if not playback:
		return
	
	var frames_to_fill = playback.get_frames_available()
	if frames_to_fill <= 0:
		return
	
	if sfx_queue.is_empty():
		return
	
	var buffer = PackedVector2Array()
	buffer.resize(frames_to_fill)
	
	for i in range(frames_to_fill):
		var total_sample = 0.0
		var remaining_sounds = []
		
		for sfx in sfx_queue:
			sfx["time"] += 1.0 / sample_rate
			var t: float = sfx["time"]
			var dur: float = sfx["duration"]
			
			if t < dur:
				var s = _generate_sample(sfx, t, dur)
				total_sample += s * sfx["volume"]
				remaining_sounds.append(sfx)
		
		sfx_queue = remaining_sounds
		var vol = master_volume * sfx_volume
		var out = clampf(total_sample * vol * 0.45, -1.0, 1.0)
		buffer[i] = Vector2(out, out)
		
		if sfx_queue.is_empty():
			# Fill rest with zeros
			for j in range(i + 1, frames_to_fill):
				buffer[j] = Vector2.ZERO
			break
	
	playback.push_buffer(buffer)

func _generate_sample(sfx: Dictionary, t: float, dur: float) -> float:
	var stype = sfx["type"]
	var progress = t / dur
	
	match stype:
		"hover":
			# High-tech ratchet sweep + noise click
			var freq = lerpf(800.0, 220.0, progress * progress)
			var env = (1.0 - progress) * (1.0 - progress)
			var wave = sin(t * freq * TAU)
			var noise = (randf() - 0.5) * 0.6
			return (wave * 0.6 + noise * 0.4) * env
			
		"click":
			# Heavy hydraulic pneumatic punch
			var freq = lerpf(180.0, 45.0, progress)
			var env = pow(1.0 - progress, 1.8)
			var sub = sin(t * freq * TAU) * 0.8
			var kick = sin(t * 70.0 * TAU) * 0.5
			var air = (randf() - 0.5) * exp(-progress * 15.0)
			return (sub + kick + air) * env
			
		"rev":
			# Engine rev surge / growl
			var base_freq = lerpf(sfx.get("start_freq", 90.0), sfx.get("target_freq", 240.0), sin(progress * PI))
			var osc1 = sin(t * base_freq * TAU)
			var osc2 = sin(t * (base_freq * 1.5) * TAU) * 0.5
			var osc3 = sin(t * (base_freq * 2.0) * TAU) * 0.3
			var grit = (randf() - 0.5) * 0.15
			var env = sin(progress * PI)
			return (osc1 + osc2 + osc3 + grit) * env
			
		"toggle":
			# Sharp metallic micro-switch
			var freq = 1200.0 if progress < 0.3 else 600.0
			var env = exp(-progress * 25.0)
			var wave = sin(t * freq * TAU)
			var tick = (randf() - 0.5) * 0.8
			return (wave * 0.5 + tick * 0.5) * env
			
		"back":
			# Heavy low clunk
			var freq = lerpf(120.0, 30.0, progress)
			var env = pow(1.0 - progress, 2.5)
			return sin(t * freq * TAU) * env
			
	return 0.0

func play_hover() -> void:
	sfx_queue.append({
		"type": "hover",
		"time": 0.0,
		"duration": 0.08,
		"volume": 0.7
	})

func play_click() -> void:
	sfx_queue.append({
		"type": "click",
		"time": 0.0,
		"duration": 0.18,
		"volume": 1.0
	})

func play_rev(power: float = 1.0) -> void:
	sfx_queue.append({
		"type": "rev",
		"time": 0.0,
		"duration": 0.35,
		"volume": 0.8,
		"start_freq": 80.0,
		"target_freq": 120.0 + power * 180.0
	})

func play_toggle() -> void:
	sfx_queue.append({
		"type": "toggle",
		"time": 0.0,
		"duration": 0.05,
		"volume": 0.6
	})

func play_back() -> void:
	sfx_queue.append({
		"type": "back",
		"time": 0.0,
		"duration": 0.14,
		"volume": 0.85
	})
