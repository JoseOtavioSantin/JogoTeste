extends Node
## Efeitos sonoros (autoload "Sfx"). Não há arquivos de áudio: cada som é
## sintetizado em código na primeira vez que toca (ondas, ruído e envelopes)
## e fica guardado. Sfx.play("hit") toca na tela; Sfx.play_at("hit", pos)
## toca no mundo (some com a distância do jogador).

const RATE := 22050
const POOL := 12

var _cache := {}
var _players: Array[AudioStreamPlayer] = []
var _players_2d: Array[AudioStreamPlayer2D] = []
var _next := 0
var _next_2d := 0
## Evita o mesmo som repetido no mesmo instante (ex.: 10 itens chegando juntos).
var _last_play := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = Settings.BUS_SFX
		add_child(p)
		_players.append(p)
		var p2 := AudioStreamPlayer2D.new()
		p2.bus = Settings.BUS_SFX
		p2.max_distance = 900.0
		p2.attenuation = 1.6
		add_child(p2)
		_players_2d.append(p2)


func play(sound: String, volume_db := 0.0, pitch := 1.0) -> void:
	if not _ok_to_play(sound):
		return
	var p := _players[_next]
	_next = (_next + 1) % POOL
	p.stream = get_stream(sound)
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.play()


func play_at(sound: String, pos: Vector2, volume_db := 0.0, pitch := 1.0) -> void:
	if not _ok_to_play(sound):
		return
	var p := _players_2d[_next_2d]
	_next_2d = (_next_2d + 1) % POOL
	p.stream = get_stream(sound)
	p.global_position = pos
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.93, 1.07)
	p.play()


func _ok_to_play(sound: String) -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var now := Time.get_ticks_msec()
	if now - int(_last_play.get(sound, -1000)) < 45:
		return false
	_last_play[sound] = now
	return true


func get_stream(sound: String) -> AudioStreamWAV:
	if not _cache.has(sound):
		_cache[sound] = _make(sound)
	return _cache[sound]


# =============================================================================
#  Síntese
# =============================================================================

