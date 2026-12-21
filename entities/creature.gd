class_name Creature
extends Node2D
## Um bicho andando pelo mapa. Anda na grade (como o jogador), só no chão
## (nível 0) e só nos tipos de chão do seu bioma ("grounds" no Defs), sem
## se afastar muito de onde nasceu.
##
## Comportamento simples, por estados:
##   PARADO  -> fica um tempo à toa e escolhe um ponto perto para passear
##   ANDANDO -> vai até o ponto
##   FUGINDO -> (pacíficos) jogador chegou perto: corre para longe
##   CACANDO -> (hostis) jogador perto: vai atrás dele (o ataque vem com o combate)
##
## Desenho: usa a sprite sheet "assets/creatures/<sprite>" (4 linhas: baixo,
## cima, esquerda, direita; 4 quadros) se existir; senão um bicho de placeholder.

enum State { PARADO, ANDANDO, FUGINDO, CACANDO }

const RADIUS := 0.22
const HOME_RANGE := 9.0 ## quanto se afasta de onde nasceu (tiles)
const GIVE_UP := 14.0 ## caçando: desiste se o jogador passar disso
const STOP_DIST := 1.1 ## caçando: para a esta distância do jogador
const WALK_FPS := 7.0
const WALK_CYCLE := [1, 2, 3, 2]
const SPRITE_DIR := "res://assets/creatures/"

var type := Defs.Creature.LEBRE
var grid_pos := Vector2.ZERO
var home := Vector2.ZERO
var hp := 1
var players: Array[PlayerState] = []

var info: Dictionary
## De que é feito (carne, madeira, osso...): define as armas fortes contra ele.
var body_type := ""
## Altura em que pisa (0 = chão; sobe 1 nível por vez, como o jogador).
var height_level := 0
var _height_visual := 0.0
var _draw_off := Vector2.ZERO ## deslocamento do desenho (em cima de morro)
var _state := State.PARADO
var _timer := 0.0
var _target := Vector2.ZERO
var _facing := Vector2(0, 1)
var _moving := false
var _walk_time := 0.0
var _rng := RandomNumberGenerator.new()
var _sheet: CharacterSheet
var _fade := 0.0 ## aparece suave quando o tile é descoberto

# --- Combate -----------------------------------------------------------------
const KNOCK_SPEED := 9.0 ## tiles/s do empurrão
var _dead := false
var _death_t := 0.0
var _flash := 0.0 ## pisca branco ao levar golpe
var _show_hp := 0.0 ## barra de vida aparece um tempo depois do golpe
var _slow_t := 0.0
var _stun_t := 0.0
var _knock := Vector2.ZERO ## empurrão pendente (tiles, na grade)
var _attack_t := 0.0 ## tempo até poder morder de novo
var _lunge := 0.0 ## animação do bote

## Nível (masmorras mais longe = bichos mais fortes).
const LEVEL_HP := 0.45 ## +45% de vida por nível
const LEVEL_DMG := 0.3 ## +30% de dano por nível
var level := 1
var max_hp := 1
## Veneno (adagas): dano por segundo até acabar o tempo.
var _poison_dps := 0.0
var _poison_t := 0.0
var _poison_acc := 0.0
var _poison_by: PlayerState
var _dot_hit := false ## golpe do veneno/queimadura (sem bônus de elemento)
## Quem morreu chama isto (o spawner das masmorras anota para não renascer logo).
var on_death: Callable
## Ataque à base: anda até raid_target (o acampamento) e rouba do estoque.
var raid := false
var raid_target := Vector2.ZERO
var _detour_t := 0.0 ## contornando um obstáculo (s)
var _detour_side := 1.0
## Rede: no cliente o bicho é um "boneco" que só copia o que o host manda.
var puppet := false
var net_id := ""
var _net_target := Vector2.ZERO
var _idle_acc := 0.0
## Vitrine (tecla F8): anda sem sair do lugar, virando para as 4 direções,
## sem atacar nem fugir. Só para ver a arte.
var showcase := false


func setup(p_type: int, tile: Vector2i, seed_value: int, p_level := 1) -> void:
	type = p_type
	info = Defs.CREATURE_INFO[type]
	body_type = Defs.CREATURE_MATERIAL.get(type, "")
	grid_pos = Vector2(tile)
	home = grid_pos
	level = p_level
	max_hp = int(round(info["hp"] * (1.0 + LEVEL_HP * (level - 1))))
	hp = max_hp
	_rng.seed = seed_value
	_timer = _rng.randf_range(0.0, 3.0)
	_walk_time = _rng.randf() * 10.0


func _ready() -> void:
	add_to_group("creatures")
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var path: String = SPRITE_DIR + info["sprite"]
	if ResourceLoader.exists(path + ".png"):
		_sheet = CharacterSheet.get_cached(path)
	position = Game.grid_to_world(grid_pos)


func is_dead() -> bool:
	return _dead


