class_name PlayerCombat
extends Node2D
## Combate do jogador: mira com o mouse, ataca com a arma na mão.
##
## Qual arma: a do slot selecionado da barra rápida (slot vazio = mão livre).
## Clique esquerdo numa jazida ao alcance minera; fora disso, ataca.
## Poderes (estilo Albion): cada arma tem 3 espaços escolhidos na tecla K:
## clique esquerdo, clique direito (sem construção embaixo do mouse)/Q e R.
##
## Também cuida de levar dano: piscar, invencível por um instante e, se a
## vida acabar, voltar ao acampamento.
##
## Este nó é filho do Player e desenha a arma na mão, a barra de carga do arco
## e o "flash" de dano.

const HURT_INVULN := 0.6 ## s sem levar dano depois de um golpe
const DASH_SPEED := 18.0 ## tiles/s
const SWING_TIME := 0.2

var player: Player

const POWER_SLOTS := 3
## Recarga (s) de cada um dos 3 espaços de poder.
var _cd: Array[float] = [0.0, 0.0, 0.0]
var _charge_slot := -1
var _dash_damage := 10
## Testes: ponto do chão no lugar do mouse (null = usa o mouse).
var target_override: Variant = null
## Mira estilo Albion: poderes lançados num ponto (meteoro, chuva, chão em
## chamas, raio). Segurando a tecla mostra o alcance (círculo em volta) e a
## área no mouse; ao soltar, o personagem PARA e conjura por um instante.
const AIM_TYPES := {"meteor": 0.55, "rain": 0.4, "field": 0.4, "chain": 0.25} ## tipo -> tempo de conjuração (s)
var _aim_slot := -1 ## espaço sendo mirado (tecla segurada), ou -1
var _cast_left := 0.0
var _cast_total := 0.0
var _cast_slot := -1
var _cast_point := Vector2.ZERO
var _ind: AimIndicator ## desenha o alcance e a área no chão
var _sword_cursor := false
var _replaying := false ## repetindo o ataque de outro jogador (só o visual)
var remote_held := -1 ## outro jogador: item na mão dele (-1 = usar a mochila)
var _swing := 0.0 ## 0..1 animação do golpe (1 = acabou)
var _anim := 1.0 ## 0..1 animação do corpo atacando (sprite sheet)
var _anim_time := 0.3

## Animação do explorador atacando com cada arma (assets/characters/explorador_<nome>).
const ATTACK_ANIM := {
	Defs.Item.ESPADA: "atk_espada",
	Defs.Item.ARCO: "atk_arco",
	Defs.Item.CAJADO: "atk_cajado",
	Defs.Item.MACHADO: "atk_machado",
}
var _aim := Vector2.RIGHT ## direção da mira, na grade
var _charging := false
var _charge := 0.0
var _dash_left := 0.0
var _dash_dir := Vector2.ZERO
var _dash_hit: Array[Creature] = []
var _invuln := 0.0
var _flash := 0.0


func _ready() -> void:
	player.add_to_group("players")
	_swing = 1.0
	if player.is_local:
		_ind = AimIndicator.new()
		_ind.combat = self
		add_child(_ind)


func _exit_tree() -> void:
	if _sword_cursor:
		Input.set_custom_mouse_cursor(null)


## Conjurando um poder (parado, não anda).
func is_casting() -> bool:
	return _cast_left > 0.0


## A arma em uso (Defs.Item) ou NONE.
func weapon() -> int:
	var st := player.state
	var held := st.slot_item[st.selected_slot]
	if not player.is_local and remote_held >= 0:
		held = remote_held # o que o amigo segura (vem pela rede)
	return held if Defs.is_weapon(held) else Defs.Item.NONE


## A arma está na barra rápida selecionada (modo "só ataque")?
func weapon_in_hand() -> bool:
	return Defs.is_weapon(player.state.slot_item[player.state.selected_slot])


func is_dashing() -> bool:
	return _dash_left > 0.0


func _physics_process(delta: float) -> void:
	for i in POWER_SLOTS:
		_cd[i] = maxf(_cd[i] - delta, 0.0)
	_swing = minf(_swing + delta / SWING_TIME, 1.0)
	_anim = minf(_anim + delta / _anim_time, 1.0)
	_invuln = maxf(_invuln - delta, 0.0)
	_flash = maxf(_flash - delta * 4.0, 0.0)
	player.state.regen_mana(delta)
	position = player._draw_offset
	# Nas costas: atrás do corpo (menos olhando para cima, quando as costas
	# ficam viradas para a câmera).
	show_behind_parent = on_back() and player._sprite_row() != 1
	if _cast_left > 0.0:
		_cast_left -= delta
		player._facing = BuildingRenderer.iso(_cast_point - player.state.grid_pos)
		if _cast_left <= 0.0:
			_finish_cast()
	if _dash_left > 0.0:
		_do_dash(delta)
	if player.is_local:
		_local_input(delta)
	queue_redraw()


