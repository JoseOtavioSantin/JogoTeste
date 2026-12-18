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


func setup(p_type: int, tile: Vector2i, seed_value: int) -> void:
	type = p_type
	info = Defs.CREATURE_INFO[type]
	grid_pos = Vector2(tile)
	home = grid_pos
	hp = info["hp"]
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
	hp -= dmg
	_flash = 1.0
	_show_hp = 3.0
	var away := grid_pos - from
	if away.length_squared() > 0.0001:
		_knock += away.normalized() * knock
	CombatFx.spawn(get_parent(), position, CombatFx.Kind.NUMBER, Color("fff2d8"), 0, 0, 0, str(dmg))
	if hp <= 0:
		_dead = true
		hp = 0
		remove_from_group("creatures")
		if attacker:
			var xp: int = info.get("xp", 5)
			attacker.add_xp(xp)
			CombatFx.spawn(get_parent(), position + Vector2(0, -12), CombatFx.Kind.NUMBER, Color("f0c860"), 0, 0, 0, "+%d XP" % xp)
		return
	_state = State.CACANDO if info["hostile"] else State.FUGINDO
	_timer = 3.0 # fica bravo/assustado por um tempo, mesmo longe


func slow(seconds: float) -> void:
	_slow_t = maxf(_slow_t, seconds)


func stun(seconds: float) -> void:
	_stun_t = maxf(_stun_t, seconds)


func _physics_process(delta: float) -> void:
	_flash = maxf(_flash - delta * 5.0, 0.0)
	_show_hp = maxf(_show_hp - delta, 0.0)
	_slow_t = maxf(_slow_t - delta, 0.0)
	_stun_t = maxf(_stun_t - delta, 0.0)
	_attack_t = maxf(_attack_t - delta, 0.0)
	_lunge = maxf(_lunge - delta * 4.0, 0.0)
	if _dead:
		_death_t += delta
		modulate.a = maxf(1.0 - _death_t / 0.5, 0.0) * _fade
		if _death_t >= 0.5:
			queue_free()
		queue_redraw()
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
	match _state:
		State.PARADO:
			_timer -= delta
			if _timer <= 0.0:
				_pick_wander_target()
		State.ANDANDO:
			var to := _target - grid_pos
			if to.length() < 0.15:
				_state = State.PARADO
				_timer = _rng.randf_range(1.5, 5.0)
			else:
				dir = to.normalized()
		State.FUGINDO:
			dir = (grid_pos - player.grid_pos).normalized()
			speed = info["run_speed"]
		State.CACANDO:
			if dist > STOP_DIST:
				dir = (player.grid_pos - grid_pos).normalized()
				speed = info["run_speed"]
			else:
				_face_grid(player.grid_pos - grid_pos)
				# Perto o bastante: morde (com intervalo).
				if _attack_t <= 0.0 and info.has("damage"):
					_attack_t = info["attack_cd"]
					_lunge = 1.0
					target.combat.hurt(info["damage"], grid_pos)
	if _slow_t > 0.0:
		speed *= 0.4

	_moving = dir != Vector2.ZERO
	if _moving:
		var before := grid_pos
		_move(dir * speed * delta)
		if grid_pos.distance_squared_to(before) < 0.000001 and _state == State.ANDANDO:
			_state = State.PARADO # bateu em algo: desiste do ponto
			_timer = _rng.randf_range(0.5, 2.0)
		_face_grid(dir)
		_walk_time += delta
	position = Game.grid_to_world(grid_pos)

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
	return true


## Só pisa no chão (nível 0) do tipo certo. Fugindo/caçando aceita qualquer
## chão plano do bioma, para não travar na borda do seu tipo de chão.
func _can_stand(t: Vector2i) -> bool:
	if Game.chunks.get_walk_level(t) != 0:
		return false
	if Game.chunks.get_biome(t) != info["biome"]:
		return false
	if _state == State.PARADO or _state == State.ANDANDO:
		return info["grounds"].has(Game.chunks.get_ground(t))
	return true


# ===========================================================================
#  Desenho
# ===========================================================================

func _sprite_row() -> int:
	if absf(_facing.x) > absf(_facing.y):
		return 3 if _facing.x > 0.0 else 2
	return 0 if _facing.y > 0.0 else 1


func _draw() -> void:
	var h: float = info["height"]
	_ellipse(Vector2.ZERO, h * 0.38, h * 0.13, Color(0, 0, 0, 0.3))
	# Bote: dá um pulinho na direção do alvo.
	var lunge := _facing.normalized() * 4.0 * sin(_lunge * PI)
	draw_set_transform(lunge)
	var tint := Color.WHITE
	if _slow_t > 0.0:
		tint = Color(0.6, 0.85, 1.25)
	if _sheet:
		var col := 0
		if _moving:
			col = WALK_CYCLE[int(_walk_time * WALK_FPS * (1.6 if _state >= State.FUGINDO else 1.0)) % WALK_CYCLE.size()]
		_sheet.draw_frame(self, _sprite_row(), col, tint)
		if _flash > 0.0:
			# Pisca branco: a mesma imagem somada por cima.
			_sheet.draw_frame(self, _sprite_row(), col, Color(3, 3, 3, _flash * 0.7))
	else:
		_draw_placeholder(h)
	draw_set_transform(Vector2.ZERO)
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
		draw_rect(Rect2(r.position, Vector2(w * float(hp) / float(info["hp"]), 3)), hc)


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