## Levou um golpe: perde vida, pisca, é empurrado para longe de "from".
## Pacíficos fogem; hostis vão atrás de quem bateu. Morrendo, dá XP.
func take_hit(dmg: int, from: Vector2, knock: float, attacker: PlayerState) -> void:
	if _dead:
		return
	if _ghost(attacker):
		# Golpe de outro jogador repetido aqui só para ver: o dano já foi
		# contado na tela dele.
		_flash = 1.0
		_show_hp = 3.0
		Vfx.hit(get_parent(), position + Vector2(0, -info.get("height", 16) * 0.5))
		return
	var eff := 1.0 # arma forte/fraca contra o material do bicho
	if attacker and not _dot_hit:
		eff = Defs.damage_vs(attacker.slot_item[attacker.selected_slot], body_type)
		dmg = maxi(1, int(round(dmg * attacker.damage_mult() * eff)))
		# Efeito do elemento: fogo queima (dano por segundo), gelo deixa lento.
		match Defs.weapon_element(attacker.slot_item[attacker.selected_slot]):
			"fogo":
				if body_type != "fogo":
					poison(maxf(2.0, dmg * 0.15), 3.0, attacker)
			"gelo":
				if body_type != "gelo":
					slow(1.5)
	elif attacker:
		dmg = maxi(1, int(round(dmg * attacker.damage_mult())))
	var num_col := Color("ffb040") if eff >= 1.5 else (Color("9a9a9a") if eff <= 0.75 else Color("fff2d8"))
	var num_txt := str(dmg) + ("!" if eff >= 1.5 else "")
	if puppet: # cliente: mostra o golpe e manda para o host aplicar
		_flash = 1.0
		_show_hp = 3.0
		Sfx.play_at("hit", position)
		Vfx.hit(get_parent(), position + Vector2(0, -info.get("height", 16) * 0.5))
		if Settings.get_value("numeros_dano"):
			CombatFx.spawn(get_parent(), position + Vector2(0, -info["height"]), CombatFx.Kind.NUMBER, num_col, 0, 0, 0, num_txt)
		Net.send_hit(net_id, dmg, from, knock)
		return
	hp -= dmg
	_flash = 1.0
	Sfx.play_at("hit", position)
	Vfx.hit(get_parent(), position + Vector2(0, -info.get("height", 16) * 0.5))
	_show_hp = 3.0
	var away := grid_pos - from
	if away.length_squared() > 0.0001:
		_knock += away.normalized() * knock
	if Settings.get_value("numeros_dano"):
		CombatFx.spawn(get_parent(), position + Vector2(0, -info["height"]), CombatFx.Kind.NUMBER, num_col, 0, 0, 0, num_txt)
	if hp <= 0:
		_dead = true
		hp = 0
		remove_from_group("creatures")
		Sfx.play_at("enemy_die", position)
		_drop_loot()
		if on_death.is_valid():
			on_death.call()
		if attacker:
			var xp: int = info.get("xp", 5)
			attacker.add_xp(xp)
			CombatFx.spawn(get_parent(), position + Vector2(0, -12), CombatFx.Kind.NUMBER, Color("f0c860"), 0, 0, 0, "+%d XP" % xp)
		return
	_state = State.CACANDO if info["hostile"] else State.FUGINDO
	_timer = 3.0 # fica bravo/assustado por um tempo, mesmo longe


func slow(seconds: float, by: PlayerState = null) -> void:
	if _ghost(by):
		return
	if puppet:
		Net.send_status(net_id, "slow", seconds, 0.0)
		return
	_slow_t = maxf(_slow_t, seconds)


func stun(seconds: float, by: PlayerState = null) -> void:
	if _ghost(by):
		return
	if puppet:
		Net.send_status(net_id, "stun", seconds, 0.0)
		return
	_stun_t = maxf(_stun_t, seconds)


