class_name PlayerState
extends RefCounted
## Estado de UM jogador, só dados (sem Node). Quem manda nele é o host:
## os clientes só recebem cópias. Separado do Node "Player" (que só anda e
## desenha) para que a lógica funcione igual num servidor headless.
##
## Já tem os campos do RPG planejado (vida, XP/nível, equipamento, home), mesmo
## que alguns só sejam usados nas próximas etapas.

signal inventory_changed
signal stats_changed
## Emitido quando um item ENTRA no inventário (para o aviso "+1 Cobre" na tela).
signal item_added(item: int, count: int)
## Emitido quando o jogador guarda itens no núcleo (Item -> quantidade).
signal items_deposited(items: Dictionary)
## Subiu de nível (para o aviso e o som).
signal leveled_up(new_level: int)

# --- Layout do inventário ------------------------------------------------------
## Slots 0..HOTBAR_SIZE-1 = barra rápida; o resto = mochila.
const HOTBAR_SIZE := 8
const INV_SIZE := 32
## Índices de slot >= EQUIP_BASE são de equipamento (EQUIP_BASE + posição em Defs.EQUIP_SLOTS).
const EQUIP_BASE := 100

var peer_id: int = 1 ## id de rede (1 = host)
var display_name := "Explorador"
var color := Color("e0b050") ## cor da roupa (CharacterSheet.OUTFIT_COLORS; a 1ª = original)
var sex := "m" ## "m" explorador, "f" exploradora

## Posição na grade (contínua, em tiles). É a "verdade" da posição;
## a posição na tela sai de Game.grid_to_world(grid_pos).
var grid_pos := Vector2.ZERO
## Em que altura o jogador está pisando (0 = chão, 1..4 = em cima da montanha).
var height_level := 0

# --- Vida e progressão -------------------------------------------------------
var max_hp := 100
var hp := 100
var max_mana := 50
var mana := 50.0 ## float: regenera aos poucos
const MANA_REGEN := 4.0 ## por segundo
var level := 1
var xp := 0 ## XP acumulado no nível atual; libera áreas no futuro (masmorras)

# --- Itens -------------------------------------------------------------------
## Inventário em SLOTS (como numa mochila de RPG): dois arrays paralelos,
## item (Defs.Item) e quantidade. Slot vazio = item NONE.
var slot_item := PackedInt32Array()
var slot_count := PackedInt32Array()
## Equipamento: nome do slot ("arma", "armadura", "acessorio") -> Defs.Item.
## Espada/arco/cajado virão depois.
var equipment: Dictionary[String, int] = {}
## Poderes escolhidos (tecla K): tipo de arma (Defs.Item, em texto) -> 3 ids.
var powers: Dictionary = {}
signal powers_changed
## Slot da barra rápida selecionado (teclas 1..8).
var selected_slot := 0

## "Home": onde o jogador renasce ao morrer (o núcleo, depois uma cama/base).
var home_tile := Vector2i.ZERO

## Masmorra onde o jogador está ("" = no mapa normal) e onde ele volta ao sair.
var dungeon_id := ""
var dungeon_return := Vector2.ZERO


func _init() -> void:
	slot_item.resize(INV_SIZE)
	slot_count.resize(INV_SIZE)
	for s in Defs.EQUIP_SLOTS:
		equipment[s] = Defs.Item.NONE


## Recebe dano. Devolve true se a vida chegou a zero.
func take_damage(amount: int) -> bool:
	hp = maxi(hp - amount, 0)
	stats_changed.emit()
	return hp == 0


func spend_mana(amount: float) -> bool:
	if mana < amount:
		return false
	mana -= amount
	stats_changed.emit()
	return true


func regen_mana(delta: float) -> void:
	if mana < max_mana:
		mana = minf(mana + mana_regen_rate() * delta, max_mana)
		stats_changed.emit()
	var hr := _equip_sum("regen")
	if hr > 0.0 and hp < max_hp:
		_hp_acc += hr * delta
		if _hp_acc >= 1.0:
			hp = mini(hp + int(_hp_acc), max_hp)
			_hp_acc -= int(_hp_acc)
			stats_changed.emit()


func xp_to_next_level() -> int:
	return 100 * level


func add_xp(amount: int) -> void:
	xp += amount
	var up := false
	while xp >= xp_to_next_level():
		xp -= xp_to_next_level()
		level += 1
		up = true
	if up:
		recompute_stats()
		hp = max_hp # subir de nível cura tudo
		mana = max_mana
		leveled_up.emit(level)
	stats_changed.emit()