func _local_input(delta: float) -> void:
	var w := weapon()
	var blocked := Game.ui_blocking or Game.build_tool_active \
		or get_viewport().gui_get_hovered_control() != null
	_update_cursor(w != Defs.Item.NONE and not blocked)
	if w == Defs.Item.NONE or blocked:
		_charging = false
		_charge = 0.0
		_aim_slot = -1
		return
	if _cast_left > 0.0:
		return # conjurando: espera terminar
	_aim = _mouse_dir()
	var loadout := player.state.power_loadout(w)
	var mining_here := player.can_mine_hover # jazida ao alcance: o clique minera
	var want := [
		Input.is_action_pressed("minerar") and not mining_here,
		Input.is_action_pressed("especial") \
			or (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and Game.sim.building_at(player.hover_tile) == null),
		Input.is_action_pressed("poder_3"),
	]
	for i in POWER_SLOTS:
		var info := Defs.power_info(w, loadout[i])
		if info.is_empty():
			continue
		if AIM_TYPES.has(info["type"]):
			# Segura: mostra alcance e área. Solta: conjura no ponto.
			if want[i] and _cd[i] <= 0.0 and not _charging and not is_dashing() and (_aim_slot == -1 or _aim_slot == i):
				_aim_slot = i
			elif _aim_slot == i and not want[i]:
				_aim_slot = -1
				_start_cast(i, info)
			continue
		if info["type"] == "charge":
			# Segura para carregar, solta para atirar.
			if want[i] and _cd[i] <= 0.0 and (not _charging or _charge_slot == i):
				_charging = true
				_charge_slot = i
				_charge = minf(_charge + delta / info["charge_time"], 1.0)
				player._facing = BuildingRenderer.iso(_aim)
			elif _charging and _charge_slot == i:
				_charging = false
				if _charge >= 0.3:
					_cd[i] = info["cooldown"]
					_fire_charged(info)
				_charge = 0.0
			continue
		if want[i] and _cd[i] <= 0.0 and not is_dashing() and not _charging:
			_use_power(i, w, info)


## Quanto falta para o poder do espaço i voltar (0 = pronto, 1 = acabou de usar).
func cooldown_frac(i: int) -> float:
	var w := weapon()
	if w == Defs.Item.NONE:
		return 0.0
	var info := Defs.power_info(w, player.state.power_loadout(w)[i])
	var total: float = info.get("cooldown", 1.0)
	return clampf(_cd[i] / maxf(total, 0.01), 0.0, 1.0)


func _mouse_dir() -> Vector2:
	var m := player.get_global_mouse_position()
	var g := _world_to_grid(m)
	var d := g - player.state.grid_pos
	return d.normalized() if d.length_squared() > 0.0001 else _aim


static func _world_to_grid(w: Vector2) -> Vector2:
	var a := w.x / (Defs.TILE_W * 0.5) - 1.0 # x - y
	var b := w.y / (Defs.TILE_H * 0.5) - 1.0 # x + y
	return Vector2((a + b) / 2.0, (b - a) / 2.0)


# ===========================================================================
#  Ataques
# ===========================================================================

