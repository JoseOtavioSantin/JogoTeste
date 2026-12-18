class_name CreatureSpawner
extends Node
## Espalha bichos pelo mapa. Cada chunk, quando carrega, sorteia seus bichos
## de forma determinística (seed do mundo + coordenada do chunk): o mesmo
## mundo tem os mesmos bichos nos mesmos lugares (bom para o multiplayer).
## Quando o chunk sai da memória, os bichos dele somem junto.
##
## Perto do acampamento não nasce nada, para o começo ser tranquilo.

const PACKS_PER_CHUNK := Vector2i(0, 3) ## grupos por chunk (mín, máx)
const SAFE_RADIUS := 14.0 ## tiles em volta do acampamento sem bichos
const TRIES := 10 ## tentativas de achar chão para cada grupo
const DUNGEON_PACKS := Vector2i(2, 4) ## grupos por chunk dentro das masmorras
const DUNGEON_SAFE := 9.0 ## tiles em volta da escada de entrada sem bichos

var chunks: ChunkManager
var root: Node2D ## onde os bichos entram (o nó com Y-sort)
var players: Array[PlayerState] = []

var _by_chunk: Dictionary[Vector2i, Array] = {}


func _ready() -> void:
	chunks.chunk_loaded.connect(_on_loaded)
	chunks.chunk_unloaded.connect(_on_unloaded)
	for cc: Vector2i in chunks.loaded:
		_on_loaded(cc)


func all() -> Array[Creature]:
	var out: Array[Creature] = []
	for list in _by_chunk.values():
		for c in list:
			if is_instance_valid(c) and not c.is_dead():
				out.append(c)
	return out


func _on_unloaded(cc: Vector2i) -> void:
	for c in _by_chunk.get(cc, []):
		if is_instance_valid(c):
			c.queue_free()
	_by_chunk.erase(cc)


func _on_loaded(cc: Vector2i) -> void:
	if Net.is_client():
		return # no multijogador os bichos vêm do host (MobSync)
	if _by_chunk.has(cc):
		return
	var chunk: Chunk = chunks.loaded[cc]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([Game.world_seed, cc.x, cc.y, "bichos"])
	var list: Array = []
	# Masmorra: mais grupos, com o nível dela; mortos só voltam depois de um tempo.
	var in_dungeon := not Game.dungeons.dungeon_at(cc * Chunk.SIZE + Vector2i(Chunk.SIZE / 2, Chunk.SIZE / 2)).is_empty()
	var range_packs := DUNGEON_PACKS if in_dungeon else PACKS_PER_CHUNK
	var packs := rng.randi_range(range_packs.x, range_packs.y)
	var index := 0 # número do bicho no chunk (chave estável para "já morreu")
	for _p in packs:
		var spot := _find_spot(chunk, cc, rng)
		if spot.is_empty():
			continue
		var tile: Vector2i = spot["tile"]
		var type: int = spot["type"]
		var pack: Vector2i = Defs.CREATURE_INFO[type]["pack"]
		var d_here := Game.dungeons.dungeon_at(tile)
		for k in rng.randi_range(pack.x, pack.y):
			var t := tile + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
			if chunks.get_walk_level(t) != 0:
				t = tile
			var seed_c := rng.randi()
			index += 1
			var lvl := 1
			var on_death := Callable()
			if not d_here.is_empty():
				var key := "%d,%d,%d" % [cc.x, cc.y, index]
				var did: String = d_here["id"]
				if DungeonState.mob_dead(did, key):
					continue
				on_death = func() -> void: DungeonState.mark_mob(did, key)
				lvl = int(d_here["level"])
			var c := Creature.new()
			c.setup(type, t, seed_c, lvl)
			c.on_death = on_death
			c.players = players
			c.name = "Bicho_%d_%d_%d" % [cc.x, cc.y, list.size()]
			root.add_child(c)
			list.append(c)
	_by_chunk[cc] = list


## Escolhe um tile de chão no chunk e uma espécie que combine com ele.
func _find_spot(chunk: Chunk, cc: Vector2i, rng: RandomNumberGenerator) -> Dictionary:
	for _t in TRIES:
		var i := rng.randi_range(0, Chunk.SIZE * Chunk.SIZE - 1)
		var tile := cc * Chunk.SIZE + Vector2i(i % Chunk.SIZE, i / Chunk.SIZE)
		if Vector2(tile).distance_to(Vector2(Game.CORE_ORIGIN)) < SAFE_RADIUS:
			continue
		if Defs.walk_level(chunk.ground[i], chunk.feature[i]) != 0:
			continue
		if Game.dungeons.is_blocked(tile):
			continue
		if chunk.biome[i] == Defs.Biome.MASMORRA and not _dungeon_spot_ok(tile):
			continue
		var options: Array[int] = []
		var weights: Array[float] = []
		var total := 0.0
		for type: int in Defs.CREATURE_INFO:
			var info: Dictionary = Defs.CREATURE_INFO[type]
			if info["biome"] == chunk.biome[i] and info["grounds"].has(chunk.ground[i]):
				options.append(type)
				weights.append(info["weight"])
				total += info["weight"]
		if options.is_empty():
			continue
		var r := rng.randf() * total
		for k in options.size():
			r -= weights[k]
			if r <= 0.0:
				return {"tile": tile, "type": options[k]}
		return {"tile": tile, "type": options[-1]}
	return {}


## Dentro da masmorra: longe da escada de entrada e fora da sala do chefe.
func _dungeon_spot_ok(tile: Vector2i) -> bool:
	var d := Game.dungeons.dungeon_at(tile)
	if d.is_empty():
		return false
	var lay := DungeonLayouts.get_layout(d["theme"])
	var local := tile - DungeonSites.to_world(d, Vector2i.ZERO)
	if Vector2(local).distance_to(Vector2(lay.spawn)) < DUNGEON_SAFE:
		return false
	return not lay.boss_room.grow(2).has_point(local)