func _physics_process(delta: float) -> void:
	if showcase:
		_walk_time += delta
		var dirs := [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)]
		_facing = dirs[int(_walk_time / 1.6) % 4]
		_moving = true
		_fade = 1.0
		visible = true
		modulate.a = 1.0
		_flash = maxf(_flash - delta * 5.0, 0.0)
		queue_redraw()
		return
	# Fora da tela e sem caçar: pensa só 5x por segundo (economiza muito
	# com dezenas de bichos carregados).
	if not puppet and not raid and _state != State.CACANDO and not _dead and _offscreen():
		_idle_acc += delta
		if _idle_acc < 0.2:
			return
		delta = _idle_acc
	_idle_acc = 0.0
	_flash = maxf(_flash - delta * 5.0, 0.0)
	_show_hp = maxf(_show_hp - delta, 0.0)
	_slow_t = maxf(_slow_t - delta, 0.0)
	_stun_t = maxf(_stun_t - delta, 0.0)
	_attack_t = maxf(_attack_t - delta, 0.0)
	_lunge = maxf(_lunge - delta * 4.0, 0.0)
	if _poison_t > 0.0 and not _dead and not puppet:
		_poison_t -= delta
		_poison_acc += _poison_dps * delta
		if _poison_acc >= 1.0:
			var d := int(_poison_acc)
			_poison_acc -= d
			_dot_hit = true
			take_hit(d, grid_pos, 0.0, _poison_by)
			_dot_hit = false
	if _dead:
		_death_t += delta
		modulate.a = maxf(1.0 - _death_t / 0.5, 0.0) * _fade
		if _death_t >= 0.5:
			queue_free()
		queue_redraw()
		return
	if puppet:
		_puppet_step(delta)
		return
	# Empurrão do golpe (rápido, respeitando paredes).
	if _knock.length_squared() > 0.0001:
		var step := minf(KNOCK_SPEED * delta, _knock.length())
		var d := _knock.normalized() * step
		_move(d)
		_knock -= d
		if _knock.length() < 0.01:
			_knock = Vector2.ZERO
	if _stun_t > 0.0:
		_moving = false
		position = Game.grid_to_world(grid_pos)
		queue_redraw()
		return

	var target := _nearest_player_node()
	var player: PlayerState = target.state if target else null
	var dist := INF if player == null else player.grid_pos.distance_to(grid_pos)
	var hostile: bool = info["hostile"]
	var speed: float = info["speed"]
	# Bravo ou assustado depois de um golpe: não desiste logo.
	_timer -= delta if _state >= State.FUGINDO else 0.0
	if player == null and _state >= State.FUGINDO:
		_state = State.PARADO

	# Reações ao jogador têm prioridade sobre o passeio.
	if hostile and dist < info.get("aggro", 0.0):
		_state = State.CACANDO
	elif not hostile and dist < info.get("flee", 0.0):
		_state = State.FUGINDO
	elif _state == State.CACANDO and dist > GIVE_UP and _timer <= 0.0:
		_state = State.PARADO
		_timer = 1.0
	elif _state == State.FUGINDO and dist > maxf(info.get("flee", 0.0), 4.0) * 2.0 and _timer <= 0.0:
		_state = State.PARADO
		_timer = _rng.randf_range(1.0, 2.5)

	var dir := Vector2.ZERO
	if raid and grid_pos.distance_to(raid_target) < 3.8:
		_raid_steal()
		return
	if raid and _state != State.CACANDO:
		_state = State.ANDANDO
		_target = raid_target
	match _state:
		State.PARADO:
			_timer -= delta
			if _timer <= 0.0:
				_pick_wander_target()
		State.ANDANDO:
			var to := _target - grid_pos
			if raid:
				speed = info["run_speed"] * 0.6
			if to.length() < 0.15 and not raid:
				_state = State.PARADO
				_timer = _rng.randf_range(1.5, 5.0)
			else:
				dir = to.normalized()
		State.FUGINDO:
			dir = (grid_pos - player.grid_pos).normalized()
			speed = info["run_speed"]
		State.CACANDO:
			var rg: Dictionary = info.get("ranged", {})
			if not rg.is_empty() and dist <= rg["range"] and dist > 2.2 and _has_line(player.grid_pos):
				_face_grid(player.grid_pos - grid_pos)
				if _attack_t <= 0.0:
					_attack_t = rg["cooldown"]
					_lunge = 0.6
					_shoot(player.grid_pos, rg)
				# mantém distância: recua se o jogador chegar perto demais
				if dist < rg.get("keep", 0.0):
					dir = (grid_pos - player.grid_pos).normalized()
			elif dist > STOP_DIST:
				dir = (player.grid_pos - grid_pos).normalized()
				speed = info["run_speed"]
			else:
				_face_grid(player.grid_pos - grid_pos)
				# Perto o bastante: morde (com intervalo).
				if _attack_t <= 0.0 and info.has("damage"):
					_attack_t = info["attack_cd"]
					_lunge = 1.0
					target.combat.hurt(_dmg(info["damage"]), grid_pos)
	if _slow_t > 0.0:
		speed *= 0.4

	_moving = dir != Vector2.ZERO
	if _moving:
		var before := grid_pos
		_move(dir * speed * delta)
		if (raid or _state == State.CACANDO) and grid_pos.distance_squared_to(before) < 0.000001:
			# Travou (árvore, pedra, barranco): tenta contornar pelos lados,
			# mantendo o mesmo lado por um tempo para não ficar indo e voltando.
			if _detour_t <= 0.0:
				_detour_side = 1.0 if _rng.randf() < 0.5 else -1.0
			_detour_t = 0.8
			for ang in [0.8, 1.57, 2.3]:
				var alt := dir.rotated(ang * _detour_side)
				_move(alt * speed * delta)
				if grid_pos.distance_squared_to(before) > 0.000001:
					dir = alt
					break
		elif _detour_t > 0.0:
			_detour_t -= delta
		if grid_pos.distance_squared_to(before) < 0.000001 and _state == State.ANDANDO and not raid:
			_state = State.PARADO # bateu em algo: desiste do ponto
			_timer = _rng.randf_range(0.5, 2.0)
		_face_grid(dir)
		_walk_time += delta
	_place(delta)

	var seen := Game.chunks.reveal_all or Game.is_revealed(Vector2i(grid_pos.round()))
	_fade = move_toward(_fade, 1.0 if seen else 0.0, delta * 3.0)
	visible = _fade > 0.0
	modulate.a = _fade
	queue_redraw()


## O jogador (nó) mais perto, ou null. Usa o grupo "players" (PlayerCombat).
func _nearest_player_node() -> Player:
	var best: Player = null
	for n in get_tree().get_nodes_in_group("players"):
		var p := n as Player
		if p == null:
			continue
		if best == null or p.state.grid_pos.distance_squared_to(grid_pos) < best.state.grid_pos.distance_squared_to(grid_pos):
			best = p
	return best


func _pick_wander_target() -> void:
	for _i in 6:
		var t := home + Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * HOME_RANGE
		if _can_stand(Vector2i(t.round())):
			_target = Vector2(Vector2i(t.round()))
			_state = State.ANDANDO
			return
	_timer = 1.0


## Direção na grade -> direção na tela (para escolher a linha da sprite).
func _face_grid(g: Vector2) -> void:
	var s := Vector2((g.x - g.y) * Defs.TILE_W * 0.5, (g.x + g.y) * Defs.TILE_H * 0.5)
	if s.length_squared() > 0.0001:
		_facing = s


func _move(d: Vector2) -> void:
	var nx := grid_pos + Vector2(d.x, 0.0)
	if _is_free(nx):
		grid_pos = nx
	var ny := grid_pos + Vector2(0.0, d.y)
	if _is_free(ny):
		grid_pos = ny


