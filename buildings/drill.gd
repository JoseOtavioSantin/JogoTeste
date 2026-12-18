class_name Drill
extends Building
## Broca 2x2: extrai o minério que está embaixo dela, sem gastar a jazida.
## Velocidade: cada tile de minério embaixo contribui; 4 tiles = rápida.
##   intervalo (ticks) = dureza * BASE_TICKS / tiles_de_minério
## Guarda até BUFFER_MAX itens e entrega 1 por tick a esteiras (ou ao núcleo)
## encostadas, revezando entre os vizinhos.

const BASE_TICKS := 80.0 ## cobre (dureza 0.6) com 4 tiles: 1 item a cada 12 ticks
const BUFFER_MAX := 10

var ore_item: int = Defs.Item.NONE ## o que ela produz
var ore_tiles := 0 ## quantos tiles de minério desse tipo embaixo
var interval := 20 ## ticks por item
var progress := 0
var buffer := 0
var _out_index := 0 ## revezamento entre vizinhos
var _neighbors: Array = []
var _boost := 0.0


func _init() -> void:
	type = Defs.Building.BROCA
	size = 2


## Chamado ao construir: minério embaixo (o mais comum ganha) e o nível da
## broca (type já definido), que multiplica a velocidade.
func setup_ore(ore: int, count: int) -> void:
	ore_tiles = count
	ore_item = Defs.ORE_INFO[ore]["item"]
	interval = interval_for(type, ore, count)
	_neighbors = neighbors()


## Está trabalhando (para animar a broca girando)?
func is_working() -> bool:
	return buffer < BUFFER_MAX


func tick(sim: Simulation) -> void:
	if buffer < BUFFER_MAX:
		# Com energia: 60% mais rápida (conta 1,6 por tick).
		if is_powered(sim):
			_boost += 0.6
			if _boost >= 1.0:
				_boost -= 1.0
				progress += 1
		progress += 1
		if progress >= interval:
			progress = 0
			buffer += 1
	if buffer == 0:
		return
	# Entrega 1 item para o próximo vizinho que aceitar.
	for k in _neighbors.size():
		var pair: Array = _neighbors[(_out_index + k) % _neighbors.size()]
		var b := sim.building_at(pair[0])
		if b and b != self and b.accept_item(sim, ore_item, pair[1]):
			buffer -= 1
			_out_index = (_out_index + k + 1) % _neighbors.size()
			return


## Ticks por item para uma broca deste tipo sobre "count" tiles do minério.
static func interval_for(drill_type: int, ore: int, count: int) -> int:
	var speed: float = Defs.BUILDING_INFO[drill_type].get("speed", 1.0)
	return maxi(1, ceili(Defs.ORE_INFO[ore]["hardness"] * BASE_TICKS / (count * speed)))


func save_data() -> Dictionary:
	return {"ore_item": ore_item, "ore_tiles": ore_tiles, "interval": interval,
		"progress": progress, "buffer": buffer, "out": _out_index}


func load_data(d: Dictionary) -> void:
	ore_item = d.get("ore_item", ore_item)
	ore_tiles = d.get("ore_tiles", ore_tiles)
	interval = d.get("interval", interval)
	progress = d.get("progress", 0)
	buffer = d.get("buffer", 0)
	_out_index = d.get("out", 0)
	_neighbors = neighbors()


func take_item(_sim: Simulation) -> int:
	if buffer > 0:
		buffer -= 1
		return ore_item
	return Defs.Item.NONE
