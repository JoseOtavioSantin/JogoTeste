class_name Simulation
extends RefCounted
## Simulação da base: construções na grade + laço de ticks fixos (20/s).
##
## - buildings: id -> Building (id sobe sempre; a ordem de criação é a ordem
##   de processamento, então a simulação é determinística).
## - cells: tile -> id da construção que ocupa o tile.
## - storage: estoque da equipe nos núcleos (Defs.Item -> quantidade).
##
## O tempo real entra por advance(delta) (chamado pelo Game); a simulação
## nunca depende do FPS. "alpha" (0..1) diz quanto já andamos rumo ao próximo
## tick, para o desenho interpolar os itens e ficar liso.
## Quem muda as construções é o CommandProcessor (host); o resto só lê.

signal building_added(b: Building)
signal building_removed(b: Building)
signal storage_changed
## Chegou um item pela esteira com o estoque dele cheio: o item se perdeu.
signal storage_overflow(item: int)

const TICK_RATE := 20
const DT := 1.0 / TICK_RATE
const MAX_TICKS_PER_FRAME := 5 ## se o jogo engasgar, não tenta "alcançar" demais

var buildings: Dictionary[int, Building] = {}
var cells: Dictionary[Vector2i, int] = {}
var storage: Dictionary[int, int] = {}
var tick_count := 0
var alpha := 0.0

var _next_id := 1
var _acc := 0.0


func advance(delta: float) -> void:
	_acc += delta
	var n := 0
	while _acc >= DT and n < MAX_TICKS_PER_FRAME:
		tick()
		_acc -= DT
		n += 1
	if n == MAX_TICKS_PER_FRAME:
		_acc = minf(_acc, DT)
	alpha = _acc / DT


## Um passo da simulação. Ordem fixa: geradores -> brocas e máquinas ->
## esteiras (núcleo e bancada não fazem nada sozinhos).
func tick() -> void:
	tick_count += 1
	if tick_count % 20 == 0 or _power_dirty:
		_update_power()
	if _lists_dirty:
		_rebuild_lists()
	for b in _gens:
		b.tick(self)
	for b in _machines:
		b.tick(self)
	for b in _conveyors:
		b.tick(self)


# Construções separadas por tipo, na ordem de "buildings" (refeitas só quando
# alguma entra ou sai): o tick não copia o dicionário nem testa tipos 3x.
var _gens: Array[Building] = []
var _machines: Array[Building] = []
var _conveyors: Array[Building] = []
var _lists_dirty := true
## Sobe sempre que uma construção entra ou sai: quem guarda "quem está do
## lado" (esteiras) sabe que precisa olhar de novo.
var layout_version := 0


func _rebuild_lists() -> void:
	_lists_dirty = false
	_gens.clear()
	_machines.clear()
	_conveyors.clear()
	for b in buildings.values():
		if b is Generator:
			_gens.append(b)
		elif b is Conveyor:
			_conveyors.append(b)
		elif not b is Core:
			_machines.append(b)


# Energia: centros dos geradores queimando agora (atualizado 1x por segundo).
var _power: Array[Vector2] = []
var _power_dirty := true


func _update_power() -> void:
	_power_dirty = false
	_power.clear()
	for b in buildings.values():
		if b is Generator and b.is_working():
			_power.append(b.grid_center())


func is_powered(p: Vector2) -> bool:
	for g in _power:
		if g.distance_to(p) <= Generator.RADIUS:
			return true
	return false


# =============================================================================
#  Consultas
# =============================================================================

func building_at(tile: Vector2i) -> Building:
	var id: int = cells.get(tile, 0)
	return buildings.get(id) if id != 0 else null


## Tile ocupado por construção que bloqueia o jogador (broca, núcleo)?
func is_solid_at(tile: Vector2i) -> bool:
	var b := building_at(tile)
	return b != null and Defs.BUILDING_INFO[b.type]["solid"]


## Núcleo mais perto de um ponto da grade (null se não houver).
func nearest_core(p: Vector2) -> Building:
	var best: Building = null
	var best_d := INF
	for b in buildings.values():
		if b is Core:
			var d := p.distance_to(b.grid_center())
			if d < best_d:
				best_d = d
				best = b
	return best


