extends Node
## Estado global da partida (autoload "Game").
## Guarda a seed e tudo o que NÃO pode ser regerado a partir dela:
##  - "changes": alterações feitas pelos jogadores no terreno (ex.: minério esgotado).
##  - "revealed": quais tiles já foram descobertos (névoa de guerra).
## Esses dados sobrevivem quando um chunk é descarregado, e no multiplayer
## serão exatamente o que o host envia para quem entra na partida.

## Emitido quando um tile muda (para o renderizador redesenhar só aquele tile).
signal tile_changed(tile: Vector2i)
## Modo criativo ligado/desligado (F9).
signal creative_changed
## O jogo foi salvo (no slot indicado).
signal saved(slot: int)
## Aviso grande no meio da tela (subiu de nível, Despertar, jogo salvo...).
signal notice(text: String, color: Color)
## Pedido de tremor de tela (a câmera escuta).
signal shake_requested(amount: float)

## Modo criativo (para testes): construir de graça e sem limite de alcance.
## Liga com F9 no jogo ou pela linha de comando: godot -- --criativo
var creative := false:
	set(v):
		creative = v
		creative_changed.emit()

var world_seed: int = 0
## Slot do save deste mundo (-1 = não salva: testes, F6).
var save_slot := -1
## Segundos jogados neste mundo.
var play_time := 0.0
## Estado salvo de outros sistemas (masmorras, Despertar, pesquisa...): cada um
## guarda o seu numa chave própria. Vai inteiro para o save.
var world_state := {}
const AUTOSAVE_SECONDS := 300.0
var _autosave_acc := 0.0
var world_gen: WorldGen
## Entradas de masmorra (vêm da seed).
var dungeons: DungeonSites

## tile (coordenada global) -> {"ground": int, "ore": int, "feature": int}
var changes: Dictionary[Vector2i, Dictionary] = {}

## coordenada do chunk -> PackedByteArray(32*32) com 1 = revelado
var revealed: Dictionary[Vector2i, PackedByteArray] = {}

## tile de jazida -> quantos itens já foram tirados dele (esgota em ORE_INFO.amount)
var ore_mined: Dictionary[Vector2i, int] = {}

## peer_id -> estado do jogador (host é o dono; clientes recebem cópias)
var players: Dictionary[int, PlayerState] = {}
## id deste computador na rede (1 = host / jogo solo)
var local_peer_id := 1
## Algum menu (ex.: inventário) está aberto: o jogador não minera nem anda.
var ui_blocking := false
## Uma construção está escolhida no menu: o clique esquerdo constrói (não minera).
var build_tool_active := false

## Dados do mundo carregado (definido pela cena principal).
var chunks: ChunkManager

## Construções, esteiras e estoque do núcleo (Etapa 3).
var sim: Simulation
## Nó com Y-sort do mundo (torres e efeitos põem coisas aqui). main.gd define.
var world_root: Node2D

## Acampamento inicial: 5x5 a partir deste tile (centro em 0,0 = ponto de pouso).
const CORE_ORIGIN := Vector2i(-2, -2) # acampamento 5x5: tiles -2..2
## Onde os jogadores nascem e renascem: logo na frente do núcleo.
const SPAWN_TILE := Vector2i(0, 4)
## Estoque inicial do núcleo: dá para as primeiras esteiras e brocas.
const START_STORAGE := {Defs.Item.MINERIO_COBRE: 40, Defs.Item.MINERIO_FERRO: 15}

var _processor := CommandProcessor.new()


func _ready() -> void:
	_setup_input()
	Settings.load_settings()
	# Seed pela linha de comando: godot -- --seed=1234
	var seed_value := randi()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = arg.trim_prefix("--seed=").to_int()
		elif arg == "--criativo":
			creative = true
	start_world(seed_value)


## Começa um mundo novo a partir de uma seed (apaga alterações e névoa).
func start_world(seed_value: int) -> void:
	ui_blocking = false
	build_tool_active = false
	world_seed = seed_value
	world_gen = WorldGen.new(seed_value)
	world_gen.set_big_biomes(true) # mundo novo: biomas grandes (o save antigo volta ao tamanho antigo)
	dungeons = DungeonSites.new(world_gen, seed_value)
	changes.clear()
	revealed.clear()
	ore_mined.clear()
	world_state = {"gen": 2}
	play_time = 0.0
	save_slot = -1
	_autosave_acc = 0.0
	players.clear()
	_processor = CommandProcessor.new()
	chunks = null # a cena antiga (se houver) vai ser recriada
	_start_base()
	print("[Game] Mundo iniciado com seed %d" % seed_value)