## Receitas: cada som é uma lista de "camadas" somadas.
##   wave: sine/square/saw/tri/noise   f0 -> f1: frequência (Hz) no início/fim
##   dur: segundos   att/rel: ataque/soltura   vol   delay   lp: filtro (0..1, menor = mais abafado)
func _recipe(sound: String) -> Array:
	match sound:
		"ui": return [{"wave": "tri", "f0": 880, "f1": 1100, "dur": 0.06, "vol": 0.35}]
		"ui_back": return [{"wave": "tri", "f0": 700, "f1": 500, "dur": 0.07, "vol": 0.3}]
		"step": return [{"wave": "noise", "dur": 0.05, "vol": 0.18, "lp": 0.08}]
		"mine": return [
			{"wave": "noise", "dur": 0.09, "vol": 0.5, "lp": 0.35},
			{"wave": "square", "f0": 900, "f1": 500, "dur": 0.05, "vol": 0.18}]
		"pickup": return [
			{"wave": "sine", "f0": 660, "f1": 660, "dur": 0.06, "vol": 0.3},
			{"wave": "sine", "f0": 990, "f1": 990, "dur": 0.08, "vol": 0.3, "delay": 0.05}]
		"swing": return [{"wave": "noise", "dur": 0.14, "vol": 0.35, "lp": 0.25, "att": 0.05}]
		"hit": return [
			{"wave": "noise", "dur": 0.08, "vol": 0.55, "lp": 0.4},
			{"wave": "sine", "f0": 180, "f1": 70, "dur": 0.12, "vol": 0.6}]
		"hurt": return [
			{"wave": "square", "f0": 300, "f1": 120, "dur": 0.18, "vol": 0.3, "lp": 0.3},
			{"wave": "noise", "dur": 0.1, "vol": 0.3, "lp": 0.3}]
		"bow": return [
			{"wave": "tri", "f0": 220, "f1": 520, "dur": 0.1, "vol": 0.35},
			{"wave": "noise", "dur": 0.08, "vol": 0.15, "lp": 0.6, "delay": 0.03}]
		"magic": return [
			{"wave": "sine", "f0": 500, "f1": 1300, "dur": 0.25, "vol": 0.28},
			{"wave": "tri", "f0": 750, "f1": 1900, "dur": 0.25, "vol": 0.15}]
		"frost": return [
			{"wave": "noise", "dur": 0.5, "vol": 0.3, "lp": 0.7, "att": 0.05},
			{"wave": "sine", "f0": 1600, "f1": 2400, "dur": 0.4, "vol": 0.12}]
		"slam": return [
			{"wave": "sine", "f0": 120, "f1": 35, "dur": 0.45, "vol": 0.9},
			{"wave": "noise", "dur": 0.3, "vol": 0.5, "lp": 0.15}]
		"dash": return [{"wave": "noise", "dur": 0.2, "vol": 0.35, "lp": 0.5, "att": 0.08}]
		"build": return [
			{"wave": "square", "f0": 200, "f1": 200, "dur": 0.05, "vol": 0.25, "lp": 0.3},
			{"wave": "noise", "dur": 0.06, "vol": 0.35, "lp": 0.2},
			{"wave": "square", "f0": 260, "f1": 260, "dur": 0.05, "vol": 0.25, "lp": 0.3, "delay": 0.09}]
		"remove": return [{"wave": "square", "f0": 300, "f1": 120, "dur": 0.15, "vol": 0.25, "lp": 0.3}]
		"chest": return [
			{"wave": "noise", "dur": 0.12, "vol": 0.3, "lp": 0.2},
			{"wave": "sine", "f0": 523, "f1": 523, "dur": 0.12, "vol": 0.3, "delay": 0.1},
			{"wave": "sine", "f0": 659, "f1": 659, "dur": 0.12, "vol": 0.3, "delay": 0.2},
			{"wave": "sine", "f0": 784, "f1": 784, "dur": 0.25, "vol": 0.3, "delay": 0.3}]
		"levelup": return [
			{"wave": "tri", "f0": 523, "f1": 523, "dur": 0.12, "vol": 0.35},
			{"wave": "tri", "f0": 659, "f1": 659, "dur": 0.12, "vol": 0.35, "delay": 0.1},
			{"wave": "tri", "f0": 784, "f1": 784, "dur": 0.12, "vol": 0.35, "delay": 0.2},
			{"wave": "tri", "f0": 1046, "f1": 1046, "dur": 0.4, "vol": 0.35, "delay": 0.3}]
		"death": return [
			{"wave": "saw", "f0": 400, "f1": 60, "dur": 0.9, "vol": 0.3, "lp": 0.2},
			{"wave": "noise", "dur": 0.4, "vol": 0.2, "lp": 0.1}]
		"enemy_die": return [
			{"wave": "square", "f0": 400, "f1": 90, "dur": 0.25, "vol": 0.25, "lp": 0.25},
			{"wave": "noise", "dur": 0.15, "vol": 0.25, "lp": 0.3}]
		"roar": return [
			{"wave": "saw", "f0": 110, "f1": 70, "dur": 1.1, "vol": 0.45, "lp": 0.12, "att": 0.15},
			{"wave": "noise", "dur": 1.0, "vol": 0.3, "lp": 0.08, "att": 0.2}]
		"portal": return [
			{"wave": "sine", "f0": 200, "f1": 800, "dur": 0.7, "vol": 0.3, "att": 0.2},
			{"wave": "sine", "f0": 300, "f1": 1200, "dur": 0.7, "vol": 0.15, "att": 0.2}]
		"explosion": return [
			{"wave": "noise", "dur": 0.6, "vol": 0.8, "lp": 0.12},
			{"wave": "sine", "f0": 90, "f1": 30, "dur": 0.5, "vol": 0.8}]
		"turret": return [
			{"wave": "square", "f0": 700, "f1": 300, "dur": 0.07, "vol": 0.2, "lp": 0.4},
			{"wave": "noise", "dur": 0.05, "vol": 0.25, "lp": 0.5}]
		"furnace": return [{"wave": "noise", "dur": 0.4, "vol": 0.2, "lp": 0.05, "att": 0.1}]
		"craft": return [
			{"wave": "square", "f0": 1200, "f1": 1200, "dur": 0.04, "vol": 0.2, "lp": 0.5},
			{"wave": "square", "f0": 1200, "f1": 1200, "dur": 0.04, "vol": 0.2, "lp": 0.5, "delay": 0.12},
			{"wave": "tri", "f0": 880, "f1": 1320, "dur": 0.2, "vol": 0.3, "delay": 0.24}]
		"save": return [
			{"wave": "sine", "f0": 784, "f1": 784, "dur": 0.08, "vol": 0.2},
			{"wave": "sine", "f0": 1046, "f1": 1046, "dur": 0.12, "vol": 0.2, "delay": 0.07}]
		"alarm": return [
			{"wave": "square", "f0": 440, "f1": 440, "dur": 0.2, "vol": 0.2, "lp": 0.3},
			{"wave": "square", "f0": 330, "f1": 330, "dur": 0.2, "vol": 0.2, "lp": 0.3, "delay": 0.25},
			{"wave": "square", "f0": 440, "f1": 440, "dur": 0.2, "vol": 0.2, "lp": 0.3, "delay": 0.5}]
		"dodge": return [{"wave": "noise", "dur": 0.16, "vol": 0.28, "lp": 0.35, "att": 0.04}]
		"coin": return [
			{"wave": "square", "f0": 988, "f1": 988, "dur": 0.06, "vol": 0.18, "lp": 0.5},
			{"wave": "square", "f0": 1319, "f1": 1319, "dur": 0.18, "vol": 0.18, "lp": 0.5, "delay": 0.06}]
	return [{"wave": "sine", "f0": 440, "f1": 440, "dur": 0.1, "vol": 0.2}]