## Usa o poder do espaço i. Gasta mana e põe em recarga.
func _use_power(i: int, w: int, info: Dictionary) -> void:
	var t: String = info["type"]
	var here := player.state.grid_pos
	var chain_targets: Array[Creature] = []
	if t == "chain":
		chain_targets = _chain_targets(info)
		if chain_targets.is_empty():
			_say("Sem alvo", Color("c0c8d8"))
			_cd[i] = 0.3
			return
	var mana: float = info.get("mana", 0)
	if mana > 0 and not _replaying and not player.state.spend_mana(mana):
		_say("Sem mana", Color("6a9aff"))
		_cd[i] = 0.3
		return
	_cd[i] = info["cooldown"]
	_swing = 0.0
	_start_anim()
	if player.is_local and not _replaying and Net.active:
		Net.send_power({"k": "p", "i": i, "w": w, "id": str(player.state.power_loadout(w)[i]), "aim": _aim,
			"tg": _target_point(info.get("range", 8.0)), "at": player.state.grid_pos})
	player._facing = BuildingRenderer.iso(_aim)
	var parent := player.get_parent()
	var el: String = info.get("element", "")
	var tint: Color = Defs.ITEM_INFO[w].get("tint", Color("e0c080"))
	match t:
		"attack":
			_attack(w, info)
		"dash":
			_dash_left = info["dist"]
			_dash_dir = _aim
			_dash_damage = info["damage"]
			_dash_hit.clear()
			Sfx.play_at("dash", player.position)
			CombatFx.puff(parent, player.position, Color(0.85, 0.82, 0.75), 8, 40.0)
		"frost":
			for c in _creatures():
				if c.grid_pos.distance_to(here) <= info["radius"]:
					c.take_hit(info["damage"], here, 0.3, player.state)
					c.slow(info["slow_time"], player.state)
			CombatFx.spawn(parent, player.visual_position(), CombatFx.Kind.RING, Color("8ad8ff"), info["radius"] * Defs.TILE_W * 0.5)
			Vfx.sparks(parent, player.visual_position(), Color(0.8, 0.95, 1.0), 26, 140.0, 0.5)
			Vfx.flash(parent, player.position, Color(0.6, 0.85, 1.0), info["radius"] * Defs.TILE_W * 0.6, 0.45, 0.5)
			Vfx.scorch(parent, player.position, info["radius"] * Defs.TILE_W * 0.45, 3.0, Color(0.85, 0.95, 1.0))
			Sfx.play_at("frost", player.position)
		"slam":
			for c in _creatures():
				if c.grid_pos.distance_to(here) <= info["radius"]:
					c.take_hit(info["damage"], here, 0.8, player.state)
					c.stun(info["stun_time"], player.state)
			CombatFx.spawn(parent, player.visual_position(), CombatFx.Kind.RING, Color("d8b080"), info["radius"] * Defs.TILE_W * 0.5)
			CombatFx.puff(parent, player.position, Color(0.6, 0.5, 0.4), 16, 60.0)
			Vfx.smoke(parent, player.position, 10, info["radius"] * Defs.TILE_W * 0.45, Color(0.55, 0.47, 0.38, 0.5), 0.9)
			Vfx.scorch(parent, player.position, info["radius"] * Defs.TILE_W * 0.35, 3.0)
			Sfx.play_at("slam", player.position)
			Game.shake(5.0)
		"spin":
			for c in _creatures():
				if c.grid_pos.distance_to(here) <= info["radius"]:
					c.take_hit(info["damage"], here, 0.7, player.state)
			CombatFx.spawn(parent, player.visual_position(), CombatFx.Kind.SLASH, Color("e8ecf4"),
				info["radius"] * Defs.TILE_W * 0.55, 0.0, TAU)
			CombatFx.spawn(parent, player.visual_position(), CombatFx.Kind.SLASH, tint,
				info["radius"] * Defs.TILE_W * 0.4, PI, TAU)
			Sfx.play_at("swing", player.position, 0.0, 0.8)
		"poison":
			var half := deg_to_rad(info["arc"]) / 2.0
			for c in _creatures():
				var to: Vector2 = c.grid_pos - here
				if to.length() <= info["range"] + 0.3 and absf(_aim.angle_to(to)) <= half:
					c.take_hit(info["damage"], here, 0.2, player.state)
					c.poison(info["poison_dps"], info["poison_time"], player.state)
			CombatFx.spawn(parent, player.visual_position(), CombatFx.Kind.SLASH, Color("8ad84a"),
				info["range"] * Defs.TILE_W * 0.55, BuildingRenderer.iso(_aim).angle(), deg_to_rad(info["arc"]))
			Sfx.play_at("swing", player.position, 0.0, 1.3)
		"volley", "knives":
			var n: int = info["count"]
			for k in n:
				var a := deg_to_rad(lerpf(-info["spread"] / 2.0, info["spread"] / 2.0, k / float(maxi(n - 1, 1))))
				var p := _shot(_aim.rotated(a), info, tint)
				p.knock = 0.3
				if t == "knives":
					p.kind = Projectile.Kind.KNIFE
				else:
					p.bolt = true
				parent.add_child(p)
			Sfx.play_at("bow" if t == "volley" else "swing", player.position, 0.0, 0.8 if t == "volley" else 1.4)
		"wave":
			var p := _shot(_aim, info, tint.lerp(Color("bfe8ff"), 0.5))
			p.kind = Projectile.Kind.WAVE
			p.pierce = true
			p.knock = 0.5
			parent.add_child(p)
			Sfx.play_at("swing", player.position, 0.0, 0.7)
		"throw":
			var p := _shot(_aim, info, tint)
			p.kind = Projectile.Kind.SPEAR
			p.pierce = true
			p.knock = 0.6
			parent.add_child(p)
			Sfx.play_at("swing", player.position, 0.0, 0.6)
		"fire_arrow":
			var p := _shot(_aim, info, Color("ff8a3a"))
			p.ground_field = {"radius": info["field_radius"], "time": info["field_time"], "dps": info["dps"], "element": "fogo"}
			parent.add_child(p)
			Sfx.play_at("bow", player.position, 0.0, 0.9)
		"burst_shot":
			var n: int = info["count"]
			for k in n:
				if k == 0:
					_burst_arrow(info, tint)
				else:
					get_tree().create_timer(info["interval"] * k).timeout.connect(_burst_arrow.bind(info, tint))
		"explosive":
			var p := _shot(_aim, info, Color("ffb050"))
			p.bolt = true
			p.area = info["area"]
			p.knock = 0.6
			parent.add_child(p)
			Sfx.play_at("bow", player.position, 0.0, 0.7)
		"rain":
			PowerFx.rain(parent, _target_point(info["range"]), info, tint, player.state)
		"meteor":
			PowerFx.meteor(parent, _target_point(info["range"]), info, player.state)
			CombatFx.puff(parent, player.visual_position() + Vector2(0, -20), Defs.element_color(el, Color("ff7a2a")), 10, 50.0)
		"field":
			var at := _target_point(info["range"])
			PowerFx.field(parent, at, info["radius"], info["duration"], info["dps"], el, player.state)
			CombatFx.spawn(parent, Game.grid_to_world(at), CombatFx.Kind.RING, Defs.element_color(el, Color("b07ae8")), info["radius"] * Defs.TILE_W * 0.6)
			Sfx.play_at("magic", Game.grid_to_world(at), 0.0, 0.6)
		"chain":
			_chain(info, chain_targets, Defs.element_color(el, Color("b8a8ff")))
		"fissure":
			PowerFx.fissure(parent, here + _aim * 0.6, _aim, info, player.state)