## Cria (ou devolve) o estado do jogador com esse peer_id.
func get_or_create_player(peer_id: int) -> PlayerState:
	if not players.has(peer_id):
		var p := PlayerState.new()
		p.peer_id = peer_id
		p.home_tile = SPAWN_TILE
		p.give_starter_kit()
		players[peer_id] = p
	return players[peer_id]


func local_player() -> PlayerState:
	return players.get(local_peer_id)


## Porta de entrada de TODA ação de jogador que mexe no mundo.
## Etapa 6: no cliente, isto vai virar um RPC para o host.
func submit_command(cmd: Dictionary) -> bool:
	var ok := _processor.apply(cmd, local_peer_id)
	if ok and Net.active:
		Net.send_command(cmd)
	return ok


## Aplica a ação de qualquer jogador (a rede usa, com o id de quem fez).
func apply_command(cmd: Dictionary, peer_id: int) -> bool:
	return _processor.apply(cmd, peer_id)


## Teclas do jogo (criadas em código para ficarem documentadas aqui).
func _setup_input() -> void:
	var keys := {
		"mover_cima": [KEY_W, KEY_UP],
		"mover_baixo": [KEY_S, KEY_DOWN],
		"mover_esquerda": [KEY_A, KEY_LEFT],
		"mover_direita": [KEY_D, KEY_RIGHT],
	}
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action("minerar"):
		InputMap.add_action("minerar")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("minerar", mb)
	# Inventário (I ou Tab) e barra rápida (teclas 1..8).
	_add_key_action("inventario", [KEY_I, KEY_TAB])
	_add_key_action("interagir", [KEY_E]) # guardar itens no núcleo
	_add_key_action("construir", [KEY_P])
	_add_key_action("mapa", [KEY_M])
	_add_key_action("especial", [KEY_Q]) # especial da arma (também clique direito)
	_add_key_action("poder_3", [KEY_R]) # 3º poder da arma (escolhidos na tecla K)
	_add_key_action("poderes", [KEY_K]) # escolher os poderes das armas
	_add_key_action("esquivar", [KEY_SPACE]) # rolamento
	_add_key_action("usar", [KEY_F]) # usar o item da mão (poção, saco de dormir)
	for i in PlayerState.HOTBAR_SIZE:
		_add_key_action("barra_%d" % (i + 1), [KEY_1 + i])