## Pode construir aqui? Retorna "" se pode, ou o motivo (mostrado na tela).
func can_place(type: int, origin: Vector2i) -> String:
	var info: Dictionary = Defs.BUILDING_INFO[type]
	var chunks := Game.chunks
	if chunks == null:
		return "Mundo não carregado"
	# Evoluir broca: construir uma broca de nível maior em cima de uma menor.
	var up := upgrade_target(type, origin)
	var n: int = info["size"]
	for y in n:
		for x in n:
			var t := origin + Vector2i(x, y)
			var g := chunks.get_ground(t)
			if g < 0 or not (chunks.reveal_all or Game.is_revealed(t)):
				return "Área não explorada"
			if not Defs.GROUND_INFO[g]["buildable"]:
				return "Terreno ruim para construir"
			if cells.has(t) and not (up and cells[t] == up.id):
				return "Já tem construção aqui"
			if Defs.is_feature_solid(chunks.get_feature(t)):
				return "Tem algo no caminho"
			if Game.dungeons.is_blocked(t):
				return "Tem uma masmorra aqui"
			if info["solid"] and up == null and _player_touches(t):
				return "Tem alguém aqui"
	if Defs.is_drill(type) and ore_under(origin, n).y == 0:
		return "A broca precisa de minério embaixo"
	return ""


## Minério mais comum embaixo de uma área: x = Defs.Ore, y = quantos tiles.
func ore_under(origin: Vector2i, n: int) -> Vector2i:
	var counts := {}
	for y in n:
		for x in n:
			var ore := Game.chunks.get_ore(origin + Vector2i(x, y))
			if ore > Defs.Ore.NONE:
				counts[ore] = counts.get(ore, 0) + 1
	var best := Vector2i.ZERO
	for ore in Defs.ORE_ORDER: # ordem fixa desempata
		if counts.get(ore, 0) > best.y:
			best = Vector2i(ore, counts[ore])
	return best


# =============================================================================
#  Mudanças (chamadas pelo CommandProcessor, já validadas)
# =============================================================================

## Objeto (vazio) da construção de um tipo. null = tipo desconhecido.
static func new_building(type: int) -> Building:
	var b: Building
	match type:
		Defs.Building.ESTEIRA: b = Conveyor.new()
		Defs.Building.BROCA, Defs.Building.BROCA_2, Defs.Building.BROCA_3:
			b = Drill.new()
			b.type = type
		Defs.Building.NUCLEO: b = Core.new()
		Defs.Building.FORNALHA: b = Furnace.new()
		Defs.Building.DIVISOR: b = Splitter.new()
		Defs.Building.FILTRO: b = ItemFilter.new()
		Defs.Building.TUNEL: b = Tunnel.new()
		Defs.Building.BAU: b = StorageChest.new()
		Defs.Building.BRACO: b = Inserter.new()
		Defs.Building.GERADOR: b = Generator.new()
		Defs.Building.TORRE: b = Turret.new()
		Defs.Building.MONTADORA: b = Assembler.new()
		Defs.Building.ESTEIRA_RAPIDA:
			b = Conveyor.new()
			b.type = type
			b.speed = Conveyor.SPEED * 2.0
		Defs.Building.BANCADA, Defs.Building.TELEPORTE:
			b = Building.new()
			b.type = type
			b.size = 2
		_: return null
	return b


func place(type: int, origin: Vector2i, rot := 0) -> Building:
	var b := new_building(type)
	if b == null:
		return null
	b.id = _next_id
	_next_id += 1
	b.origin = origin
	b.rot = rot if Defs.BUILDING_INFO[type]["rotates"] else 0
	if b is Drill:
		var o := ore_under(origin, b.size)
		b.setup_ore(o.x, o.y)
	for t in b.tiles():
		cells[t] = b.id
		# Pedrinhas, juncos etc. (objetos não sólidos) somem embaixo da construção.
		if Game.chunks and Game.chunks.get_feature(t) != Defs.Feature.NONE:
			Game.set_tile_change(t, Game.chunks.get_ground(t), Game.chunks.get_ore(t), Defs.Feature.NONE)
	buildings[b.id] = b
	_lists_dirty = true
	layout_version += 1
	if b is Conveyor:
		_auto_join(b)
	building_added.emit(b)
	return b


func remove(b: Building) -> void:
	for t in b.tiles():
		cells.erase(t)
	buildings.erase(b.id)
	_lists_dirty = true
	layout_version += 1
	building_removed.emit(b)


# =============================================================================
#  Estoque do núcleo
# =============================================================================

## Guarda no estoque, até o limite do acampamento (Defs.core_cap, por item).
## Devolve quanto coube.
func store(item: int, count: int) -> int:
	var fit := clampi(Defs.core_cap() - storage.get(item, 0), 0, count)
	if fit > 0:
		storage[item] = storage.get(item, 0) + fit
		storage_changed.emit()
	return fit


## Ainda cabe deste item no estoque?
func has_room(item: int) -> bool:
	return storage.get(item, 0) < Defs.core_cap()