func _is_free(p: Vector2) -> bool:
	for ox in [-RADIUS, RADIUS]:
		for oy in [-RADIUS, RADIUS]:
			if not _can_stand(Vector2i(floori(p.x + ox + 0.5), floori(p.y + oy + 0.5))):
				return false
	return not Game.chunks.trunk_hit(p, RADIUS * 0.8)


## Só pisa no chão (nível 0) do tipo certo. Fugindo/caçando aceita qualquer
## chão plano do bioma, para não travar na borda do seu tipo de chão.
func _can_stand(t: Vector2i) -> bool:
	var lvl := Game.chunks.get_move_level(t)
	if lvl < 0 or absi(lvl - height_level) > 1:
		return false
	# Passeando, fica no chão; caçando ou fugindo, sobe morros (1 nível por vez).
	var roaming := (_state == State.PARADO or _state == State.ANDANDO) and not raid
	if lvl > 0 and roaming:
		return false
	# Passeando, fica no seu bioma e no seu chão. Caçando, fugindo ou atacando
	# a base, vai atrás de quem for, cruzando para outros biomas.
	if not roaming:
		return true
	if _habitat(t):
		return true
	# Ficou fora de casa depois de uma caçada: anda pelo chão plano até voltar.
	return lvl == 0 and not _habitat(Vector2i(grid_pos.round()))


## Tile no bioma e no tipo de chão deste bicho?
func _habitat(t: Vector2i) -> bool:
	return Game.chunks.get_biome(t) == info["biome"] and info["grounds"].has(Game.chunks.get_ground(t))


# ===========================================================================
#  Desenho
# ===========================================================================

func _sprite_row() -> int:
	if absf(_facing.x) > absf(_facing.y):
		return 3 if _facing.x > 0.0 else 2
	return 0 if _facing.y > 0.0 else 1


func _draw() -> void:
	var h: float = info["height"]
	draw_set_transform(_draw_off)
	_ellipse(Vector2.ZERO, h * 0.38, h * 0.13, Color(0, 0, 0, 0.3))
	# Bote: dá um pulinho na direção do alvo.
	var lunge := _facing.normalized() * 4.0 * sin(_lunge * PI)
	draw_set_transform(_draw_off + lunge)
	var tint := Color.WHITE
	if _slow_t > 0.0:
		tint = Color(0.6, 0.85, 1.25)
	if _sheet:
		var col := 0
		if _moving:
			col = WALK_CYCLE[int(_walk_time * WALK_FPS * (1.6 if _state >= State.FUGINDO else 1.0)) % WALK_CYCLE.size()]
		elif info.get("flying", false) or info["speed"] <= 0.0:
			# Voadores batem asa e a planta mexe a boca mesmo parados.
			col = WALK_CYCLE[int(Time.get_ticks_msec() * 0.001 * WALK_FPS * 0.8 + home.x * 3.0) % WALK_CYCLE.size()]
		_sheet.draw_frame(self, _sprite_row(), col, tint)
		if _flash > 0.0:
			# Pisca branco: a mesma imagem somada por cima.
			_sheet.draw_frame(self, _sprite_row(), col, Color(3, 3, 3, _flash * 0.7))
	else:
		if info.has("shape"):
			_draw_monster(h, tint)
		else:
			_draw_placeholder(h)
	draw_set_transform(_draw_off)
	# Atordoado: estrelinhas girando em cima da cabeça.
	if _stun_t > 0.0:
		var t := Time.get_ticks_msec() * 0.006
		for i in 3:
			var a := t + i * TAU / 3.0
			draw_circle(Vector2(cos(a) * 6.0, -h - 4 + sin(a) * 2.0), 1.4, Color("ffe070"))
	# Barra de vida depois de levar golpe.
	if _show_hp > 0.0 and not _dead:
		var w := 18.0
		var r := Rect2(Vector2(-w / 2.0, -h - 8), Vector2(w, 3))
		var a := minf(_show_hp, 1.0)
		draw_rect(r, Color(0, 0, 0, 0.7 * a))
		var hc := Color("e05a4a") if info["hostile"] else Color("8fd06a")
		hc.a = a
		draw_rect(Rect2(r.position, Vector2(w * float(hp) / float(max_hp), 3)), hc)