## Ataque básico da arma (golpe ou tiro).
func _attack(w: int, a: Dictionary) -> void:
	var base := Defs.weapon_base(w)
	var parent := player.get_parent()
	if a["kind"] == "melee":
		var range_t: float = a["range"]
		var half := deg_to_rad(a["arc"]) / 2.0
		for c in _creatures():
			var to: Vector2 = c.grid_pos - player.state.grid_pos
			if to.length() <= range_t + 0.3 + c.hit_radius() and (absf(_aim.angle_to(to)) <= half or to.length() < c.hit_radius() + 0.5):
				c.take_hit(a["damage"], player.state.grid_pos, a["knock"], player.state)
		var col: Color = Defs.ITEM_INFO[w].get("tint", Color("e8ecf4") if base in [Defs.Item.ESPADA, Defs.Item.LANCA, Defs.Item.ADAGAS] else Color("d8b080"))
		CombatFx.spawn(parent, player.visual_position(), CombatFx.Kind.SLASH, col,
			range_t * Defs.TILE_W * 0.55, BuildingRenderer.iso(_aim).angle(), deg_to_rad(a["arc"]))
		Sfx.play_at("swing", player.position, 0.0, 1.25 if base == Defs.Item.ADAGAS else (0.8 if base == Defs.Item.MACHADO else 1.0))
		return
	var p := _shot(_aim, a, Defs.ITEM_INFO[w].get("tint", Color("e05a4a")))
	p.knock = a["knock"]
	p.area = a.get("area", 0.0)
	if base == Defs.Item.CAJADO:
		Sfx.play_at("magic", player.position)
		Vfx.flash(parent, player.visual_position() + BuildingRenderer.iso(_aim).normalized() * 8.0 + Vector2(0, -6), Defs.ITEM_INFO[w].get("tint", Color("b07ae8")), 10.0, 0.18, 1.0, 1.5)
		p.kind = Projectile.Kind.ORB
		p.color = Defs.ITEM_INFO[w].get("tint", Color("b07ae8"))
		# Cajado de fogo/gelo: o orbe deixa um pouco de fogo (ou gelo) no chão.
		var el := Defs.weapon_element(w)
		if el in ["fogo", "gelo"]:
			p.ground_field = {"radius": 0.9, "time": 2.0, "dps": maxi(2, int(round(a["damage"] * 0.35))), "element": el}
	else:
		p.bolt = base == Defs.Item.BESTA
		Sfx.play_at("bow", player.position, 0.0, 0.8 if p.bolt else 1.0)
	parent.add_child(p)


## Um tiro do jogador (ainda fora da árvore: ajuste e faça add_child).
func _shot(dir: Vector2, info: Dictionary, col: Color) -> Projectile:
	var p := Projectile.new()
	p.grid_pos = player.state.grid_pos + dir * 0.4
	p.dir = dir
	p.speed = info["speed"]
	p.max_range = info["range"]
	p.damage = info["damage"]
	p.knock = 0.2
	p.color = col
	p.owner_state = player.state
	return p


func _burst_arrow(info: Dictionary, col: Color) -> void:
	if not is_inside_tree():
		return
	var p := _shot(_aim.rotated(randf_range(-0.05, 0.05)), info, col)
	player.get_parent().add_child(p)
	Sfx.play_at("bow", player.position, -3.0, 1.15)


## Ponto do chão onde está o mouse, no máximo a "max_range" tiles do jogador.
func _target_point(max_range: float) -> Vector2:
	var g: Vector2 = target_override if target_override != null else _world_to_grid(player.get_global_mouse_position())
	var d := g - player.state.grid_pos
	if d.length() > max_range:
		d = d.normalized() * max_range
	return player.state.grid_pos + d


## Raio em cadeia: o primeiro é o bicho mais perto do mouse (ao alcance);
## depois pula para o mais perto de cada um, sem repetir.
func _chain_targets(info: Dictionary) -> Array[Creature]:
	var out: Array[Creature] = []
	var all := _creatures()
	var here := player.state.grid_pos
	var aim_at := _target_point(info["range"])
	var best: Creature = null
	var best_d := INF
	for c in all:
		if c.grid_pos.distance_to(here) > info["range"] + c.hit_radius():
			continue
		var d := c.grid_pos.distance_to(aim_at)
		if d < best_d:
			best_d = d
			best = c
	if best == null:
		return out
	out.append(best)
	for _j in int(info["jumps"]):
		var last := out[out.size() - 1]
		var nxt: Creature = null
		var nd := INF
		for c in all:
			if out.has(c):
				continue
			var d := c.grid_pos.distance_to(last.grid_pos)
			if d <= info["jump_range"] and d < nd:
				nd = d
				nxt = c
		if nxt == null:
			break
		out.append(nxt)
	return out


func _chain(info: Dictionary, targets: Array[Creature], col: Color) -> void:
	var pts := PackedVector2Array([player.visual_position() + Vector2(0, -6)])
	var dmg: float = info["damage"]
	for c in targets:
		pts.append(c.position + Vector2(0, -10))
		c.take_hit(int(round(dmg)), player.state.grid_pos, 0.15, player.state)
		dmg *= 0.85
	PowerFx.chain(player.get_parent(), pts, col)
	Sfx.play_at("magic", player.position, 0.0, 1.5)


func _fire_charged(sp: Dictionary) -> void:
	if player.is_local and not _replaying and Net.active:
		var w := weapon()
		Net.send_power({"k": "c", "i": _charge_slot, "w": w, "id": str(player.state.power_loadout(w)[maxi(_charge_slot, 0)]), "aim": _aim,
			"charge": _charge, "at": player.state.grid_pos})
	_swing = 0.0
	_start_anim()
	var p := _shot(_aim, sp, Color("f0c860"))
	p.damage = int(round(lerpf(sp["damage"] * 0.4, sp["damage"], _charge)))
	p.knock = 0.4
	p.pierce = _charge >= 0.99
	if p.pierce and sp.get("element", "") == "fogo":
		p.ground_field = {"radius": 1.0, "time": 2.5, "dps": 6, "element": "fogo"}
	player.get_parent().add_child(p)
	Sfx.play_at("bow", player.position, 0.0, 0.7)


