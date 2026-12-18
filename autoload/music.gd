extends Node
## Música ambiente (autoload "Music"), sintetizada em código: cada "clima"
## é um loop de acordes suaves + baixo + arpejo, gerado numa thread na primeira
## vez e guardado em user://musica. Trocar de clima faz uma transição suave.
##   Music.set_mood("planalto" | "caverna" | "masmorra" | "chefe" | "noite" | "menu" | "")

const RATE := 22050
const VERSION := 1
const DIR := "user://musica"
const FADE := 2.0

## Climas: tom (nota MIDI da tônica), escala, andamento, acordes (graus) e timbre.
const MOODS := {
	"menu": {"root": 50, "minor": true, "bpm": 70, "chords": [0, 5, 3, 4], "arp": true, "seed": 1},
	"planalto": {"root": 55, "minor": false, "bpm": 84, "chords": [0, 4, 5, 3], "arp": true, "seed": 2},
	"noite": {"root": 52, "minor": true, "bpm": 66, "chords": [0, 3, 5, 4], "arp": false, "seed": 3},
	"caverna": {"root": 45, "minor": true, "bpm": 60, "chords": [0, 5, 0, 6], "arp": false, "seed": 4},
	"masmorra": {"root": 47, "minor": true, "bpm": 72, "chords": [0, 5, 6, 4], "arp": true, "seed": 5},
	"chefe": {"root": 45, "minor": true, "bpm": 132, "chords": [0, 0, 5, 6], "arp": true, "drums": true, "seed": 6},
}

var _a := AudioStreamPlayer.new()
var _b := AudioStreamPlayer.new()
var _mood := ""
var _streams := {}
var _pending := {} # clima -> id da tarefa na WorkerThreadPool
var _results := {} # clima -> PackedFloat32Array (preenchido pela thread)
var _mutex := Mutex.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for p in [_a, _b]:
		p.bus = Settings.BUS_MUSIC
		p.volume_db = -80.0
		add_child(p)


func set_mood(mood: String) -> void:
	if mood == _mood:
		return
	_mood = mood
	if mood != "" and not _streams.has(mood):
		_request(mood)
	_switch()


func _process(delta: float) -> void:
	# Faixas que a thread terminou viram AudioStreamWAV.
	if not _pending.is_empty():
		_mutex.lock()
		var done := _results.duplicate()
		_results.clear()
		_mutex.unlock()
		for m in done:
			WorkerThreadPool.wait_for_task_completion(_pending[m])
			_pending.erase(m)
			var w := Sfx.to_wav(done[m], true)
			w.save_to_wav(_cache_path(m))
			_streams[m] = w
			if m == _mood:
				_switch()
	# Transição: o tocador "da vez" sobe, o outro desce.
	var target := -12.0
	_a.volume_db = move_toward(_a.volume_db, target if _a.has_meta("on") else -80.0, delta * 40.0 / FADE)
	_b.volume_db = move_toward(_b.volume_db, target if _b.has_meta("on") else -80.0, delta * 40.0 / FADE)
	for p in [_a, _b]:
		if not p.has_meta("on") and p.volume_db <= -79.0 and p.playing:
			p.stop()


func _switch() -> void:
	var cur: AudioStreamPlayer = _a if _a.has_meta("on") else _b
	var nxt: AudioStreamPlayer = _b if cur == _a else _a
	if _mood == "" or not _streams.has(_mood):
		if cur.has_meta("on"):
			cur.remove_meta("on")
		return
	if cur.has_meta("on") and cur.stream == _streams[_mood]:
		return
	if cur.has_meta("on"):
		cur.remove_meta("on")
	nxt.stream = _streams[_mood]
	nxt.set_meta("on", true)
	nxt.volume_db = -60.0
	nxt.play()


func _cache_path(mood: String) -> String:
	return "%s/%s_v%d.wav" % [DIR, mood, VERSION]


func _request(mood: String) -> void:
	if _pending.has(mood) or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var path := _cache_path(mood)
	if FileAccess.file_exists(path):
		var w := AudioStreamWAV.load_from_file(path)
		if w:
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_begin = 0
			w.loop_end = w.data.size() / 2
			_streams[mood] = w
			return
	var info: Dictionary = MOODS.get(mood, MOODS["menu"])
	_pending[mood] = WorkerThreadPool.add_task(func() -> void:
		var buf := Music.compose(info)
		_mutex.lock()
		_results[mood] = buf
		_mutex.unlock())