## Bicho desenhado em código até a arte chegar: corpo, cabeça e olhos,
## com um detalhe por espécie.
func _draw_placeholder(h: float) -> void:
	var col: Color = info["color"]
	var side := 1.0 if _facing.x >= 0.0 else -1.0
	var hop := absf(sin(_walk_time * 14.0)) * h * 0.12 if _moving else 0.0
	var body := Vector2(0, -h * 0.38 - hop)
	var bw := h * 0.42
	var bh := h * 0.3
	match type:
		Defs.Creature.ARANHA:
			for i in 4:
				var a := 0.5 + i * 0.7
				for s in [-1.0, 1.0]:
					var knee := body + Vector2(s * bw * (0.9 + i * 0.12), -bh * 0.9 + i * 2.0)
					var foot := Vector2(s * bw * (1.3 + i * 0.1), -1.0 + sin(_walk_time * 16.0 + a) * (1.5 if _moving else 0.0))
					draw_line(body, knee, col.darkened(0.4), 1.4)
					draw_line(knee, foot, col.darkened(0.4), 1.4)
		Defs.Creature.BESOURO:
			for s in [-1.0, 1.0]:
				draw_line(body, body + Vector2(s * bw * 1.1, bh + 2), col.darkened(0.5), 1.2)
	_ellipse(body, bw, bh, col.darkened(0.45))
	_ellipse(body + Vector2(0, -1), bw - 1.0, bh - 1.0, col)
	_ellipse(body + Vector2(-bw * 0.25, -bh * 0.45), bw * 0.45, bh * 0.3, col.lightened(0.25))
	var head := body + Vector2(side * bw * 0.85, -bh * 0.5)
	match type:
		Defs.Creature.LEBRE:
			for o in [-1.5, 1.5]:
				_ellipse(head + Vector2(o - side, -h * 0.32), 1.4, h * 0.2, col.darkened(0.15))
				_ellipse(head + Vector2(o - side * 1.3, -h * 0.3), 0.6, h * 0.14, Color("8fbf5a"))
		Defs.Creature.JAVALI:
			for i in 4:
				draw_circle(body + Vector2(-side * bw * 0.4 + i * side * 2.5, -bh * 0.95), 1.6, Color("8d8a80"))
			draw_line(head + Vector2(side * 2, 1), head + Vector2(side * 4.5, -2), Color("efe6cf"), 1.4)
		Defs.Creature.ARANHA:
			draw_circle(body + Vector2(0, -bh * 1.1), 2.2, Color("c48cff"))
		Defs.Creature.BESOURO:
			draw_circle(body + Vector2(-side, -bh * 0.9), bw * 0.55, Color("4fc7d9"))
			draw_circle(body + Vector2(-side * 2.0, -bh * 1.2), 1.0, Color("e8fbff"))
		Defs.Creature.SAPO:
			draw_circle(head + Vector2(-side * 1.2, -2.6), 1.8, col.lightened(0.2))
	_ellipse(head, bw * 0.48, bh * 0.75, col.darkened(0.45))
	_ellipse(head + Vector2(0, -0.5), bw * 0.42, bh * 0.65, col.lightened(0.08))
	var eye := head + Vector2(side * bw * 0.18, -bh * 0.2)
	var eye_col := Color("ff5a3a") if info["hostile"] else Color("1a1410")
	draw_circle(eye, 1.1, eye_col)