func _do_dash(delta: float) -> void:
	var step := minf(DASH_SPEED * delta, _dash_left)
	var before := player.state.grid_pos
	player._move(_dash_dir * step)
	_dash_left -= step
	if player.state.grid_pos.distance_squared_to(before) < 0.0001:
		_dash_left = 0.0 # bateu em algo
	for c in _creatures():
		if not _dash_hit.has(c) and c.grid_pos.distance_to(player.state.grid_pos) <= 1.0:
			c.take_hit(_dash_damage, player.state.grid_pos, 0.6, player.state)
			_dash_hit.append(c)


func _creatures() -> Array[Creature]:
	var out: Array[Creature] = []
	for n in get_tree().get_nodes_in_group("creatures"):
		var c := n as Creature
		if c and not c.is_dead():
			out.append(c)
	return out


func _say(text: String, col: Color) -> void:
	CombatFx.spawn(player.get_parent(), player.visual_position() + Vector2(0, -10), CombatFx.Kind.NUMBER, col, 0, 0, 0, text)


# ===========================================================================
#  Levar dano
# ===========================================================================

## Um bicho acertou o jogador. Devolve false se estava invencível.
func hurt(amount: int, from: Vector2) -> bool:
	if amount <= 0:
		return false # tiro/área "de enfeite" (veio do host, o dano chega à parte)
	if not player.is_local:
		if Net.is_host:
			Net.send_hurt(player.state.peer_id, amount, from) # apanha na tela dele
			return true
		return false
	if _invuln > 0.0 or is_dashing() or player.is_rolling():
		return false
	amount = maxi(1, int(round(amount * (1.0 - player.state.defense()))))
	Sfx.play_at("hurt", player.position)
	Game.shake(3.0)
	_invuln = HURT_INVULN
	_flash = 1.0
	CombatFx.spawn(player.get_parent(), player.visual_position(), CombatFx.Kind.NUMBER, Color("ff6a5a"), 0, 0, 0, "-%d" % amount)
	# empurrãozinho para longe do bicho
	var away := player.state.grid_pos - from
	if away.length_squared() > 0.0001:
		player._move(away.normalized() * 0.35)
	if player.state.take_damage(amount):
		_respawn()
	return true


## Vida zerou: tudo o que estava na mochila cai numa sacola no lugar da
## morte (o que está vestido fica) e o jogador volta para casa com a vida cheia.
func _respawn() -> void:
	var st := player.state
	var bag := {}
	for i in PlayerState.INV_SIZE:
		if st.slot_item[i] != Defs.Item.NONE and st.slot_count[i] > 0:
			bag[st.slot_item[i]] = bag.get(st.slot_item[i], 0) + st.slot_count[i]
			st.slot_item[i] = Defs.Item.NONE
			st.slot_count[i] = 0
	if not bag.is_empty() and not Game.creative:
		Drops.spawn(st.grid_pos, bag, "bag")
		st.inventory_changed.emit()
	elif Game.creative:
		for item in bag:
			st.add_item(item, bag[item])
	Sfx.play("death")
	st.grid_pos = Vector2(st.home_tile)
	st.dungeon_id = "" # morreu na masmorra: volta lá para cima
	st.height_level = 0
	st.hp = st.max_hp
	st.mana = st.max_mana
	st.stats_changed.emit()
	_invuln = 2.0
	_dash_left = 0.0
	player._height_visual = 0.0
	player._update_position()
	Game.notify("Você desmaiou! Sua sacola ficou onde caiu." if not bag.is_empty() and not Game.creative else "Você desmaiou e voltou para casa.", Color("ffd27a"))


# ===========================================================================
#  Desenho: arma na mão, carga do arco, flash de dano
# ===========================================================================

func _draw() -> void:
	var w := weapon()
	if _flash > 0.0:
		# brilho vermelho em volta do boneco
		draw_circle(Vector2(0, -14), 13.0, Color(1, 0.2, 0.15, 0.3 * _flash))
	if w == Defs.Item.NONE or player.is_mining:
		return
	if attack_sheet():
		return # a arma já está desenhada na animação do corpo
	if hold_sheet(player._moving):
		return # pose segurando a arma: já vem desenhada no corpo
	if on_back():
		# Andando sem arte de "andar com arma": arma presa nas costas, na
		# diagonal, com a ponta/cabeça aparecendo por cima do ombro.
		var sd := 1.0 if player._facing.x >= 0.0 else -1.0
		_draw_art(w, Vector2(-sd * 3.0, -7), Vector2(-sd * 0.55, -1).normalized(), Vector2.ZERO, true)
		return
	var s := BuildingRenderer.iso(_aim).normalized()
	var side := 1.0 if player._facing.x >= 0.0 else -1.0
	var hand := Vector2(side * 5.0, -11)
	# Golpe: a arma gira de um lado ao outro da mira.
	var dir := s
	if _swing < 1.0:
		dir = s.rotated(lerpf(-1.1, 1.1, _swing) * side)
	elif not _charging:
		# parada: arma baixada ao lado do corpo, apontando para a frente
		match Defs.weapon_base(w):
			Defs.Item.CAJADO, Defs.Item.MACHADO:
				dir = Vector2(side * 0.25, -1).normalized() # em pé, cabeça para cima
				hand = Vector2(side * 8.0, -4)
			Defs.Item.ARCO:
				dir = Vector2(side, 0) # arco na vertical
				hand = Vector2(side * 5.0, -11)
			_:
				dir = Vector2(side, 0.75).normalized()
				hand = Vector2(side * 6.0, -8)
	if not _draw_art(w, hand, dir, s):
		_draw_code_weapon(w, hand, dir, s)
	if _charging:
		var r := Rect2(Vector2(-10, -36), Vector2(20, 3))
		draw_rect(r, Color(0, 0, 0, 0.6))
		var col := Color("f0c860") if _charge >= 0.99 else Color("e0e0e0")
		draw_rect(Rect2(r.position, Vector2(r.size.x * _charge, r.size.y)), col)


