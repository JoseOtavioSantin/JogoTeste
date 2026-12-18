class_name MobSync
extends Node
## Bichos no multijogador. O HOST é quem manda: os bichos dele andam, caçam,
## mordem e morrem; 10x por segundo ele manda a cada cliente os bichos que
## estão perto dele. No cliente os bichos são "bonecos" (Creature.puppet):
## só copiam a posição/vida, e os golpes que o cliente dá vão para o host.
## O host também cria o chefe de uma masmorra onde só o amigo está.

const RANGE := 30.0 ## tiles em volta de cada cliente
const RATE := 0.1

var root: Node2D ## onde os bichos entram (Y-sort)
var dungeon_view: DungeonView
var _t := 0.0
var _boss_t := 0.0
var _puppets: Dictionary[String, Creature] = {}


func _ready() -> void:
	Net.mob_sync = self


func _physics_process(delta: float) -> void:
	if not Net.is_host or Net.peer_count() == 0:
		return
	_boss_t -= delta
	if _boss_t <= 0.0:
		_boss_t = 1.0
		_ensure_bosses()
	_t -= delta
	if _t > 0.0:
		return
	_t = RATE
	var all := get_tree().get_nodes_in_group("creatures")
	for p in multiplayer.get_peers():
		var st: PlayerState = Game.players.get(p)
		if st == null:
			continue
		var out := {}
		for n in all:
			var c := n as Creature
			if c == null or c.is_dead():
				continue
			if c.grid_pos.distance_squared_to(st.grid_pos) < RANGE * RANGE:
				if c.net_id == "":
					c.net_id = str(c.get_instance_id())
				out[c.net_id] = c.net_state()
		Net.send_mobs(p, out)


## Host: chefe vivo em toda masmorra que tem alguém dentro.
func _ensure_bosses() -> void:
	for p in multiplayer.get_peers():
		var st: PlayerState = Game.players.get(p)
		if st == null or st.dungeon_id == "" or DungeonState.boss_dead(st.dungeon_id):
			continue
		if find_boss(st.dungeon_id) != null:
			continue
		var d := Game.dungeons.by_id(st.dungeon_id)
		if d.is_empty():
			continue
		var lay := DungeonLayouts.get_layout(d["theme"])
		var b := Boss.new()
		b.setup_boss(d, DungeonLayouts.theme_info(d["theme"]), DungeonSites.to_world(d, lay.boss))
		root.add_child(b)


## O chefe (vivo) dessa masmorra, se já existe nesta tela.
func find_boss(dungeon_id: String) -> Boss:
	for n in get_tree().get_nodes_in_group("bosses"):
		var b := n as Boss
		if b and not b.is_dead() and b.dungeon.get("id", "") == dungeon_id:
			return b
	return null


# --- Cliente -------------------------------------------------------------------

func apply(data: Dictionary) -> void:
	var me := Game.local_player()
	if me == null or root == null:
		return
	for id: String in data:
		var a: Array = data[id]
		var c: Creature = _puppets.get(id)
		if c == null or not is_instance_valid(c):
			c = _create(id, a)
			if c == null:
				continue
			_puppets[id] = c
		c.net_apply(a)
	for id: String in _puppets.keys():
		if data.has(id):
			continue
		var c: Creature = _puppets[id]
		if is_instance_valid(c) and not c.is_dead():
			if c.grid_pos.distance_to(me.grid_pos) < RANGE - 5.0:
				c.net_die() # sumiu da lista perto de mim: morreu no host
			else:
				c.queue_free() # só saiu do alcance
		_puppets.erase(id)


func _create(id: String, a: Array) -> Creature:
	var c: Creature
	if a.size() > 9 and a[8] == "B":
		var d := Game.dungeons.by_id(a[9])
		if d.is_empty():
			return null
		var b := Boss.new()
		b.setup_boss(d, DungeonLayouts.theme_info(d["theme"]), Vector2i(Vector2(a[2]).round()))
		c = b
	else:
		c = Creature.new()
		c.setup(int(a[0]), Vector2i(Vector2(a[2]).round()), 0, int(a[1]))
	c.puppet = true
	c.net_id = id
	c.grid_pos = a[2]
	c._net_target = a[2]
	c.name = "Rede_" + id
	root.add_child(c)
	return c


## Host: golpe que um cliente deu num bicho.
func host_hit(peer: int, id: String, dmg: int, from: Vector2, knock: float) -> void:
	var c := instance_from_id(int(id)) as Creature
	if c == null or c.is_dead():
		return
	c.take_hit(dmg, from, knock, null)
	if c.is_dead():
		Net.send_xp(peer, int(c.info.get("xp", 5)))


func host_status(id: String, kind: String, a: float, b: float) -> void:
	var c := instance_from_id(int(id)) as Creature
	if c == null or c.is_dead():
		return
	match kind:
		"slow": c.slow(a)
		"stun": c.stun(a)
		"poison": c.poison(a, b, null)