func _ellipse(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 14:
		var a := TAU * i / 14.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


# ===========================================================================
#  Extras do combate: veneno, tiros, nível e itens que caem
# ===========================================================================

func poison(dps: float, seconds: float, by: PlayerState) -> void:
	if _ghost(by):
		return
	if puppet:
		Net.send_status(net_id, "poison", dps, seconds)
		return
	_poison_dps = maxf(_poison_dps, dps)
	_poison_t = maxf(_poison_t, seconds)
	_poison_by = by


## Dano do bicho já com o bônus do nível.
func _dmg(base: float) -> int:
	return int(round(base * (1.0 + LEVEL_DMG * (level - 1))))


## Linha reta livre até o alvo (para não atirar através da parede)?
func _has_line(to: Vector2) -> bool:
	var d := to - grid_pos
	var steps := int(d.length() * 3.0)
	var lv := height_level # igual ao tiro: acompanha o terreno, sobe 1 por vez
	for i in range(1, steps):
		var p := grid_pos + d * (float(i) / steps)
		var l := Game.chunks.get_move_level(Vector2i(p.round()))
		if l < 0 or l > lv + 1 or Game.chunks.trunk_hit(p, 0.05):
			return false
		lv = l
	return true


func _shoot(at: Vector2, rg: Dictionary) -> void:
	var count: int = rg.get("count", 1)
	var aim := (at - grid_pos).normalized()
	for i in count:
		var a := 0.0 if count == 1 else deg_to_rad(lerpf(-rg.get("spread", 30.0) / 2.0, rg.get("spread", 30.0) / 2.0, i / float(count - 1)))
		var p := Projectile.new()
		p.hostile = true
		p.grid_pos = grid_pos + aim * 0.4
		p.dir = aim.rotated(a)
		p.speed = rg.get("speed", 7.0)
		p.max_range = rg["range"] + 2.0
		p.damage = _dmg(rg["damage"])
		p.kind = Projectile.Kind.ORB if rg.get("orb", false) else Projectile.Kind.ARROW
		p.color = rg.get("color", Color("e05a4a"))
		p.area = rg.get("area", 0.0)
		get_parent().add_child(p)
	Sfx.play_at("magic" if rg.get("orb", false) else "bow", position, -4.0, 0.8)


## Itens que o bicho deixa ao morrer: "drops" = {item: [chance, mín, máx]}.
func _drop_loot() -> void:
	var drops: Dictionary = info.get("drops", {})
	var got := {}
	for item in drops:
		var d: Array = drops[item]
		if _rng.randf() < d[0]:
			got[item] = _rng.randi_range(d[1], d[2])
	if not got.is_empty():
		Drops.spawn(grid_pos, got)


# ===========================================================================
#  Monstros das masmorras (desenho provisório, até chegar a arte)
# ===========================================================================

func _draw_monster(h: float, tint: Color) -> void:
	var col: Color = Color(info["color"]) * tint
	var side := 1.0 if _facing.x >= 0.0 else -1.0
	var t := _walk_time * 9.0 if _moving else Time.get_ticks_msec() * 0.003
	var fly := -8.0 + sin(Time.get_ticks_msec() * 0.006 + home.x) * 2.0 if info.get("flying", false) else 0.0
	var step := sin(t) * 1.5 if _moving else 0.0
	var dark := col.darkened(0.45)
	var eye := Color("ff4a3a")
	match info["shape"]:
		"skeleton":
			var hip := Vector2(0, -10)
			draw_line(hip, Vector2(-3 + step, 0), col, 1.6)
			draw_line(hip, Vector2(3 - step, 0), col, 1.6)
			draw_line(hip, hip + Vector2(0, -9), col, 2.0)
			for k in 3:
				draw_line(hip + Vector2(-3, -3 - k * 2.5), hip + Vector2(3, -3 - k * 2.5), col.darkened(0.15), 1.0)
			var sh := hip + Vector2(0, -9)
			draw_line(sh, sh + Vector2(-side * 5, 5 - step), col, 1.4)
			var hand := sh + Vector2(side * 6, 4 + step)
			draw_line(sh, hand, col, 1.4)
			if info.get("bow", false):
				draw_arc(hand + Vector2(side * 2, -2), 6.0, -1.2 + (PI if side < 0 else 0.0), 1.2 + (PI if side < 0 else 0.0), 8, Color("7a5232"), 1.4)
			else:
				draw_line(hand, hand + Vector2(side * 3, -10), Color("b8bcc4"), 1.6)
			var head := sh + Vector2(side, -5)
			draw_circle(head, 4.2, dark)
			draw_circle(head + Vector2(0, -0.4), 3.6, col)
			draw_circle(head + Vector2(side * 1.4 - 1.2, 0), 1.0, Color.BLACK)
			draw_circle(head + Vector2(side * 1.4 + 1.2, 0), 1.0, Color.BLACK)
			draw_circle(head + Vector2(side * 1.4 - 1.2, 0), 0.5, eye)
			draw_circle(head + Vector2(side * 1.4 + 1.2, 0), 0.5, eye)
		"bat":
			var c := Vector2(0, -10 + fly)
			var flap := sin(Time.get_ticks_msec() * 0.03) * 5.0
			for s in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([c, c + Vector2(s * 10, -4 - flap), c + Vector2(s * 7, 1), c + Vector2(s * 4, 3)]), dark)
			_ellipse(c, 3.5, 3.0, col)
			draw_circle(c + Vector2(-1.2, -1), 0.7, eye)
			draw_circle(c + Vector2(1.2, -1), 0.7, eye)
		"golem":
			var c := Vector2(0, -14)
			draw_rect(Rect2(c + Vector2(-5 + step * 0.5, 6), Vector2(4, 8)), dark)
			draw_rect(Rect2(c + Vector2(1 - step * 0.5, 6), Vector2(4, 8)), dark)
			draw_rect(Rect2(c + Vector2(-8, -8), Vector2(16, 15)), dark)
			draw_rect(Rect2(c + Vector2(-7, -7), Vector2(14, 13)), col)
			draw_rect(Rect2(c + Vector2(-12, -6 + step), Vector2(5, 12)), col.darkened(0.2))
			draw_rect(Rect2(c + Vector2(7, -6 - step), Vector2(5, 12)), col.darkened(0.2))
			draw_rect(Rect2(c + Vector2(-4, -14), Vector2(8, 7)), col.lightened(0.1))
			draw_circle(c + Vector2(side * 1.5, -11), 1.2, Color("c98cff"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-2, -3), c + Vector2(0, -7), c + Vector2(2, -3), c + Vector2(0, 1)]), Color("c98cff"))
		"slime":
			var sq := 1.0 + sin(t * 1.3) * 0.12
			var c := Vector2(0, -6 * sq)
			_ellipse(c, 8.0 / sq, 6.5 * sq, Color(col, 0.8))
			_ellipse(c + Vector2(-2, -2), 3.0, 2.0, Color(1, 1, 1, 0.35))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-1, -2), c + Vector2(1, -9), c + Vector2(3, -2)]), col.lightened(0.3))
			draw_circle(c + Vector2(side * 2 - 1.5, 0), 1.0, Color("2a1040"))
			draw_circle(c + Vector2(side * 2 + 1.5, 0), 1.0, Color("2a1040"))
		"plant":
			var c := Vector2(0, -8)
			draw_line(Vector2.ZERO, c + Vector2(sin(t * 0.5) * 2, -6), Color("3a6a2a"), 2.4)
			for s in [-1.0, 1.0]:
				_ellipse(Vector2(s * 5, -2), 5.0, 2.0, Color("3a7a2a"))
			var head := c + Vector2(sin(t * 0.5) * 2, -10)
			var open := 2.0 + _lunge * 4.0
			draw_colored_polygon(PackedVector2Array([head + Vector2(-7, 0), head + Vector2(0, -open - 3), head + Vector2(7, 0)]), Color("b8303a"))
			draw_colored_polygon(PackedVector2Array([head + Vector2(-7, 0), head + Vector2(0, open + 3), head + Vector2(7, 0)]), Color("a02830"))
			for k in 4:
				draw_line(head + Vector2(-5 + k * 3.3, -open * 0.5), head + Vector2(-5 + k * 3.3, open * 0.5), Color("f0f0e0"), 0.8)
			for k in 3:
				draw_circle(head + Vector2(-4 + k * 4, -open - 3), 1.0, Color("f0d040"))
		"spirit", "specter", "elemental":
			var c := Vector2(0, -14 + fly)
			var glow := Color(col, 0.25)
			draw_circle(c, 11.0, glow)
			var pts := PackedVector2Array()
			for i in 12:
				var a := PI + PI * i / 11.0
				pts.append(c + Vector2(cos(a) * 6.0, sin(a) * 7.0))
			for i in 5:
				pts.append(c + Vector2(6.0 - i * 3.0, 8.0 + sin(t + i) * 2.0 + (2.0 if i % 2 == 0 else 0.0)))
			draw_colored_polygon(pts, Color(col, 0.85))
			if info["shape"] == "elemental":
				for k in 3:
					var a2 := Time.get_ticks_msec() * 0.002 + k * TAU / 3.0
					var p := c + Vector2(cos(a2) * 9.0, sin(a2) * 4.0)
					draw_colored_polygon(PackedVector2Array([p + Vector2(0, -4), p + Vector2(2, 0), p + Vector2(0, 3), p + Vector2(-2, 0)]), Color("e0f8ff"))
			if info["shape"] == "specter":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-6, -3), c + Vector2(0, -10), c + Vector2(6, -3)]), Color("2a2040"))
			var ec := Color("ffffff") if info["shape"] != "specter" else Color("ff5aff")
			draw_circle(c + Vector2(side * 1.5 - 2, -1), 1.3, ec)
			draw_circle(c + Vector2(side * 1.5 + 2, -1), 1.3, ec)
		"wolf":
			var ws: float = info["height"] / 20.0
			draw_set_transform(_draw_off, 0.0, Vector2(ws, ws))
			var c := Vector2(0, -9)
			for k in 4:
				var lx := -6.0 + k * 4.0
				draw_line(c + Vector2(lx, 2), Vector2(lx + sin(t + k * 1.6) * 1.5, 0), dark, 1.8)
			_ellipse(c, 9.0, 4.5, dark)
			_ellipse(c + Vector2(0, -0.5), 8.0, 3.8, col)
			var head := c + Vector2(side * 8, -3)
			_ellipse(head, 4.0, 3.2, col)
			draw_colored_polygon(PackedVector2Array([head + Vector2(-2, -2), head + Vector2(-1, -6), head + Vector2(1, -2)]), dark)
			draw_colored_polygon(PackedVector2Array([head + Vector2(side * 3, -1), head + Vector2(side * 7, 1), head + Vector2(side * 3, 2)]), col.darkened(0.15))
			draw_line(c + Vector2(-side * 8, -1), c + Vector2(-side * 13, -4 + sin(t) * 1.5), col, 2.0)
			draw_circle(head + Vector2(side * 1.5, -1), 0.9, Color("ffe04a") if info.get("fire", false) else Color("4ad8ff"))
			if info.get("fire", false):
				for k in 3:
					var fp := c + Vector2(-4 + k * 4, -5)
					draw_colored_polygon(PackedVector2Array([fp + Vector2(-1.5, 0), fp + Vector2(0, -4 - sin(t * 2 + k) * 1.5), fp + Vector2(1.5, 0)]), Color("ff8a2a"))
			if info.get("antlers", false):
				for s in [-1.0, 1.0]:
					var base := head + Vector2(s * 1.5, -2.5)
					draw_line(base, base + Vector2(s * 2.5, -5), Color("d8c8a0"), 1.0)
					draw_line(base + Vector2(s * 1.2, -2.5), base + Vector2(s * 4, -3.5), Color("d8c8a0"), 1.0)
			draw_set_transform(_draw_off)
		"scorpion":
			var c := Vector2(0, -5)
			for k in 3:
				for s in [-1.0, 1.0]:
					var lx := -3.0 + k * 3.0
					draw_line(c + Vector2(lx, 0), Vector2(lx + s * 1.5 + sin(t + k) * 1.0, s * 3.0 + 1.0), dark, 1.2)
			_ellipse(c, 7.0, 3.5, dark)
			_ellipse(c + Vector2(0, -0.5), 6.0, 2.8, col)
			for s in [-1.0, 1.0]: # pinças
				var cl := c + Vector2(side * 8, s * 2.5)
				draw_line(c + Vector2(side * 5, s), cl, dark, 1.6)
				draw_circle(cl + Vector2(side * 1.5, 0), 1.8 + _lunge, col.lightened(0.1))
			var tail := [c + Vector2(-side * 5, -1), c + Vector2(-side * 8, -5), c + Vector2(-side * 7, -10), c + Vector2(-side * 3, -12 - _lunge * 2.0)]
			for i in 3:
				draw_line(tail[i], tail[i + 1], col, 2.2 - i * 0.4)
			draw_circle(tail[3], 1.6, Color("3a2010"))
		"imp":
			var c := Vector2(0, -10 + sin(t) * 1.0)
			for s in [-1.0, 1.0]:
				draw_colored_polygon(PackedVector2Array([c + Vector2(s * 3, -3), c + Vector2(s * 10, -9 + sin(Time.get_ticks_msec() * 0.02) * 2), c + Vector2(s * 8, -1)]), dark)
			_ellipse(c, 5.0, 6.0, col)
			draw_line(c + Vector2(-2, 5), Vector2(-2 + step, 0), dark, 1.5)
			draw_line(c + Vector2(2, 5), Vector2(2 - step, 0), dark, 1.5)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -5), c + Vector2(-5, -10), c + Vector2(-2, -6)]), Color("2a1a14"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(4, -5), c + Vector2(5, -10), c + Vector2(2, -6)]), Color("2a1a14"))
			draw_circle(c + Vector2(side * 1.5 - 1.5, -2), 1.0, Color("ffe04a"))
			draw_circle(c + Vector2(side * 1.5 + 1.5, -2), 1.0, Color("ffe04a"))
			draw_circle(c + Vector2(side * 7, 0), 2.5, Color(1.0, 0.55, 0.2, 0.8))
		"knight":
			var hip := Vector2(0, -11)
			draw_line(hip, Vector2(-3 + step, 0), dark, 2.6)
			draw_line(hip, Vector2(3 - step, 0), dark, 2.6)
			draw_rect(Rect2(hip + Vector2(-5, -11), Vector2(10, 12)), dark)
			draw_rect(Rect2(hip + Vector2(-4, -10), Vector2(8, 10)), col)
			draw_rect(Rect2(hip + Vector2(-side * 9 - 3, -10), Vector2(6, 9)), Color("5a2a4a"))
			draw_line(hip + Vector2(side * 5, -6), hip + Vector2(side * 9, -22), Color("9a9aa8"), 2.0)
			var head := hip + Vector2(0, -15)
			draw_rect(Rect2(head + Vector2(-4, -4), Vector2(8, 8)), dark)
			draw_rect(Rect2(head + Vector2(-3.5, -3.5), Vector2(7, 7)), col.lightened(0.1))
			draw_line(head + Vector2(-3, 0), head + Vector2(3, 0), Color("ff3a5a"), 1.2)
			draw_colored_polygon(PackedVector2Array([head + Vector2(-1, -4), head + Vector2(0, -9), head + Vector2(1, -4)]), Color("8a2a3a"))
		_:
			_draw_placeholder(h)