func has_items(cost: Dictionary) -> bool:
	if Game.creative:
		return true
	for item in cost:
		if storage.get(item, 0) < cost[item]:
			return false
	return true


func take_items(cost: Dictionary) -> bool:
	if Game.creative:
		return true # modo criativo: não gasta nada
	if not has_items(cost):
		return false
	for item in cost:
		storage[item] -= cost[item]
	storage_changed.emit()
	return true


## Algum jogador encosta neste tile? (confere os 4 cantos do corpo dele, com
## o mesmo raio da colisão do Player, para não prender ninguém dentro.)
func _player_touches(t: Vector2i) -> bool:
	const R := 0.3
	for p in Game.players.values():
		for o in [Vector2(-R, -R), Vector2(R, -R), Vector2(-R, R), Vector2(R, R)]:
			var c: Vector2 = p.grid_pos + o + Vector2(0.5, 0.5)
			if Vector2i(c.floor()) == t:
				return true
	return false


# =============================================================================
#  Esteiras: encaixe automático e forma (para o desenho)
# =============================================================================

## Esteira que termina no vazio, encostada na nova, vira para dentro dela.
## Assim, começar uma linha ao lado do fim de outra já liga as duas.
## (Não mexe em esteira que já entrega em alguma coisa, nem quando a nova
## aponta de volta para ela.)
func _auto_join(nb: Conveyor) -> void:
	for d in 4:
		var n := building_at(nb.origin + Defs.DIRS[d])
		if not (n is Conveyor) or nb.front_tile() == n.origin:
			continue
		if building_at(n.front_tile()) != null:
			continue # já entrega em algo
		n.rot = (d + 2) % 4 # aponta de volta para a nova


## Algo entrega itens nesta esteira vindo do tile "from"?
func _feeds(from: Vector2i, into: Vector2i) -> bool:
	var b := building_at(from)
	if b == null:
		return false
	if b is Conveyor:
		return b.front_tile() == into
	return b is Drill # brocas soltam em qualquer esteira encostada


## Forma da esteira: {"side": Vector2i (entrada pelo lado => curva; ZERO = reta),
## "cap_back": ponta solta atrás, "cap_front": ponta solta na frente}.
func conveyor_shape(cv: Conveyor) -> Dictionary:
	var d := Defs.DIRS[cv.rot]
	var back_fed := _feeds(cv.origin - d, cv.origin)
	var sides: Array[Vector2i] = []
	for s in [Vector2i(-d.y, d.x), Vector2i(d.y, -d.x)]:
		var n := building_at(cv.origin + s)
		if n is Conveyor and n.front_tile() == cv.origin:
			sides.append(s)
	var side := sides[0] if (not back_fed and sides.size() == 1) else Vector2i.ZERO
	var front := building_at(cv.front_tile())
	var front_open: bool = front == null or (front is Conveyor and front.front_tile() == cv.origin)
	return {"side": side, "cap_back": not back_fed and sides.is_empty(), "cap_front": front_open}


## Broca que seria EVOLUÍDA ao construir "type" em "origin": uma broca de
## nível menor exatamente no mesmo lugar. null = não é evolução.
func upgrade_target(type: int, origin: Vector2i) -> Building:
	if not Defs.is_drill(type):
		return null
	var b := building_at(origin)
	if b is Drill and b.origin == origin \
			and Defs.BUILDING_INFO[b.type]["tier"] < Defs.BUILDING_INFO[type]["tier"]:
		return b
	return null


# =============================================================================
#  Save
# =============================================================================

func save_data() -> Dictionary:
	var list := []
	for b in buildings.values():
		list.append({"id": b.id, "type": b.type, "origin": b.origin, "rot": b.rot, "data": b.save_data()})
	return {"buildings": list, "storage": storage.duplicate(), "tick": tick_count, "next_id": _next_id}


## Recria as construções salvas (antes da cena existir: não mexe no mapa).
func load_data(d: Dictionary) -> void:
	buildings.clear()
	_lists_dirty = true
	layout_version += 1
	cells.clear()
	storage.clear()
	for e: Dictionary in d.get("buildings", []):
		var b := new_building(e["type"])
		if b == null:
			continue
		b.id = e["id"]
		b.origin = e["origin"]
		b.rot = e["rot"]
		b.load_data(e.get("data", {}))
		for t in b.tiles():
			cells[t] = b.id
		buildings[b.id] = b
	var st: Dictionary = d.get("storage", {})
	for item in st:
		storage[int(item)] = int(st[item])
	tick_count = d.get("tick", 0)
	_next_id = d.get("next_id", buildings.size() + 1)
	storage_changed.emit()