# =============================================================================
#  Composição (roda numa thread: só matemática, nada de Node)
# =============================================================================

static func _freq(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


static func compose(info: Dictionary) -> PackedFloat32Array:
	var scale: Array = [0, 2, 3, 5, 7, 8, 10] if info["minor"] else [0, 2, 4, 5, 7, 9, 11]
	var bpm: float = info["bpm"]
	var beat := 60.0 / bpm
	var chords: Array = info["chords"]
	var bars := chords.size() * 2
	var bar_len := beat * 4.0
	var n := int(bars * bar_len * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = info["seed"]
	var root: int = info["root"]
	for bar in bars:
		var deg: int = chords[bar % chords.size()]
		var t0 := bar * bar_len
		# Notas do acorde (tríade na escala)
		var notes: Array[float] = []
		for k in [0, 2, 4]:
			var idx: int = deg + k
			notes.append(root + scale[idx % 7] + 12 * (idx / 7))
		# Pad: as 3 notas, longas e abafadas
		for m in notes:
			_note(buf, t0, bar_len * 1.02, _freq(m), 0.07, "pad")
		# Baixo: tônica do acorde, uma oitava abaixo, nos tempos 1 e 3
		for b in [0, 2]:
			_note(buf, t0 + b * beat, beat * 1.8, _freq(notes[0] - 12), 0.16, "bass")
		# Arpejo: colcheias sobre o acorde
		if info["arp"]:
			for s in 8:
				if rng.randf() < 0.25:
					continue
				var m2: float = notes[[0, 1, 2, 1, 2, 0, 1, 2][s]] + 12
				_note(buf, t0 + s * beat * 0.5, beat * 0.45, _freq(m2), 0.07, "pluck")
		# Percussão (luta com o chefe): bumbo + chimbal
		if info.get("drums", false):
			for b in 4:
				_kick(buf, t0 + b * beat)
				_hat(buf, t0 + (b + 0.5) * beat, rng)
	# Normaliza e suaviza as pontas do loop
	var peak := 0.001
	for v in buf:
		peak = maxf(peak, absf(v))
	var g := 0.8 / peak
	for i in n:
		buf[i] *= g
	return buf


static func _note(buf: PackedFloat32Array, t0: float, dur: float, f: float, vol: float, kind: String) -> void:
	var start := int(t0 * RATE)
	var count := int(dur * RATE)
	var phase := 0.0
	var phase2 := 0.0
	var lp := 0.0
	for i in count:
		var j := (start + i) % buf.size() # passa do fim: volta ao começo (loop sem emenda)
		var t := float(i) / RATE
		var env := 0.0
		var s := 0.0
		phase += f / RATE
		match kind:
			"pad":
				phase2 += f * 1.006 / RATE
				s = (fmod(phase, 1.0) * 2.0 - 1.0) * 0.5 + (fmod(phase2, 1.0) * 2.0 - 1.0) * 0.5
				lp += (s - lp) * 0.04
				s = lp
				env = minf(1.0, t / 0.6) * minf(1.0, (dur - t) / 0.6)
			"bass":
				s = sin(phase * TAU) + 0.3 * sin(phase * TAU * 2.0)
				env = minf(1.0, t / 0.01) * exp(-t * 2.2)
			"pluck":
				s = absf(fmod(phase, 1.0) * 4.0 - 2.0) - 1.0
				env = minf(1.0, t / 0.005) * exp(-t * 7.0)
		buf[j] += s * env * vol


static func _kick(buf: PackedFloat32Array, t0: float) -> void:
	var start := int(t0 * RATE)
	var phase := 0.0
	for i in int(0.25 * RATE):
		var t := float(i) / RATE
		phase += lerpf(140.0, 40.0, minf(1.0, t / 0.12)) / RATE
		buf[(start + i) % buf.size()] += sin(phase * TAU) * exp(-t * 14.0) * 0.5


static func _hat(buf: PackedFloat32Array, t0: float, rng: RandomNumberGenerator) -> void:
	var start := int(t0 * RATE)
	var prev := 0.0
	for i in int(0.05 * RATE):
		var t := float(i) / RATE
		var s := rng.randf_range(-1.0, 1.0)
		var hp := s - prev
		prev = s
		buf[(start + i) % buf.size()] += hp * exp(-t * 60.0) * 0.08
