class_name Building
extends RefCounted
## Base de toda construção. SÓ DADOS E REGRAS, sem Node: a simulação roda
## igual num servidor headless. Quem desenha é o BuildingRenderer.
##
## Uma construção ocupa um quadrado de size x size tiles a partir de "origin"
## (o canto de menor x e menor y na grade).

var id := 0
var type: int = Defs.Building.NONE
var origin := Vector2i.ZERO
var size := 1
var rot := 0 ## 0..3, índice em Defs.DIRS (só usado por quem "rotates")


## Todos os tiles ocupados.
func tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in size:
		for x in size:
			out.append(origin + Vector2i(x, y))
	return out


## Centro da construção na grade (contínuo). Na grade, o centro do tile t é
## exatamente Vector2(t) (o tile vai de t-0.5 a t+0.5).
func grid_center() -> Vector2:
	return Vector2(origin) + Vector2(size - 1, size - 1) / 2.0


## Tiles encostados na construção (pelos 4 lados), cada um com o tile de
## dentro que ele toca: [[fora, dentro], ...]. Usado para entregar itens.
func neighbors() -> Array:
	var out := []
	for k in size:
		out.append([origin + Vector2i(k, -1), origin + Vector2i(k, 0)])
		out.append([origin + Vector2i(k, size), origin + Vector2i(k, size - 1)])
		out.append([origin + Vector2i(-1, k), origin + Vector2i(0, k)])
		out.append([origin + Vector2i(size, k), origin + Vector2i(size - 1, k)])
	return out


## Um tick da simulação (20 por segundo).
func tick(_sim: Simulation) -> void:
	pass


## Alguém (esteira, broca) quer entregar um item vindo do tile "from_tile".
## Retorna true se aceitou (o item passa a ser desta construção).
func accept_item(_sim: Simulation, _item: int, _from_tile: Vector2i) -> bool:
	return false


## Estado próprio para o save (além de id, tipo, origem e rotação).
func save_data() -> Dictionary:
	return {}


## Volta ao estado salvo por save_data().
func load_data(_d: Dictionary) -> void:
	pass
