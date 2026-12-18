class_name DungeonState
extends RefCounted
## O que já aconteceu em cada masmorra (vai para o save, em Game.world_state):
##   "boss_dead_at": quando o chefe morreu (tempo de jogo; -1 = vivo)
##   "chests": índice do baú -> quando foi aberto
##   "killed": bicho (chave do spawner) -> quando morreu
## Tudo volta depois de um tempo, para dar para "farmar".

const BOSS_RESPAWN := 600.0 ## chefe e baús voltam 10 min (de jogo) depois
const MOB_RESPAWN := 300.0 ## bichos voltam 5 min depois


static func of(id: String) -> Dictionary:
	if not Game.world_state.has("dungeons"):
		Game.world_state["dungeons"] = {}
	var all: Dictionary = Game.world_state["dungeons"]
	if not all.has(id):
		all[id] = {"boss_dead_at": -1.0, "chests": {}, "killed": {}, "clears": 0}
	return all[id]


static func boss_dead(id: String) -> bool:
	var t := float(of(id)["boss_dead_at"])
	return t >= 0.0 and Game.play_time - t < BOSS_RESPAWN


static func mark_boss_dead(id: String) -> void:
	var s := of(id)
	s["boss_dead_at"] = Game.play_time
	s["clears"] = int(s.get("clears", 0)) + 1


static func chest_opened(id: String, index: int) -> bool:
	var c: Dictionary = of(id)["chests"]
	return c.has(index) and Game.play_time - float(c[index]) < BOSS_RESPAWN


static func mark_chest(id: String, index: int) -> void:
	of(id)["chests"][index] = Game.play_time


static func mob_dead(id: String, key: String) -> bool:
	var k: Dictionary = of(id)["killed"]
	return k.has(key) and Game.play_time - float(k[key]) < MOB_RESPAWN


static func mark_mob(id: String, key: String) -> void:
	of(id)["killed"][key] = Game.play_time


## Quantas vezes o chefe desta masmorra já foi derrotado.
static func clears(id: String) -> int:
	return int(of(id).get("clears", 0))