## Coloca itens coletados no inventário. A MOCHILA vem primeiro (completa
## pilhas do mesmo item, depois usa slots vazios); a barra rápida só recebe
## item coletado quando a mochila está cheia: ela é do jogador organizar,
## arrastando o que quer usar. Retorna quanto NÃO coube (0 = tudo).
func add_item(item: int, count := 1) -> int:
	var left := count
	var max_stack := Defs.item_stack(item)
	for part in [range(HOTBAR_SIZE, INV_SIZE), range(0, HOTBAR_SIZE)]:
		for i in part:
			if left == 0:
				break
			if slot_item[i] == item and slot_count[i] < max_stack:
				var put := mini(left, max_stack - slot_count[i])
				slot_count[i] += put
				left -= put
		for i in part:
			if left == 0:
				break
			if slot_item[i] == Defs.Item.NONE:
				var put := mini(left, max_stack)
				slot_item[i] = item
				slot_count[i] = put
				left -= put
	if left < count:
		item_added.emit(item, count - left)
		inventory_changed.emit()
	return left


## Cabe pelo menos 1 desse item?
func can_add(item: int) -> bool:
	for i in INV_SIZE:
		if slot_item[i] == Defs.Item.NONE:
			return true
		if slot_item[i] == item and slot_count[i] < Defs.item_stack(item):
			return true
	return false


## Tira itens (dos últimos slots para os primeiros). false = não tinha o bastante.
func remove_item(item: int, count := 1) -> bool:
	if count_of(item) < count:
		return false
	var left := count
	for i in range(INV_SIZE - 1, -1, -1):
		if left == 0:
			break
		if slot_item[i] == item:
			var take := mini(left, slot_count[i])
			slot_count[i] -= take
			left -= take
			if slot_count[i] == 0:
				slot_item[i] = Defs.Item.NONE
	inventory_changed.emit()
	return true


func count_of(item: int) -> int:
	var total := 0
	for i in INV_SIZE:
		if slot_item[i] == item:
			total += slot_count[i]
	return total


# --- Slots genéricos (inventário OU equipamento) ------------------------------

func is_equip_index(index: int) -> bool:
	return index >= EQUIP_BASE and index < EQUIP_BASE + Defs.EQUIP_SLOTS.size()


func is_valid_index(index: int) -> bool:
	return (index >= 0 and index < INV_SIZE) or is_equip_index(index)


func get_slot(index: int) -> Vector2i: ## x = item, y = quantidade
	if is_equip_index(index):
		var it: int = equipment[Defs.EQUIP_SLOTS[index - EQUIP_BASE]]
		return Vector2i(it, 1 if it != Defs.Item.NONE else 0)
	return Vector2i(slot_item[index], slot_count[index])


func _set_slot(index: int, item: int, count: int) -> void:
	if count <= 0:
		item = Defs.Item.NONE
		count = 0
	if is_equip_index(index):
		equipment[Defs.EQUIP_SLOTS[index - EQUIP_BASE]] = item
		recompute_stats()
	else:
		slot_item[index] = item
		slot_count[index] = count


## O item pode ficar nesse slot? (equipamento só aceita item do tipo certo)
func accepts(index: int, item: int) -> bool:
	if item == Defs.Item.NONE or not is_equip_index(index):
		return true
	return Defs.item_equip_slot(item) == Defs.EQUIP_SLOTS[index - EQUIP_BASE]


## Arrasta o conteúdo de "from" para "to": junta pilhas iguais, senão troca.
## Retorna false se o movimento não é permitido (o host usa isto para validar).
func move_slot(from: int, to: int) -> bool:
	if from == to or not is_valid_index(from) or not is_valid_index(to):
		return false
	var a := get_slot(from)
	var b := get_slot(to)
	if a.x == Defs.Item.NONE:
		return false
	# Mesmo item: completa a pilha do destino.
	if a.x == b.x and not is_equip_index(to):
		var space := Defs.item_stack(a.x) - b.y
		var put := mini(space, a.y)
		if put <= 0:
			return false
		_set_slot(to, b.x, b.y + put)
		_set_slot(from, a.x, a.y - put)
	else:
		# Troca, se cada item aceitar o slot onde vai parar.
		if not accepts(to, a.x) or not accepts(from, b.x):
			return false
		if is_equip_index(to) and a.y > 1:
			return false # equipamento: um item por vez
		_set_slot(to, a.x, a.y)
		_set_slot(from, b.x, b.y)
	inventory_changed.emit()
	return true


## Destino do "Shift + clique": barra rápida <-> mochila; equipamento -> mochila;
## item equipável -> slot de equipamento dele. -1 = não tem para onde ir.
func quick_move_target(from: int) -> int:
	var it := get_slot(from).x
	if it == Defs.Item.NONE:
		return -1
	var eq := Defs.item_equip_slot(it)
	if not is_equip_index(from) and eq != "":
		var e := EQUIP_BASE + Defs.EQUIP_SLOTS.find(eq)
		if get_slot(e).x == Defs.Item.NONE:
			return e
	var range_to: Array = range(HOTBAR_SIZE, INV_SIZE) # padrão: para a mochila
	if from >= HOTBAR_SIZE and from < INV_SIZE:
		range_to = range(0, HOTBAR_SIZE)
	# Primeiro uma pilha do mesmo item com espaço, depois um slot vazio.
	if not is_equip_index(from):
		for i in range_to:
			if slot_item[i] == it and slot_count[i] < Defs.item_stack(it):
				return i
	for i in range_to:
		if slot_item[i] == Defs.Item.NONE:
			return i
	return -1


