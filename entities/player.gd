class_name Player
extends Node2D
## O boneco de um jogador no mundo. Só anda, minera e desenha; os dados
## (vida, inventário, posição "oficial") ficam no PlayerState.
##
## O movimento acontece na GRADE (em tiles), não em pixels: colisão vira uma
## consulta simples em ChunkManager.get_walk_level() e é fácil para o host
## conferir. A posição na tela é só Game.grid_to_world(state.grid_pos).
##
## Montanhas são escaláveis em DEGRAUS: dá para subir/descer 1 nível por vez
## (rochedo -> montanha -> montanha alta -> pico). Penhasco de 2+ bloqueia.
##
## Este Node fica dentro do nó com Y-sort do ChunkManager: passa atrás de
## árvores e montanhas. Para não "sumir" atrás delas, desenhamos também um
## "fantasma" translúcido por cima de tudo: sobre o próprio boneco ele é
## invisível (mesmas cores), mas atrás de uma árvore vira uma silhueta.

const SPEED := 5.0 ## tiles por segundo
const RADIUS := 0.28 ## "tamanho" do boneco para colisão, em tiles
const MINE_REACH := CommandProcessor.MINE_REACH
const MAX_STEP := 1 ## quantos níveis dá para subir/descer de uma vez
const CLIMB_SPEED := 6.0 ## velocidade da animação de subida (níveis/s)
const WALK_FPS := 8.0 ## quadros por segundo da caminhada
const WALK_CYCLE := [1, 2, 3, 2] ## colunas da sprite sheet usadas ao andar
const HIP_Y := -5.0 ## altura do corte tronco/pernas (px do mundo, a partir dos pés): só os pés e canelas vêm da caminhada

var state: PlayerState
## true no computador que controla este boneco (lê teclado e mouse).
var is_local := true

# --- Mineração (só no jogador local) ----------------------------------------
var hover_tile := Vector2i.ZERO
var can_mine_hover := false
var mining_tile := Vector2i.ZERO
var mining_progress := 0.0 ## 0..1 até sair o próximo item
var is_mining := false
var work_kind := "" ## "ore" (jazida) ou "feature" (árvore, rocha...)
var work_with_axe := false ## cortando árvore com machado (animação do machado)
var work_hint := "" ## por que não dá para minerar/quebrar o tile do mouse

var _facing := Vector2.RIGHT ## direção na tela para onde o boneco olha
var _walk_time := 0.0
var _moving := false
var _ghost := Node2D.new()
## Armas, ataques e dano recebido (filho deste nó).
var combat := PlayerCombat.new()
## Altura desenhada (em níveis), que "persegue" state.height_level suavemente.
var _height_visual := 0.0
## Deslocamento entre a posição do Node (usada para ordenar o desenho) e onde
## o boneco é realmente desenhado.
var _draw_offset := Vector2.ZERO
var _outfit := Color(-1, -1, -1) ## cor da roupa já aplicada no material


func _ready() -> void:
	# Sprite com "detalhe" (mais pixels que o mundo): filtro suave com mipmaps.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ghost.z_as_relative = false
	_ghost.z_index = 50
	_ghost.modulate = Color(1, 1, 1, 0.35)
	_ghost.draw.connect(func() -> void: _draw_body(_ghost, false))
	add_child(_ghost)
	combat.player = self
	combat.name = "Combate"
	add_child(combat)
	_height_visual = state.height_level
	_update_position()


func _physics_process(delta: float) -> void:
	if is_local:
		_local_movement(delta)
		_local_mining(delta)
	elif _moving:
		_walk_time += delta
	_height_visual = move_toward(_height_visual, state.height_level, CLIMB_SPEED * delta)
	if not state.color.is_equal_approx(_outfit):
		_outfit = state.color
		material = CharacterSheet.outfit_material(_outfit)
		_ghost.material = material
	_update_position()
	queue_redraw()
	_ghost.queue_redraw()