## Tamanho extra para acertar (chefes são grandes).
func hit_radius() -> float:
	return 0.0


## Chegou ao acampamento: rouba um pouco do que tem mais e some.
func _raid_steal() -> void:
	# Primeiro bate no acampamento; só rouba quando a vida dele acabou.
	if not Game.creative:
		var mx := Defs.core_max_hp()
		var chp := float(Game.world_state.get("core_hp", mx))
		if chp >= 1.0:
			var dmg := float(info.get("damage", 10)) * 4.0 + level * 6.0
			Game.world_state["core_hp"] = maxf(chp - dmg, 0.0)
			Game.notify("%s atacou o acampamento! (vida %d/%d)" % [info["name"], int(maxf(chp - dmg, 0.0)), mx], Color("ffb05a"))
			CombatFx.spawn(get_parent(), position, CombatFx.Kind.RING, Color("ffb05a"), 18.0)
			_dead = true
			remove_from_group("creatures")
			queue_free()
			return
	var best := -1
	var best_n := 0
	for item in Game.sim.storage:
		if Game.sim.storage[item] > best_n:
			best_n = Game.sim.storage[item]
			best = item
	if best >= 0 and not Game.creative:
		var n := maxi(1, int(best_n * 0.08))
		Game.sim.storage[best] -= n
		Game.sim.storage_changed.emit()
		Game.notify("%s roubou %d %s do acampamento!" % [info["name"], n, Defs.item_name(best)], Color("ff7a5a"))
	CombatFx.spawn(get_parent(), position, CombatFx.Kind.RING, Color("ff7a5a"), 18.0)
	_dead = true
	remove_from_group("creatures")
	queue_free()