func _add_key_action(action: String, keycodes: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keycodes:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


## Registra uma alteração de terreno. É o ponto único por onde passam
## mudanças no mapa (na etapa 6 ele será chamado a partir dos comandos de rede).
func set_tile_change(tile: Vector2i, ground: int, ore: int, feature: int) -> void:
	changes[tile] = {"ground": ground, "ore": ore, "feature": feature}
	tile_changed.emit(tile)


## O tile já foi descoberto (fora da névoa)?
func is_revealed(tile: Vector2i) -> bool:
	var cc := tile_to_chunk(tile)
	var arr: PackedByteArray = revealed.get(cc, PackedByteArray())
	return not arr.is_empty() and arr[Chunk.index(tile - cc * Chunk.SIZE)] == 1


## Converte coordenada de tile global em coordenada de chunk.
static func tile_to_chunk(tile: Vector2i) -> Vector2i:
	return Vector2i(floori(tile.x / float(Defs.CHUNK_SIZE)), floori(tile.y / float(Defs.CHUNK_SIZE)))


# --- Conversões isométricas -------------------------------------------------
# A grade lógica (x, y) vira tela assim:
#   tela.x = (x - y) * TILE_W/2 + TILE_W/2
#   tela.y = (x + y) * TILE_H/2 + TILE_H/2
# Ou seja: +x anda para baixo-direita na tela e +y para baixo-esquerda.
# O centro do tile (0,0) fica em (16, 8): é a mesma convenção do TileMapLayer
# isométrico do Godot (map_to_local), testada para bater exatamente.
# TODO o código deve usar estas funções; nunca dividir pixels pelo tile.

## Ponto contínuo da grade (pode ter fração) -> pixels no mundo.
static func grid_to_world(g: Vector2) -> Vector2:
	return Vector2((g.x - g.y + 1.0) * Defs.TILE_W * 0.5, (g.x + g.y + 1.0) * Defs.TILE_H * 0.5)


## Pixels no mundo -> ponto contínuo da grade (inverso de grid_to_world).
static func world_to_grid(pos: Vector2) -> Vector2:
	var a := pos.x / Defs.TILE_W - 0.5
	var b := pos.y / Defs.TILE_H - 0.5
	return Vector2(a + b, b - a)


## Centro de um tile em pixels.
static func tile_to_world(tile: Vector2i) -> Vector2:
	return grid_to_world(Vector2(tile))


## Pixels no mundo -> tile que contém o ponto (losango).
static func world_to_tile(pos: Vector2) -> Vector2i:
	var g := world_to_grid(pos)
	return Vector2i(floori(g.x + 0.5), floori(g.y + 0.5))


## Cria a simulação com o núcleo inicial no ponto de pouso. Os objetos
## (pedrinhas etc.) embaixo do núcleo são apagados via "changes", que valem
## quando o chunk carregar.
func _start_base() -> void:
	sim = Simulation.new()
	var n: int = Defs.BUILDING_INFO[Defs.Building.NUCLEO]["size"]
	for y in n:
		for x in n:
			var t := CORE_ORIGIN + Vector2i(x, y)
			var b := world_gen.biome_at(t.x, t.y)
			var g := world_gen.ground_at(t.x, t.y, b)
			if not Defs.GROUND_INFO[g]["buildable"]:
				g = Defs.Ground.PLANALTO_TERRA # terreno firme embaixo do acampamento
			changes[t] = {"ground": g, "ore": world_gen.ore_at(t.x, t.y, b, g), "feature": Defs.Feature.NONE}
	sim.place(Defs.Building.NUCLEO, CORE_ORIGIN)
	for item in START_STORAGE:
		sim.store(item, START_STORAGE[item])


func _physics_process(delta: float) -> void:
	if sim:
		sim.advance(delta)


func _process(delta: float) -> void:
	if chunks == null or not is_instance_valid(chunks) or get_tree().paused:
		return
	play_time += delta
	if save_slot >= 0:
		_autosave_acc += delta
		if _autosave_acc >= AUTOSAVE_SECONDS:
			_autosave_acc = 0.0
			SaveGame.save(save_slot)


## Fechar a janela salva o mundo (se ele tem slot).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and save_slot >= 0 and chunks != null and is_instance_valid(chunks):
		SaveGame.save(save_slot)


## Mostra um aviso no meio da tela (a HUD escuta o sinal "notice").
func notify(text: String, color := Color("f2e8d5")) -> void:
	notice.emit(text, color)


## Treme a tela (golpes fortes, explosões). Desligável nas opções.
func shake(amount: float) -> void:
	shake_requested.emit(amount)


# =============================================================================
#  Dia e noite (pelo tempo de jogo; vai junto no save)
# =============================================================================

const DAY_LENGTH := 600.0 ## segundos de um dia inteiro (10 min)
const DAY_START := 0.3 ## o mundo começa de manhã (7h12)


## 0..1 ao longo do dia (0 = meia-noite, 0.5 = meio-dia).
func day_phase() -> float:
	return fmod(play_time / DAY_LENGTH + DAY_START, 1.0)


## Número do dia (começa em 1).
func day_number() -> int:
	return int((play_time / DAY_LENGTH + DAY_START)) + 1


## Quanto é noite: 0 = dia claro, 1 = noite fechada (com crepúsculo suave).
func night_amount() -> float:
	var p := day_phase()
	# noite de 0.8 até 0.2 (passando pela meia-noite); crepúsculos de 0.06
	if p >= 0.26 and p <= 0.74:
		return 0.0
	if p > 0.74 and p < 0.8:
		return smoothstep(0.74, 0.8, p)
	if p > 0.2 and p < 0.26:
		return 1.0 - smoothstep(0.2, 0.26, p)
	return 1.0


# =============================================================================
#  Clima (pelo tempo de jogo e pela seed: igual para todos no cooperativo)
# =============================================================================

const WEATHER_SLOT := 150.0 ## o tempo é sorteado a cada 2,5 min de jogo
const RAIN_CHANCE := 0.22


## 0 = tempo bom, 1 = chuva forte (no deserto não chove; na tundra vira nevasca).
func rain_amount() -> float:
	var slot := int(play_time / WEATHER_SLOT)
	var f := fmod(play_time, WEATHER_SLOT) / WEATHER_SLOT
	var now := _rain_slot(slot)
	var prev := _rain_slot(slot - 1)
	var next := _rain_slot(slot + 1)
	# entra e sai devagar; chuvas seguidas emendam sem parar
	var a := now
	if f < 0.15:
		a = lerpf(prev, now, smoothstep(0.0, 0.15, f)) if prev != now else now
	elif f > 0.85:
		a = lerpf(now, next, smoothstep(0.85, 1.0, f)) if next != now else now
	return a


func _rain_slot(slot: int) -> float:
	if slot < 1: # o começo do mundo é sempre de tempo bom
		return 0.0
	var h := (slot * 73856093) ^ (world_seed * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	var r := float(absi(h) % 10000) / 10000.0
	if r >= RAIN_CHANCE:
		return 0.0
	return 0.65 + 0.35 * (r / RAIN_CHANCE) # umas mais fortes que outras