## Posiciona o Node para a ordenação (Y-sort) e calcula onde desenhar.
## No chão, ordena pela posição real. Em cima de um bloco, ordena logo DEPOIS
## do bloco em que está pisando (centro do tile + quase meio tile), senão o
## próprio bloco seria desenhado por cima do boneco.
func _update_position() -> void:
	var ground_pos := Game.grid_to_world(state.grid_pos)
	var sort_pos := ground_pos
	if state.height_level > 0 or _height_visual > 0.01:
		var center := Vector2i(floori(state.grid_pos.x + 0.5), floori(state.grid_pos.y + 0.5))
		sort_pos.y = Game.tile_to_world(center).y + Defs.TILE_H * 0.5 - 0.1
	position = sort_pos
	_draw_offset = ground_pos - sort_pos + Vector2(0, -_height_visual * Defs.LEVEL_HEIGHT)


## Onde o boneco aparece na tela (a câmera segue isto).
func visual_position() -> Vector2:
	return global_position + _draw_offset


# ===========================================================================
#  Movimento
# ===========================================================================

func _local_movement(delta: float) -> void:
	# WASD é relativo à TELA (W sobe na tela). Convertemos a direção da tela
	# para a grade isométrica e normalizamos lá, para a velocidade em tiles
	# ser sempre a mesma.
	var input := Input.get_vector("mover_esquerda", "mover_direita", "mover_cima", "mover_baixo")
	if Game.ui_blocking:
		input = Vector2.ZERO # menu aberto: fica parado
	if combat.is_dashing():
		input = Vector2.ZERO # a investida da espada é que move
	if combat.is_casting():
		input = Vector2.ZERO # conjurando um poder: fica parado
	_roll_cd = maxf(_roll_cd - delta, 0.0)
	if _roll_left > 0.0:
		_do_roll(delta)
		return
	if input != Vector2.ZERO and Input.is_action_just_pressed("esquivar") and _roll_cd <= 0.0 and not Game.ui_blocking:
		_roll_left = ROLL_DIST
		_roll_cd = ROLL_COOLDOWN
		_roll_dir = _screen_to_grid_dir(input)
		_facing = input
		Sfx.play_at("dodge", position)
		return
	_moving = input != Vector2.ZERO
	Game.set_meta("local_facing", _facing)
	Game.set_meta("local_moving", _moving)
	if not _moving:
		return
	_facing = input
	_walk_time += delta
	var gdir := _screen_to_grid_dir(input)
	_move(gdir * SPEED * state.speed_mult() * delta)
	_step_t -= delta
	if _step_t <= 0.0:
		_step_t = 0.32 / state.speed_mult()
		Sfx.play("step", -16.0)
		var g := Game.chunks.get_ground(Vector2i(state.grid_pos.round()))
		if g in [Defs.Ground.AREIA, Defs.Ground.NEVE, Defs.Ground.PLANALTO_TERRA]:
			var dc: Color = Defs.GROUND_INFO[g]["color"]
			CombatFx.puff(get_parent(), position + Vector2(0, 1), dc.lightened(0.2), 3, 18.0)


## Move com colisão, um eixo de cada vez (assim o boneco "desliza" nas paredes).
func _move(d: Vector2) -> void:
	var p := state.grid_pos
	var nx := p + Vector2(d.x, 0.0)
	if _is_free(nx):
		p = nx
	var ny := p + Vector2(0.0, d.y)
	if _is_free(ny):
		p = ny
	if p == state.grid_pos and d.length_squared() > 0.0:
		p = _slide_round(p, d)
	state.grid_pos = p
	# Atualiza em que altura está pisando (tile sob o centro do boneco).
	var center := Vector2i(floori(p.x + 0.5), floori(p.y + 0.5))
	var lvl := Game.chunks.get_move_level(center)
	if lvl >= 0:
		state.height_level = lvl


