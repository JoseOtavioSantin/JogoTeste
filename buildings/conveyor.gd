class_name Conveyor
extends Building
## Esteira: leva itens na direção "rot". Cada esteira guarda até MAX_ITEMS
## itens, cada um com uma posição 0..1 ao longo dela (0 = entrada, 1 = saída).
## Índice 0 = o item mais à frente.
##
## A cada tick os itens andam SPEED; nenhum chega a menos de SPACING do da
## frente (por isso forma fila sozinho quando a saída trava). Ao chegar em 1,
## o item tenta passar para a construção da frente; se ela não aceitar, para.

const SPEED := 0.1 ## por tick => 2 tiles por segundo
const SPACING := 0.34 ## distância mínima entre itens (cabem 3 por esteira)
const MAX_ITEMS := 3

var items := PackedInt32Array() ## Defs.Item de cada item
var pos := PackedFloat32Array() ## posição 0..1 de cada item
## 1 = o item andou no último tick (o desenho interpola só quem anda).
var moving := PackedByteArray()
## Velocidade (por tick). A esteira rápida usa o dobro.
var speed := SPEED


func _init() -> void:
	type = Defs.Building.ESTEIRA
	size = 1


func front_tile() -> Vector2i:
	return origin + Defs.DIRS[rot]


## Construção da frente, guardada até o mapa mudar (Simulation.layout_version).
var _next: Building = null
var _next_ver := -1
## Fila parada com N itens e o da frente não passou: enquanto continuar com N
## itens, só tenta passar o da frente (esteiras cheias ficam baratas).
var _jam_size := -1


func tick(sim: Simulation) -> void:
	if items.is_empty():
		return
	if _next_ver != sim.layout_version:
		_next_ver = sim.layout_version
		_next = sim.building_at(front_tile())
	# 1) O item da frente, se já chegou ao fim, tenta passar adiante.
	if pos[0] >= 1.0:
		if _next and _next.accept_item(sim, items[0], origin):
			items.remove_at(0)
			pos.remove_at(0)
			moving.remove_at(0)
			if items.is_empty():
				return
		elif items.size() == _jam_size:
			return # tudo parado como no tick passado
	# 2) Todos andam, respeitando o item da frente.
	var any := false
	for i in items.size():
		var limit := 1.0 if i == 0 else pos[i - 1] - SPACING
		var p := minf(pos[i] + speed, limit)
		var m := p > pos[i]
		moving[i] = 1 if m else 0
		any = any or m
		pos[i] = maxf(p, pos[i])
	_jam_size = items.size() if not any and pos[0] >= 1.0 else -1


func accept_item(_sim: Simulation, item: int, from_tile: Vector2i) -> bool:
	# Não aceita item vindo da própria saída (esteiras de frente uma para a outra).
	if from_tile == front_tile():
		return false
	if items.size() >= MAX_ITEMS:
		return false
	if not items.is_empty() and pos[items.size() - 1] < SPACING:
		return false # entrada ocupada
	items.append(item)
	pos.append(0.0)
	moving.append(1)
	return true


func save_data() -> Dictionary:
	return {"items": items, "pos": pos}


func load_data(d: Dictionary) -> void:
	items = d.get("items", PackedInt32Array())
	pos = d.get("pos", PackedFloat32Array())
	moving = PackedByteArray()
	moving.resize(items.size())


## Braço pega o item mais à frente (se já chegou ao fim).
func take_item(_sim: Simulation) -> int:
	if items.is_empty() or pos[0] < 0.6:
		return Defs.Item.NONE
	var it := items[0]
	items.remove_at(0)
	pos.remove_at(0)
	moving.remove_at(0)
	return it