# --- Rede -------------------------------------------------------------------

## Host: o que o cliente precisa para desenhar o bicho.
func net_state() -> Array:
	return [type, level, grid_pos, hp, max_hp, _facing, _moving, _lunge > 0.5]


## Cliente: aplica o que veio do host.
func net_apply(a: Array) -> void:
	_net_target = a[2]
	if int(a[3]) < hp:
		_flash = maxf(_flash, 0.6)
		_show_hp = 3.0
	hp = a[3]
	max_hp = a[4]
	_facing = a[5]
	_moving = a[6]
	if a[7]:
		_lunge = 1.0


## Cliente: o host disse que morreu.
func net_die() -> void:
	if _dead:
		return
	_dead = true
	hp = 0
	remove_from_group("creatures")
	Sfx.play_at("enemy_die", position)


func _puppet_step(delta: float) -> void:
	var to := _net_target - grid_pos
	if to.length() > 4.0:
		grid_pos = _net_target
	else:
		grid_pos += to * minf(1.0, delta * 12.0)
	if _moving:
		_walk_time += delta
	_place(delta)
	var seen := Game.chunks.reveal_all or Game.is_revealed(Vector2i(grid_pos.round()))
	_fade = move_toward(_fade, 1.0 if seen else 0.0, delta * 3.0)
	visible = _fade > 0.0
	modulate.a = _fade
	queue_redraw()


## Longe da tela (com folga)?
func _offscreen() -> bool:
	var p := get_global_transform_with_canvas().origin
	var r := get_viewport_rect().grow(160.0)
	return not r.has_point(p)


## Põe o Node na posição (Y-sort) e calcula a altura do desenho: em cima de
## um morro, ordena logo depois do bloco onde pisa (igual ao jogador).
func _place(delta: float) -> void:
	var center := Vector2i(floori(grid_pos.x + 0.5), floori(grid_pos.y + 0.5))
	var lvl := Game.chunks.get_move_level(center) if Game.chunks else 0
	if lvl >= 0:
		height_level = lvl
	_height_visual = move_toward(_height_visual, height_level, 6.0 * delta)
	var ground_pos := Game.grid_to_world(grid_pos)
	var sort_pos := ground_pos
	if height_level > 0 or _height_visual > 0.01:
		sort_pos.y = Game.tile_to_world(center).y + Defs.TILE_H * 0.5 - 0.1
	position = sort_pos
	_draw_off = ground_pos - sort_pos + Vector2(0, -_height_visual * Defs.LEVEL_HEIGHT)


## Ataque de outro jogador repetido nesta tela (só o efeito, sem dano)?
static func _ghost(by: PlayerState) -> bool:
	return by != null and by.peer_id != Game.local_peer_id