## Os 4 cantos do boneco estão em tiles onde dá para pisar, sem degrau
## maior que MAX_STEP em relação à altura atual? (tile x ocupa x-0.5 .. x+0.5)
func _is_free(p: Vector2) -> bool:
	for ox in [-RADIUS, RADIUS]:
		for oy in [-RADIUS, RADIUS]:
			var t := Vector2i(floori(p.x + ox + 0.5), floori(p.y + oy + 0.5))
			var lvl := Game.chunks.get_move_level(t)
			if lvl < 0 or absi(lvl - state.height_level) > MAX_STEP:
				return false
	return not Game.chunks.trunk_hit(p, RADIUS * 0.8) # árvore: só o tronco bloqueia


# ===========================================================================
#  Mineração manual: segura o botão esquerdo em cima de uma jazida
# ===========================================================================

func _local_mining(delta: float) -> void:
	hover_tile = Game.world_to_tile(get_global_mouse_position())
	var held := state.slot_item[state.selected_slot]
	var work := _work_here(hover_tile, held)
	can_mine_hover = work.get("ok", false)
	work_hint = work.get("why", "")
	# Com menu aberto ou mouse em cima da HUD, o clique é da interface.
	var mouse_on_ui := Game.ui_blocking or get_viewport().gui_get_hovered_control() != null
	if mouse_on_ui or not (Input.is_action_pressed("minerar") and can_mine_hover):
		is_mining = false
		mining_progress = 0.0
		return
	if hover_tile != mining_tile or not is_mining:
		mining_tile = hover_tile
		mining_progress = 0.0
	is_mining = true
	work_kind = work["kind"]
	work_with_axe = Defs.weapon_base(held) == Defs.Item.MACHADO and work_kind == "feature"
	_facing = (Game.tile_to_world(mining_tile) - Game.grid_to_world(state.grid_pos)).normalized()
	mining_progress += delta / maxf(float(work["time"]), 0.05)
	if mining_progress >= 1.0:
		mining_progress = 0.0
		var col := Color("9a6a3a")
		var ok := false
		# Não mexemos no inventário aqui: pedimos ao "host" (Game).
		if work_kind == "ore":
			col = Defs.ORE_INFO[Game.chunks.get_ore(mining_tile)]["color"]
			ok = Game.submit_command(Commands.mine(mining_tile, held))
		else:
			var h: Dictionary = Defs.HARVEST[Game.chunks.get_feature(mining_tile)]
			col = Defs.ITEM_INFO[h["item"]]["color"]
			ok = Game.submit_command(Commands.harvest(mining_tile, held))
			if ok:
				is_mining = false
		if ok:
			Sfx.play_at("mine", position, -4.0, randf_range(0.9, 1.1) * (0.7 if work_kind == "feature" else 1.0))
			CombatFx.puff(get_parent(), Game.tile_to_world(mining_tile) + Vector2(0, -4), col, 8, 50.0)


## O que dá para fazer no tile (minerar/quebrar) com o item da mão, já
## conferindo alcance, construção em cima e névoa.
func _work_here(tile: Vector2i, held: int) -> Dictionary:
	if Game.build_tool_active or Game.sim.building_at(tile) != null or not Game.is_revealed(tile):
		return {}
	if state.grid_pos.distance_to(Vector2(tile)) > MINE_REACH:
		return {}
	return CommandProcessor.work_target(tile, held)


# ===========================================================================
#  Desenho (placeholder: explorador de capacete)
# ===========================================================================

func _draw() -> void:
	_draw_body(self, true)
	if not is_local:
		var top := _draw_offset + Vector2(0, -40)
		var label := "%s  Nv.%d" % [state.display_name, state.level]
		UiStyle.draw_text(self, top, label, 11, Color("bfe6ff"), true)
		var w := 30.0
		draw_rect(Rect2(top + Vector2(-w / 2, 4), Vector2(w, 3)), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(top + Vector2(-w / 2, 4), Vector2(w * clampf(float(state.hp) / maxf(state.max_hp, 1.0), 0.0, 1.0), 3)), Color("7ad05a"))


