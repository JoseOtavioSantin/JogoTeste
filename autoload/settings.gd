class_name Settings
extends RefCounted
## Opções do jogador (volume, tela, efeitos), guardadas em user://opcoes.cfg.
## Valem para todos os mundos. Game chama apply() ao abrir o jogo.

const PATH := "user://opcoes.cfg"
const BUS_MUSIC := "Musica"
const BUS_SFX := "Efeitos"

const DEFAULTS := {
	"volume_geral": 0.8,
	"volume_musica": 0.6,
	"volume_efeitos": 0.8,
	"tela_cheia": false,
	"vsync": true,
	"tremor_tela": true, ## a tela treme ao levar/dar golpes fortes
	"numeros_dano": true, ## números de dano em cima dos alvos
	"modo_leve": false, ## PCs fracos: sem luzes dinâmicas nem partículas
	"nome_rede": "Explorador", ## nome ao entrar no jogo de um amigo
	"ultimo_ip": "",
	"sexo": "m",
	"cor_roupa": 0,
}

static var values := DEFAULTS.duplicate()


static func get_value(key: String) -> Variant:
	return values.get(key, DEFAULTS.get(key))


static func set_value(key: String, v: Variant) -> void:
	values[key] = v
	apply()
	save()


static func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for k in DEFAULTS:
			values[k] = cfg.get_value("opcoes", k, DEFAULTS[k])
	_ensure_buses()
	apply()


static func save() -> void:
	var cfg := ConfigFile.new()
	for k in values:
		cfg.set_value("opcoes", k, values[k])
	cfg.save(PATH)


static func apply() -> void:
	_ensure_buses()
	_set_bus_volume("Master", float(get_value("volume_geral")))
	_set_bus_volume(BUS_MUSIC, float(get_value("volume_musica")))
	_set_bus_volume(BUS_SFX, float(get_value("volume_efeitos")))
	if DisplayServer.get_name() == "headless":
		return
	var full: bool = get_value("tela_cheia")
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode and not (not full and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MAXIMIZED):
		DisplayServer.window_set_mode(mode)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if get_value("vsync") else DisplayServer.VSYNC_DISABLED)


## Barramentos de áudio "Musica" e "Efeitos" (criados em código).
static func _ensure_buses() -> void:
	for bus in [BUS_MUSIC, BUS_SFX]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")


static func _set_bus_volume(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, v <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))
