class_name Raids
extends Node
## O "Despertar": quanto mais a base cresce (máquinas trabalhando), mais a
## terra acorda. O medidor (Game.world_state["despertar"], 0..100) sobe com
## o tempo e com as máquinas; cheio, vem um ATAQUE À BASE: uma leva de
## monstros sai da mata e marcha para o acampamento para roubar o estoque.
## Torres de defesa e o próprio jogador seguram a leva. Só ataca com o
## jogador por perto (senão o medidor espera cheio). À noite sobe mais rápido.

const BASE_RATE := 0.035 ## pontos por segundo, sem nada construído
const PER_MACHINE := 0.006 ## pontos por segundo por máquina
const NEAR_BASE := 45.0 ## jogador precisa estar a esta distância do acampamento
const SPAWN_DIST := 24.0
const WARN_AT := 80.0

var root: Node2D ## onde os monstros entram (Y-sort)
var state: PlayerState
var _machines_t := 0.0
var _machines := 0
var _raid_alive := false ## há saqueadores vivos (o acampamento não se recupera)
var _warned := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func level() -> float:
	return float(Game.world_state.get("despertar", 0.0))


func raids_done() -> int:
	return int(Game.world_state.get("raids", 0))


func _process(delta: float) -> void:
	if Game.sim == null or get_tree().paused or Net.is_client():
		return
	# O acampamento se recupera devagar (2% da vida por segundo).
	var cmx := Defs.core_max_hp()
	var chp := float(Game.world_state.get("core_hp", cmx))
	if chp < cmx and not _raid_alive:
		Game.world_state["core_hp"] = minf(chp + cmx * 0.02 * delta, cmx)
	_machines_t -= delta
	if _machines_t <= 0.0:
		_machines_t = 2.0
		_machines = 0
		_raid_alive = false
		for c in get_tree().get_nodes_in_group("creatures"):
			if c.raid:
				_raid_alive = true
				break
		for b in Game.sim.buildings.values():
			if not (b is Conveyor or b is Core):
				_machines += 1
	var rate := BASE_RATE + PER_MACHINE * _machines
	rate *= 1.0 + Game.night_amount() * 0.6
	var v := minf(level() + rate * delta, 100.0)
	Game.world_state["despertar"] = v
	if v >= WARN_AT and not _warned:
		_warned = true
		Game.notify("A terra treme... um ataque à base se aproxima.", Color("ffb05a"))
		Sfx.play("alarm", -6.0)
	if v >= 100.0 and _player_near_base():
		start_raid()


func _player_near_base() -> bool:
	return state.dungeon_id == "" and state.grid_pos.distance_to(Vector2(Game.CORE_ORIGIN) + Vector2(2, 2)) <= NEAR_BASE


## Lança uma leva agora (também usado pelos testes).
func start_raid() -> void:
	var n_raid := raids_done() + 1
	Game.world_state["raids"] = n_raid
	Game.world_state["despertar"] = 0.0
	_warned = false
	var core := Vector2(Game.CORE_ORIGIN) + Vector2(2, 2)
	var count := mini(3 + n_raid * 2, 16)
	var lvl := 1 + n_raid / 3
	var types := _raid_types(n_raid)
	var a0 := _rng.randf() * TAU
	var spawned := 0
	for i in count:
		var a := a0 + _rng.randf_range(-0.6, 0.6)
		var spot := _free_spot(core + Vector2(cos(a), sin(a)) * (SPAWN_DIST + _rng.randf_range(-2, 2)))
		if spot == Vector2.INF:
			continue
		var c := Creature.new()
		c.setup(types[_rng.randi() % types.size()], Vector2i(spot.round()), _rng.randi(), lvl)
		c.raid = true
		c.raid_target = core
		root.add_child(c)
		spawned += 1
	Game.notify("Ataque à base!  %d monstros vindo para o acampamento." % spawned, Color("ff5a4a"))
	Sfx.play("alarm")
	Game.shake(4.0)


## Que monstros vêm: os do planalto no começo; das masmorras depois.
func _raid_types(n: int) -> Array:
	var t: Array = [Defs.Creature.JAVALI, Defs.Creature.ARANHA]
	if n >= 2:
		t.append_array([Defs.Creature.ESQUELETO, Defs.Creature.MORCEGO])
	if n >= 4:
		t.append_array([Defs.Creature.ESQUELETO_ARQUEIRO, Defs.Creature.LOBO_GELO])
	if n >= 6:
		t.append_array([Defs.Creature.DIABRETE, Defs.Creature.CAO_INFERNAL])
	if n >= 9:
		t.append_array([Defs.Creature.CAVALEIRO, Defs.Creature.ESPECTRO])
	return t


func _free_spot(p: Vector2) -> Vector2:
	for k in 12:
		var q := p + Vector2(_rng.randf_range(-3, 3), _rng.randf_range(-3, 3))
		var t := Vector2i(q.round())
		if Game.chunks.get_walk_level(t) == 0 and not Game.sim.is_solid_at(t):
			return q
	return Vector2.INF