## Tamanho na mão e ponto de apoio (onde a mão segura, em fração do quadro).
## A arte vem na diagonal: cabo embaixo-esquerda, ponta em cima-direita.
const HOLD := {
	Defs.Item.ESPADA: {"scale": 0.72, "pivot": Vector2(0.16, 0.84)},
	Defs.Item.ARCO: {"scale": 0.75, "pivot": Vector2(0.5, 0.5)},
	Defs.Item.CAJADO: {"scale": 0.85, "pivot": Vector2(0.3, 0.7)},
	Defs.Item.MACHADO: {"scale": 0.75, "pivot": Vector2(0.2, 0.8)},
}


## Desenha a arma com a arte (assets/items). false se não houver arte.
func _draw_art(w: int, hand: Vector2, dir: Vector2, aim_s: Vector2, back := false) -> bool:
	var sh := UiStyle.item_sheet()
	var frame: int = Defs.ITEM_INFO[w].get("art", -1)
	if sh == null or frame < 0 or not HOLD.has(Defs.weapon_base(w)):
		return false
	var hold: Dictionary = HOLD[Defs.weapon_base(w)]
	var fw := float(sh.frame_w)
	var fh := float(sh.frame_h)
	var size: Vector2 = Vector2(fw, fh) / float(sh.detail) * float(hold["scale"])
	# O eixo da arte aponta para (1, -1): gira para apontar em "dir".
	var rot := dir.angle() + PI / 4.0
	if Defs.weapon_base(w) == Defs.Item.ARCO and not back:
		# Arco fica atravessado em relação à mira.
		var bow_dir := aim_s if (_charging or _swing < 1.0) else dir
		rot = bow_dir.angle() + PI / 4.0 - PI / 2.0
		hand += bow_dir * 3.0
	draw_set_transform(hand, rot, Vector2.ONE)
	var pivot: Vector2 = hold["pivot"] * size
	draw_texture_rect_region(sh.texture, Rect2(-pivot, size), Rect2(frame * fw, 0, fw, fh))
	draw_set_transform(Vector2.ZERO)
	return true


func _draw_code_weapon(w: int, hand: Vector2, dir: Vector2, s: Vector2) -> void:
	match Defs.weapon_base(w):
		Defs.Item.LANCA:
			draw_line(hand - dir * 6.0, hand + dir * 16.0, Color("7a5232"), 1.8)
			var tip := hand + dir * 16.0
			draw_colored_polygon(PackedVector2Array([tip + dir * 5.0, tip + dir.orthogonal() * 2.0, tip - dir.orthogonal() * 2.0]), Color("d8dce4"))
			draw_line(tip - dir * 1.0 + dir.orthogonal() * 2.5, tip - dir * 1.0 - dir.orthogonal() * 2.5, Color("b03a2a"), 1.2)
		Defs.Item.ADAGAS:
			for k in [-1.0, 1.0]:
				var h2 := hand + Vector2(k * 3.0 - 3.0, k * 1.5)
				var d2 := dir.rotated(k * 0.25)
				draw_line(h2, h2 + d2 * 2.5, Color("4a3020"), 2.0)
				draw_line(h2 + d2 * 2.5, h2 + d2 * 8.0, Color("e0e4ec"), 1.6)
		Defs.Item.BESTA:
			var bd := s if _swing < 1.0 else dir
			var c := hand + bd * 3.0
			draw_line(c - bd * 6.0, c + bd * 6.0, Color("6b4428"), 2.2)
			draw_line(c + bd * 4.0 + bd.orthogonal() * 6.0, c + bd * 4.0 - bd.orthogonal() * 6.0, Color("5a5a62"), 1.6)
			draw_line(c + bd * 4.0 + bd.orthogonal() * 6.0, c - bd * 1.0, Color("e8e0d0"), 0.7)
			draw_line(c + bd * 4.0 - bd.orthogonal() * 6.0, c - bd * 1.0, Color("e8e0d0"), 0.7)
		Defs.Item.ESPADA:
			draw_line(hand, hand + dir * 3.0, Color("6b4428"), 2.0)
			draw_line(hand + dir * 3.0 + dir.orthogonal() * 2.5, hand + dir * 3.0 - dir.orthogonal() * 2.5, Color("c9a040"), 1.5)
			draw_line(hand + dir * 3.0, hand + dir * 13.0, Color("c8ccd4"), 2.0)
			draw_line(hand + dir * 3.5, hand + dir * 12.0, Color("f4f6fa"), 0.8)
		Defs.Item.MACHADO:
			draw_line(hand - dir * 2.0, hand + dir * 12.0, Color("7a5232"), 2.0)
			var head := hand + dir * 10.0
			draw_colored_polygon(PackedVector2Array([head, head + dir.orthogonal() * 5.0 + dir * 2.0, head + dir.orthogonal() * 4.0 - dir * 3.0]), Color("9a8a7a"))
		Defs.Item.CAJADO:
			draw_line(hand - dir * 4.0, hand + dir * 12.0, Color("7a5232"), 2.0)
			var orb := hand + dir * 13.0
			draw_circle(orb, 3.5, Color(0.7, 0.5, 0.95, 0.35))
			draw_circle(orb, 2.2, Color("b07ae8"))
		Defs.Item.ARCO:
			var bow_dir := s if (_charging or _swing < 1.0) else dir
			var c := hand + bow_dir * 4.0
			var pts := PackedVector2Array()
			for i in 9:
				var a := lerpf(-1.2, 1.2, i / 8.0)
				pts.append(c + bow_dir.rotated(a) * 6.0 - bow_dir * 3.0)
			draw_polyline(pts, Color("a8743a"), 1.6)
			var pull := 3.0 * _charge
			draw_line(pts[0], c - bow_dir * (3.0 + pull), Color("e8e0d0"), 0.8)
			draw_line(pts[-1], c - bow_dir * (3.0 + pull), Color("e8e0d0"), 0.8)