## Linha da sprite sheet para a direção em que o boneco olha (na tela).
## Ordem das linhas (ver tools/process_sprite.gd): baixo, cima, esquerda, direita.
func _sprite_row() -> int:
	if absf(_facing.x) > absf(_facing.y):
		return 3 if _facing.x > 0.0 else 2
	return 0 if _facing.y > 0.0 else 1


func _draw_body(ci: CanvasItem, with_shadow: bool) -> void:
	# Desenha no lugar real (inclui a altura da montanha), não no ponto de ordenação.
	ci.draw_set_transform(_draw_offset)
	if with_shadow:
		_ellipse(ci, Vector2(0, 0), 7.0, 2.5, Color(0, 0, 0, 0.35))
	# Exploradora sem arte própria: cabelo longo atrás e na frente do corpo.
	var long_hair := state.sex == "f" and not CharacterSheet.has_female_art()
	if long_hair:
		CharacterSheet.draw_long_hair(ci, _sprite_row(), true)
	_draw_sprite(ci)
	if long_hair:
		CharacterSheet.draw_long_hair(ci, _sprite_row(), false)


func _draw_sprite(ci: CanvasItem) -> void:
	# Atacando: animação do corpo com a arma (se tiver a arte).
	var atk := combat.attack_sheet()
	if atk and not is_mining:
		atk.draw_frame(ci, _sprite_row(), combat.attack_col())
		return
	var sheet := CharacterSheet.get_default(state.sex)
	var mine_sheet := CharacterSheet.get_anim(CharacterSheet.ANIM_MINING, state.sex)
	if is_mining and work_with_axe:
		# Cortando árvore: golpes do machado no ritmo do progresso.
		var axe := CharacterSheet.get_anim(PlayerCombat.ATTACK_ANIM[Defs.Item.MACHADO], state.sex)
		if axe:
			axe.draw_frame(ci, _sprite_row(), mini(int(fmod(mining_progress * 2.0, 1.0) * axe.cols), axe.cols - 1))
			return
	if is_mining and mine_sheet:
		# O golpe acompanha o progresso: quadro 4 (picareta no chão) chega
		# junto com o item. Minério duro = golpe mais lento.
		var col := mini(int(mining_progress * mine_sheet.cols), mine_sheet.cols - 1)
		mine_sheet.draw_frame(ci, _sprite_row(), col)
		return
	# Com arma: pose segurando a arma (parado) ou andando com ela (se tiver arte).
	var hold := combat.hold_sheet(_moving)
	if hold and not is_mining:
		var hc := combat.hold_col()
		if _moving and combat.has_walk_art():
			hc = WALK_CYCLE[int(_walk_time * WALK_FPS) % WALK_CYCLE.size()]
		elif _moving and sheet:
			# Sem arte de andar com arma: pernas da caminhada normal + tronco
			# segurando a arma (cortados na cintura).
			var wc: int = WALK_CYCLE[int(_walk_time * WALK_FPS) % WALK_CYCLE.size()]
			sheet.draw_frame_band(ci, _sprite_row(), wc, HIP_Y, 2.0)
			hold.draw_frame_band(ci, _sprite_row(), hc, -200.0, HIP_Y)
			return
		hold.draw_frame(ci, _sprite_row(), hc)
		return
	if sheet:
		# Quadro 0 = parado; caminhada alterna 1,2,3,2 a WALK_FPS quadros/s.
		var col := 0
		if _moving:
			col = WALK_CYCLE[int(_walk_time * WALK_FPS) % WALK_CYCLE.size()]
		sheet.draw_frame(ci, _sprite_row(), col)
	else:
		_draw_placeholder(ci)
	# Sem animação de mineração: picareta desenhada em código.
	if is_mining and not work_with_axe:
		var side := 1.0 if _facing.x >= 0.0 else -1.0
		var swing := sin(Time.get_ticks_msec() * 0.025) * 0.8
		var hand := Vector2(side * 5.0, -12)
		var dir := _facing.rotated(swing * side)
		ci.draw_line(hand, hand + dir * 9.0, Color("7a5a3a"), 2.0)
		ci.draw_line(hand + dir * 9.0 + dir.orthogonal() * 3.0, hand + dir * 9.0 - dir.orthogonal() * 3.0, Color("b0b0b8"), 2.0)


