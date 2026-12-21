class_name Turret
extends Building
## Torre de defesa 2x2: atira no monstro hostil mais perto (raio RANGE).
## Gasta 1 munição por tiro: recebe por esteira/braço ou puxa do acampamento
## (de qualquer distância), ou faz com barra de ferro + carvão do estoque.

const RANGE := 9.0
const FIRE_TICKS := 12
const AMMO_MAX := 100
const DAMAGE := 14
const AMMO_PULL := 20 ## tiros puxados do acampamento de cada vez

var ammo := 0
var _cd := 0
var aim := Vector2.RIGHT ## para o desenho
var fired := 0 ## conta tiros (o desenho mostra o clarão)


func _init() -> void:
	type = Defs.Building.TORRE
	size = 2


func accept_item(_sim: Simulation, item: int, _from_tile: Vector2i) -> bool:
	if item == Defs.Item.MUNICAO and ammo < AMMO_MAX:
		ammo += 1
		return true
	return false


func tick(sim: Simulation) -> void:
	if _cd > 0:
		_cd -= 1
		return
	if ammo <= 0:
		_reload(sim)
		if ammo <= 0 and not Game.creative:
			_cd = FIRE_TICKS
			return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or Game.world_root == null:
		return
	var c := grid_center()
	var best: Creature = null
	var best_d := RANGE
	for n in tree.get_nodes_in_group("creatures"):
		var cr := n as Creature
		if cr == null or cr.is_dead() or not cr.info.get("hostile", false):
			continue
		var d := cr.grid_pos.distance_to(c)
		if d < best_d:
			best_d = d
			best = cr
	if best == null:
		_cd = 4
		return
	_cd = FIRE_TICKS
	if not Game.creative:
		ammo -= 1
	fired += 1
	aim = (best.grid_pos - c).normalized()
	var p := Projectile.new()
	p.grid_pos = c + aim * 0.8
	p.dir = aim
	p.speed = 16.0
	p.max_range = RANGE + 1.0
	p.damage = DAMAGE
	p.bolt = true
	p.color = Color("e8d8a0")
	Game.world_root.add_child(p)
	Sfx.play_at("turret", Game.grid_to_world(c), -6.0)


func save_data() -> Dictionary:
	return {"ammo": ammo}


func load_data(d: Dictionary) -> void:
	ammo = d.get("ammo", 0)


## Sem munição: puxa do acampamento (de qualquer distância: o estoque da base
## abastece todas as torres). Sem munição pronta, faz na hora com o estoque:
## 1 barra de ferro + 1 carvão = 20 tiros (a mesma receita da bancada).
func _reload(sim: Simulation) -> void:
	var have: int = sim.storage.get(Defs.Item.MUNICAO, 0)
	if have > 0:
		var n := mini(AMMO_PULL, have)
		sim.storage[Defs.Item.MUNICAO] -= n
		ammo += n
		sim.storage_changed.emit()
	elif sim.storage.get(Defs.Item.BARRA_FERRO, 0) > 0 and sim.storage.get(Defs.Item.CARVAO, 0) > 0:
		sim.storage[Defs.Item.BARRA_FERRO] -= 1
		sim.storage[Defs.Item.CARVAO] -= 1
		ammo += 20
		sim.storage_changed.emit()
