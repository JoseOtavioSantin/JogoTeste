class_name Core
extends Building
## Núcleo (acampamento, tamanho em Defs): aceita qualquer item e guarda no estoque da equipe
## (Simulation.storage). Vários núcleos dividem o mesmo estoque.

func _init() -> void:
	type = Defs.Building.NUCLEO
	size = Defs.BUILDING_INFO[type]["size"]


func accept_item(sim: Simulation, item: int, _from_tile: Vector2i) -> bool:
	# Sempre aceita, para a esteira não travar. Com o estoque cheio deste item,
	# o que chega se perde (não conta além do limite do acampamento).
	if sim.store(item, 1) == 0:
		sim.storage_overflow.emit(item) # a HUD avisa (sem repetir a toda hora)
	return true