## Escolhe o slot da barra rápida (teclas 1..8). Só visual por enquanto;
## depois o item selecionado será a construção/arma "na mão".
func select_slot(i: int) -> void:
	if i >= 0 and i < HOTBAR_SIZE and i != selected_slot:
		selected_slot = i
		inventory_changed.emit()


## Armas do começo nas teclas 1 a 4 da barra rápida: espada, arco, cajado e
## machado. A arma usada é a do slot selecionado (slot vazio = mão livre).
func give_starter_kit() -> void:
	_set_slot(0, Defs.Item.ESPADA, 1)
	_set_slot(1, Defs.Item.ARCO, 1)
	_set_slot(2, Defs.Item.CAJADO, 1)
	_set_slot(3, Defs.Item.MACHADO, 1)
	_set_slot(4, Defs.Item.PICARETA_1, 1)
	inventory_changed.emit()


# --- Save ----------------------------------------------------------------------
## Campos salvos como estão (o resto tem tratamento próprio em save_data).
const SAVE_PROPS := ["display_name", "color", "sex", "grid_pos", "height_level", "max_hp", "hp",
	"max_mana", "mana", "level", "xp", "slot_item", "slot_count", "selected_slot",
	"home_tile", "dungeon_id", "dungeon_return"]

## Já foi posto no mundo (save carregado): não volta para a home ao abrir a cena.
var placed := false


func save_data() -> Dictionary:
	var d := {}
	for k in SAVE_PROPS:
		d[k] = get(k)
	var eq := {}
	for s in equipment:
		eq[s] = equipment[s]
	d["equipment"] = eq
	d["powers"] = powers.duplicate(true)
	return d


func load_data(d: Dictionary) -> void:
	for k in SAVE_PROPS:
		if d.has(k):
			set(k, d[k])
	powers = d.get("powers", {}).duplicate(true)
	var eq: Dictionary = d.get("equipment", {})
	for s in eq:
		if equipment.has(s):
			equipment[s] = int(eq[s])
	if slot_item.size() < INV_SIZE: # save antigo com menos slots
		slot_item.resize(INV_SIZE)
		slot_count.resize(INV_SIZE)
	# Save de antes das picaretas: ganha uma de pedra.
	var has_pick := false
	for it in slot_item:
		if Defs.pick_tier(it) > 0:
			has_pick = true
	if not has_pick:
		add_item(Defs.Item.PICARETA_1)
	placed = true
	recompute_stats()
	inventory_changed.emit()
	stats_changed.emit()


# --- Atributos (nível + equipamento) -----------------------------------------
const BASE_HP := 100
const BASE_MANA := 50
const HP_PER_LEVEL := 10
const MANA_PER_LEVEL := 5
const DAMAGE_PER_LEVEL := 0.04 ## +4% de dano por nível
var _hp_acc := 0.0


## Soma um atributo de todo o equipamento (ex.: "max_hp", "defense").
func _equip_sum(key: String) -> float:
	var total := 0.0
	for s in equipment:
		var it: int = equipment[s]
		if it != Defs.Item.NONE:
			total += float(Defs.ITEM_INFO.get(it, {}).get(key, 0.0))
	return total


## Vida/mana máximas a partir do nível e do equipamento.
func recompute_stats() -> void:
	max_hp = BASE_HP + (level - 1) * HP_PER_LEVEL + int(_equip_sum("max_hp"))
	max_mana = BASE_MANA + (level - 1) * MANA_PER_LEVEL + int(_equip_sum("max_mana"))
	hp = mini(hp, max_hp)
	mana = minf(mana, max_mana)
	stats_changed.emit()


## Fração do dano que a armadura segura (0..0.8).
func defense() -> float:
	return clampf(_equip_sum("defense"), 0.0, 0.8)


func speed_mult() -> float:
	return 1.0 + _equip_sum("speed")


func damage_mult() -> float:
	return 1.0 + (level - 1) * DAMAGE_PER_LEVEL


func mana_regen_rate() -> float:
	return MANA_REGEN + _equip_sum("mana_regen")


# --- Poderes das armas -----------------------------------------------------------

## Os 3 poderes em uso com esta arma (clique esquerdo, clique direito/Q, R).
func power_loadout(item: int) -> Array:
	var key := str(Defs.weapon_base(item))
	var pool := Defs.power_pool(item)
	var out: Array = Defs.default_powers(item)
	var saved: Array = powers.get(key, [])
	for i in mini(saved.size(), 3):
		if str(saved[i]) in pool:
			out[i] = str(saved[i])
	return out


## Põe um poder num dos 3 espaços (se já estava em outro, os dois trocam).
func set_power(item: int, slot: int, id: String) -> void:
	if not id in Defs.power_pool(item) or slot < 0 or slot > 2:
		return
	var cur := power_loadout(item)
	var old: int = cur.find(id)
	if old >= 0 and old != slot:
		cur[old] = cur[slot]
	cur[slot] = id
	powers[str(Defs.weapon_base(item))] = cur
	powers_changed.emit()