# ===========================================================================
#  Animação do corpo atacando
# ===========================================================================

## Duração da animação: acompanha o tempo de recarga da arma (machado lento,
## espada rápida), entre 0,25 e 0,5 s.
func _start_anim() -> void:
	var w := weapon()
	var cd := 0.4
	if w != Defs.Item.NONE:
		cd = Defs.weapon_stats(w)["attack"]["cooldown"]
	_anim_time = clampf(cd * 0.8, 0.25, 0.5)
	_anim = 0.0


## Sprite sheet do corpo atacando, se estiver atacando agora (senão null).
func attack_sheet() -> CharacterSheet:
	var w := _anim_weapon()
	if not ATTACK_ANIM.has(w):
		return null
	if _anim >= 1.0 and not _charging and not is_dashing():
		return null
	return CharacterSheet.get_anim(ATTACK_ANIM[w], player.state.sex)


## Quadro (coluna) da animação: 0 preparo, 1 golpe, 2 continuação, 3 volta.
## Carregando o arco fica no quadro 1 (corda puxada); investida, no golpe.
func attack_col() -> int:
	if _charging:
		return 1
	if is_dashing():
		return 1
	return mini(int(_anim * 4.0), 3)


# ===========================================================================
#  Pose com a arma (parado / andando)
# ===========================================================================

## Quadro da animação de ataque usado como pose PARADO, segurando a arma.
## (O 1º quadro do machado é o machado acima da cabeça; o último é a pose de
## segurar.)
const HOLD_FRAME := {
	Defs.Item.ESPADA: 0,
	Defs.Item.ARCO: 0,
	Defs.Item.CAJADO: 0,
	Defs.Item.MACHADO: 3,
}


## Folha do corpo segurando a arma: andando usa "explorador_andar_<arma>" (se
## existir); parado usa um quadro da animação de ataque. null = sem pose.
func hold_sheet(moving: bool) -> CharacterSheet:
	var w := _anim_weapon()
	if not ATTACK_ANIM.has(w) or player.is_mining:
		return null
	if moving:
		var path: String = CharacterSheet.DEFAULT_PATH + "_andar_" + ATTACK_ANIM[w].trim_prefix("atk_")
		if ResourceLoader.exists(path + ".png"):
			return CharacterSheet.get_cached(path)
		# Sem arte de andar: usa a pose parada (o Player faz um balanço de passo).
	return CharacterSheet.get_anim(ATTACK_ANIM[w], player.state.sex)


func hold_col() -> int:
	return HOLD_FRAME.get(_anim_weapon(), 0)


## Andando, sem atacar e sem arte de "andar com a arma": a arma vai nas costas.
func on_back() -> bool:
	return weapon() != Defs.Item.NONE and player._moving and not player.is_mining \
		and attack_sheet() == null and hold_sheet(true) == null


## Existe a arte "explorador_andar_<arma>" para a arma atual?
func has_walk_art() -> bool:
	var w := _anim_weapon()
	if not ATTACK_ANIM.has(w):
		return false
	return ResourceLoader.exists(CharacterSheet.DEFAULT_PATH + "_andar_" + ATTACK_ANIM[w].trim_prefix("atk_") + ".png")


## Tipo da arma para as animações do corpo (níveis 2/3 usam a da básica).
## Lança, adagas e besta ainda não têm arte: ficam desenhadas em código.
func _anim_weapon() -> int:
	return Defs.weapon_base(weapon())


# ===========================================================================
#  Mira e conjuração (estilo Albion)
# ===========================================================================

## Poder em mira agora (tecla segurada), ou {} se nenhum.
func aiming_info() -> Dictionary:
	var w := weapon()
	if _aim_slot < 0 or w == Defs.Item.NONE:
		return {}
	return Defs.power_info(w, player.state.power_loadout(w)[_aim_slot])


