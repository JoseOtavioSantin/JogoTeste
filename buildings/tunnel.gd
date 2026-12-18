class_name Tunnel
extends Building
## Esteira subterrânea: a entrada recebe itens e manda para a primeira outra
## esteira subterrânea virada para o mesmo lado, até MAX_GAP tiles à frente
## (a saída), que solta na frente dela. Quem não tem par atrás é entrada.

const MAX_GAP := 6
const TRAVEL_TICKS := 10
const CAP := 4

var queue := PackedInt32Array() ## itens viajando por baixo
var timers := PackedInt32Array()


func _init() -> void:
	type = Defs.Building.TUNEL
	size = 1


## Par à frente (a saída), ou null.
func exit_of(sim: Simulation) -> Tunnel:
	for k in range(1, MAX_GAP + 1):
		var b := sim.building_at(origin + Defs.DIRS[rot] * k)
		if b is Tunnel and b.rot == rot:
			return b
	return null


## É uma saída (tem uma entrada virada igual atrás)?
func is_exit(sim: Simulation) -> bool:
	for k in range(1, MAX_GAP + 1):
		var b := sim.building_at(origin - Defs.DIRS[rot] * k)
		if b is Tunnel and b.rot == rot:
			return b.exit_of(sim) == self
	return false


func accept_item(sim: Simulation, item: int, from_tile: Vector2i) -> bool:
	if from_tile == origin + Defs.DIRS[rot] or queue.size() >= CAP:
		return false
	if from_tile != origin - Defs.DIRS[rot] and not (sim.building_at(from_tile) is Tunnel):
		return false # entra só por trás
	queue.append(item)
	timers.append(TRAVEL_TICKS)
	return true


func tick(sim: Simulation) -> void:
	if queue.is_empty():
		return
	for i in timers.size():
		timers[i] = maxi(timers[i] - 1, 0)
	if timers[0] > 0:
		return
	var exit := exit_of(sim)
	var ok := false
	if exit and not is_exit(sim):
		ok = exit._receive(queue[0])
	else:
		var b := sim.building_at(origin + Defs.DIRS[rot])
		ok = b != null and b.accept_item(sim, queue[0], origin)
	if ok:
		queue.remove_at(0)
		timers.remove_at(0)


func _receive(item: int) -> bool:
	if queue.size() >= CAP:
		return false
	queue.append(item)
	timers.append(0)
	return true


func save_data() -> Dictionary:
	return {"queue": queue, "timers": timers}


func load_data(d: Dictionary) -> void:
	queue = d.get("queue", PackedInt32Array())
	timers = d.get("timers", PackedInt32Array())
