class_name Loot
extends RefCounted
## Tabelas de tesouro das masmorras. Quanto maior o nível, mais e melhor.
## Cada função devolve {Defs.Item: quantidade}.

## Troféu de cada chefe (pelo tema da masmorra).
const TROPHIES := [
	Defs.Item.COROA_REI, Defs.Item.NUCLEO_GOLEM, Defs.Item.CORACAO_ENT,
	Defs.Item.PELE_YETI, Defs.Item.CHIFRE_DEMONIO, Defs.Item.FILACTERIO,
]

## Equipamento que pode sair de baú (raro) por faixa de nível.
const GEAR := {
	1: [Defs.Item.LANCA, Defs.Item.ADAGAS, Defs.Item.ARMADURA_1, Defs.Item.BOTAS_VENTO],
	3: [Defs.Item.BESTA, Defs.Item.ANEL_VIDA, Defs.Item.AMULETO_MANA, Defs.Item.ESPADA_2, Defs.Item.ARCO_2],
	5: [Defs.Item.CAJADO_2, Defs.Item.MACHADO_2, Defs.Item.ARMADURA_2],
}


static func _rng(seed_value: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


static func _add(out: Dictionary, item: int, n: int) -> void:
	if n > 0:
		out[item] = out.get(item, 0) + n


## Baú de sala: materiais, poções e às vezes um equipamento.
static func chest(level: int, theme: int, seed_value: int) -> Dictionary:
	var r := _rng(seed_value)
	var out := {}
	_add(out, Defs.Item.MINERIO_FERRO, r.randi_range(8, 16) + level * 3)
	_add(out, Defs.Item.MINERIO_COBRE, r.randi_range(6, 14) + level * 2)
	_add(out, Defs.Item.ESSENCIA, r.randi_range(2, 5) + level)
	if r.randf() < 0.6:
		_add(out, Defs.Item.POCAO_VIDA, r.randi_range(1, 2))
	if r.randf() < 0.4:
		_add(out, Defs.Item.POCAO_MANA, 1)
	if level >= 2:
		_add(out, Defs.Item.BARRA_FERRO, r.randi_range(2, 4) + level)
	if level >= 3:
		_add(out, Defs.Item.CRISTAL_PULSANTE, r.randi_range(2, 5))
	if level >= 4:
		_add(out, Defs.Item.METAL_VIVO, r.randi_range(2, 4))
	if r.randf() < 0.22 + 0.03 * level:
		var pool: Array = []
		for min_level: int in GEAR:
			if level >= min_level:
				pool.append_array(GEAR[min_level])
		_add(out, pool[r.randi() % pool.size()], 1)
	return out


## Tesouro do chefe: troféu garantido + muito material + boa chance de equipamento.
static func boss(level: int, theme: int, seed_value: int) -> Dictionary:
	var r := _rng(seed_value)
	var out := chest(level + 1, theme, seed_value + 1)
	_add(out, TROPHIES[clampi(theme, 0, TROPHIES.size() - 1)], 1)
	_add(out, Defs.Item.ESSENCIA, 8 + level * 3)
	_add(out, Defs.Item.POCAO_VIDA, 2)
	if level >= 4:
		_add(out, Defs.Item.LIGA_VIVA, r.randi_range(1, 3))
	var pool: Array = []
	for min_level: int in GEAR:
		if level + 1 >= min_level:
			pool.append_array(GEAR[min_level])
	_add(out, pool[r.randi() % pool.size()], 1)
	return out