## Começa a conjurar: guarda o ponto (já limitado ao alcance) e para o boneco.
func _start_cast(i: int, info: Dictionary) -> void:
	if player.state.mana < info.get("mana", 0):
		_say("Sem mana", Color("6a9aff"))
		_cd[i] = 0.3
		return
	if info["type"] == "chain" and _chain_targets(info).is_empty():
		_say("Sem alvo", Color("c0c8d8"))
		_cd[i] = 0.3
		return
	_cast_slot = i
	_cast_point = _target_point(info.get("range", 6.0))
	_cast_total = AIM_TYPES.get(info["type"], 0.3)
	_cast_left = _cast_total
	_start_anim()
	Sfx.play_at("magic", player.position, -8.0, 1.4)


func _finish_cast() -> void:
	var w := weapon()
	if w == Defs.Item.NONE or _cast_slot < 0:
		return
	var info := Defs.power_info(w, player.state.power_loadout(w)[_cast_slot])
	if info.is_empty():
		return
	var old: Variant = target_override
	target_override = _cast_point
	_aim = (_cast_point - player.state.grid_pos).normalized() if _cast_point != player.state.grid_pos else _aim
	_use_power(_cast_slot, w, info)
	target_override = old
	_cast_slot = -1


## Fração da conjuração (0 = começou, 1 = pronta), ou -1 se não está conjurando.
func cast_frac() -> float:
	return 1.0 - _cast_left / _cast_total if _cast_left > 0.0 and _cast_total > 0.0 else -1.0


## Cursor de espada em cima de um bicho (dá para atacar).
func _update_cursor(can: bool) -> void:
	var over := false
	if can:
		var g := _world_to_grid(player.get_global_mouse_position())
		for c in _creatures():
			# o desenho fica um pouco acima do pé: aceita também logo "acima" na tela
			if c.grid_pos.distance_to(g) <= c.hit_radius() + 0.55 or c.grid_pos.distance_to(g + Vector2(0.45, 0.45)) <= c.hit_radius() + 0.45:
				over = true
				break
	if over == _sword_cursor:
		return
	_sword_cursor = over
	if over:
		Input.set_custom_mouse_cursor(_sword_tex(), Input.CURSOR_ARROW, Vector2(2, 2))
	else:
		Input.set_custom_mouse_cursor(null)


static var _sword: ImageTexture


## Espadinha em pixel art (ponta no canto de cima à esquerda = ponto do clique).
static func _sword_tex() -> ImageTexture:
	if _sword:
		return _sword
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var out := Color("1a1410")
	var blade := Color("e8ecf4")
	var edge := Color("9aa2b4")
	var guard := Color("d8a840")
	var grip := Color("6a3a1c")
	# lâmina na diagonal, da ponta (2,2) até a guarda (19,19)
	for k in range(2, 20):
		for o: int in [-2, -1, 0, 1, 2]:
			var x := k + o
			var y := k - o
			if x < 0 or y < 0:
				continue
			var col := out if absi(o) == 2 else (edge if o == 1 else blade)
			if img.get_pixel(x, y).a == 0.0 or col != out:
				img.set_pixel(x, y, col)
	# guarda (perpendicular à lâmina)
	for o in range(-6, 7):
		for t: int in [-1, 0, 1]:
			var x := 20 + o + t
			var y := 20 - o + t
			if x >= 0 and y >= 0 and x < 32 and y < 32:
				img.set_pixel(x, y, out if absi(o) == 6 or t != 0 else guard)
	# cabo e pomo
	for k in range(21, 28):
		for o: int in [-1, 0, 1]:
			img.set_pixel(k + o, k - o, out if o != 0 else grip)
	for p in [Vector2i(28, 28), Vector2i(29, 28), Vector2i(28, 29), Vector2i(29, 29)]:
		img.set_pixel(p.x, p.y, guard)
	_sword = ImageTexture.create_from_image(img)
	return _sword


# ===========================================================================
#  Multijogador: repete aqui o ataque de outro jogador (só o efeito)
# ===========================================================================

## data: o que Net.send_power mandou. O dano não conta aqui (Creature._ghost):
## quem atacou já aplicou na tela dele.
func replay(data: Dictionary) -> void:
	var w := int(data.get("w", Defs.Item.NONE))
	var info := Defs.power_info(w, str(data.get("id", "")))
	if info.is_empty():
		return
	var st := player.state
	# a arma vai para a mão dele só durante o golpe (o host salva a mochila
	# dele: não pode ficar trocada)
	var keep_item: int = st.slot_item[st.selected_slot]
	var keep_count: int = st.slot_count[st.selected_slot]
	st.slot_item[st.selected_slot] = w
	st.slot_count[st.selected_slot] = 1
	if Defs.is_weapon(w):
		remote_held = w
	if data.has("at"):
		st.grid_pos = data["at"]
	_aim = data.get("aim", _aim)
	player._facing = BuildingRenderer.iso(_aim)
	_replaying = true
	target_override = data.get("tg", null)
	if data.get("k", "p") == "c":
		_charge = float(data.get("charge", 1.0))
		_fire_charged(info)
		_charge = 0.0
	else:
		_use_power(int(data.get("i", 0)), w, info)
	target_override = null
	_replaying = false
	st.slot_item[st.selected_slot] = keep_item
	st.slot_count[st.selected_slot] = keep_count