## Boneco desenhado em código, usado se a sprite sheet não existir.
func _draw_placeholder(ci: CanvasItem) -> void:
	var col: Color = state.color
	var face_right := _facing.x >= 0.0
	var side := 1.0 if face_right else -1.0
	var bob := absf(sin(_walk_time * 12.0)) * 1.5 if _moving else 0.0
	var step := sin(_walk_time * 12.0) * 2.0 if _moving else 0.0
	# Pernas
	ci.draw_rect(Rect2(-3.5, -5 + step * 0.5, 3, 5), Color("3b3b48"))
	ci.draw_rect(Rect2(0.5, -5 - step * 0.5, 3, 5), Color("34343f"))
	# Mochila (atrás do corpo)
	ci.draw_rect(Rect2(-side * 6.0 - 2.0, -14 - bob, 4, 7), Color("6b4f32"))
	# Corpo (macacão na cor do jogador)
	ci.draw_rect(Rect2(-4, -14 - bob, 8, 10), col.darkened(0.15))
	ci.draw_rect(Rect2(-4, -14 - bob, 8, 2), col)
	# Cabeça + capacete
	ci.draw_circle(Vector2(0, -18 - bob), 4.5, Color("f0c8a0"))
	ci.draw_arc(Vector2(0, -18 - bob), 4.8, PI, TAU, 10, col.lightened(0.2), 3.0)
	# Visor olhando para o lado
	ci.draw_rect(Rect2(side * 1.0 - 1.0 + (1.0 if face_right else -1.0), -19 - bob, 3, 2), Color("2a3a4a"))


static func _ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, color)


# ===========================================================================
#  Esquiva (Espaço): rolamento rápido, sem levar dano
# ===========================================================================
const ROLL_DIST := 2.6 ## tiles
const ROLL_SPEED := 14.0 ## tiles/s
const ROLL_COOLDOWN := 0.9
var _roll_left := 0.0
var _roll_cd := 0.0
var _roll_dir := Vector2.ZERO
var _step_t := 0.0


func is_rolling() -> bool:
	return _roll_left > 0.0


func _do_roll(delta: float) -> void:
	var step := minf(ROLL_SPEED * delta, _roll_left)
	var before := state.grid_pos
	_move(_roll_dir * step)
	_roll_left -= step
	_walk_time += delta * 2.0
	if state.grid_pos.distance_squared_to(before) < 0.00001:
		_roll_left = 0.0


## Direção na TELA (WASD) -> direção na grade, normalizada.
static func _screen_to_grid_dir(input: Vector2) -> Vector2:
	return Vector2(
		input.x / Defs.TILE_W + input.y / Defs.TILE_H,
		input.y / Defs.TILE_H - input.x / Defs.TILE_W).normalized()


## Outro jogador (rede): para onde olha e se está andando.
func set_remote_anim(facing: Vector2, moving: bool) -> void:
	_facing = facing
	_moving = moving


## Bateu de frente num tronco: escorrega pelo lado (o que fica mais longe do
## centro do tronco), para contornar a árvore em vez de parar.
func _slide_round(p: Vector2, d: Vector2) -> Vector2:
	var side := Vector2(-d.y, d.x).normalized() * d.length()
	var base := Vector2i(floori(p.x + 0.5), floori(p.y + 0.5))
	var best := Vector2.INF
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var t := base + Vector2i(dx, dy)
			if Defs.trunk_radius(Game.chunks.get_feature(t)) > 0.0 and p.distance_to(Vector2(t)) < p.distance_to(best):
				best = Vector2(t)
	if best == Vector2.INF:
		return p
	if side.dot(p - best) < 0.0:
		side = -side
	for k: Vector2 in [side, (side + d) * 0.7]:
		if _is_free(p + k):
			return p + k
	return p