func _make(sound: String) -> AudioStreamWAV:
	var layers := _recipe(sound)
	var total := 0.0
	for l: Dictionary in layers:
		total = maxf(total, float(l.get("delay", 0.0)) + float(l["dur"]))
	var n := int(total * RATE) + 1
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(sound)
	for l: Dictionary in layers:
		_render_layer(buf, l, rng)
	return to_wav(buf)


static func _render_layer(buf: PackedFloat32Array, l: Dictionary, rng: RandomNumberGenerator) -> void:
	var wave: String = l["wave"]
	var dur: float = l["dur"]
	var f0: float = l.get("f0", 440.0)
	var f1: float = l.get("f1", f0)
	var vol: float = l.get("vol", 0.5)
	var att: float = l.get("att", 0.005)
	var rel: float = l.get("rel", dur * 0.6)
	var lp: float = l.get("lp", 1.0)
	var start := int(float(l.get("delay", 0.0)) * RATE)
	var count := int(dur * RATE)
	var phase := 0.0
	var prev := 0.0
	for i in count:
		var t := float(i) / RATE
		var k := t / dur
		var f := lerpf(f0, f1, k)
		phase += f / RATE
		var s := 0.0
		match wave:
			"sine": s = sin(phase * TAU)
			"square": s = 1.0 if fmod(phase, 1.0) < 0.5 else -1.0
			"saw": s = fmod(phase, 1.0) * 2.0 - 1.0
			"tri": s = absf(fmod(phase, 1.0) * 4.0 - 2.0) - 1.0
			"noise": s = rng.randf_range(-1.0, 1.0)
		# filtro passa-baixa simples (abafa ruídos e quadradas)
		prev += (s - prev) * lp
		s = prev
		var env := minf(1.0, t / maxf(att, 0.0001))
		var rel_start := dur - rel
		if t > rel_start:
			env *= maxf(0.0, 1.0 - (t - rel_start) / rel)
		var j := start + i
		if j < buf.size():
			buf[j] += s * env * vol


## Amostras -1..1 -> AudioStreamWAV 16 bits mono.
static func to_wav(buf: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = buf.size()
	return w
