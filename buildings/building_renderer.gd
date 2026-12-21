class_name BuildingRenderer
extends Node2D
## Desenha as construções lendo a Simulation (nunca muda nada).
##
## - Esteiras e os itens em cima delas são PLANOS: um único Node (este) desenha
##   todas em _draw, só as que estão na tela. Nada de Node por esteira/item.
##   Fica na camada do chão (z 0), abaixo da névoa e dos objetos altos.
## - Brocas e núcleos são ALTOS: cada um vira um Node2D leve dentro do YSort
##   (são poucos), para passar na frente/atrás do jogador e das árvores certo.
##
## As funções static de desenho também são usadas pela prévia de construção
## (BuildTool) e pelos ícones do menu (BuildMenu).

## Cores da esteira (tiradas da arte de referência: couro, madeira e ferro).
const BELT := Color("3b3029")
const BELT_SEAM := Color("231c18")
const WOOD := Color("9a5f2c")
const WOOD_DARK := Color("4e2c14")
const WOOD_LIGHT := Color("c88a4e")
const IRON := Color("74767e")
const CHEVRON := Color("dcae52")

var sim: Simulation
var y_root: Node2D
var _views: Dictionary[int, Node2D] = {}


func _ready() -> void:
	sim.building_added.connect(_on_added)
	sim.building_removed.connect(_on_removed)
	for b in sim.buildings.values():
		_on_added(b)


func _on_added(b: Building) -> void:
	if b is Conveyor:
		return # desenhada por este Node
	var v := TallView.new()
	v.b = b
	v.position = Game.grid_to_world(b.grid_center())
	y_root.add_child(v)
	_views[b.id] = v


func _on_removed(b: Building) -> void:
	if _views.has(b.id):
		_views[b.id].queue_free()
		_views.erase(b.id)


var _redraw_t := 0.0
var _shapes := {} ## forma de cada esteira (refeita a cada meio segundo)
var _shapes_t := 0.0


func _process(delta: float) -> void:
	# Esteiras redesenham ~30x/s (o movimento continua liso e custa metade).
	_redraw_t -= delta
	_shapes_t -= delta
	if _shapes_t <= 0.0:
		_shapes_t = 0.5
		_shapes.clear()
	if _redraw_t <= 0.0:
		_redraw_t = 1.0 / 30.0
		queue_redraw()


func _draw() -> void:
	# Só o que aparece na tela (com folga).
	var view := get_viewport_rect()
	var inv := get_canvas_transform().affine_inverse()
	var area := Rect2(inv * view.position, Vector2.ZERO).expand(inv * view.end).grow(48)
	var t := sim_time(sim)
	var visible_belts := [] # [esteira, centro, forma]
	for b in sim.buildings.values():
		if not (b is Conveyor):
			continue
		var c := Game.tile_to_world(b.origin)
		if not area.has_point(c):
			continue
		if not _shapes.has(b.id):
			_shapes[b.id] = sim.conveyor_shape(b)
		var shape: Dictionary = _shapes[b.id]
		visible_belts.append([b, c, shape])
		var fast: bool = b.type == Defs.Building.ESTEIRA_RAPIDA
		draw_conveyor(self, c, b.rot, t * (2.0 if fast else 1.0), Color(1.0, 0.92, 0.8) if fast else Color.WHITE, shape["side"], shape["cap_back"], shape["cap_front"])
	# Itens por cima de todas as esteiras (um item na divisa não fica cortado).
	for e in visible_belts:
		if not e[0].items.is_empty():
			_draw_items(e[0], e[1], e[2]["side"])


func _draw_items(cv: Conveyor, c: Vector2, side: Vector2i) -> void:
	var d := Vector2(Defs.DIRS[cv.rot])
	for i in cv.items.size():
		var p: float = cv.pos[i]
		if cv.moving[i]:
			p = minf(p + cv.speed * sim.alpha, 1.0)
		var at := c + iso(belt_at(d, Vector2(side), p, 0.0)) + Vector2(0, -2)
		ellipse(self, at + Vector2(0, 5), 4.5, Color(0, 0, 0, 0.3)) # sombra
		draw_texture_rect(UiStyle.item_icon(cv.items[i]), Rect2(at - Vector2(6, 6), Vector2(12, 12)), false)


# =============================================================================
#  Desenho estático (compartilhado com prévia e menu)
# =============================================================================

## Tempo da simulação em segundos (liso entre ticks), para animações.
static func sim_time(s: Simulation) -> float:
	return (s.tick_count + s.alpha) * Simulation.DT if s else 0.0


## Deslocamento na grade -> deslocamento em pixels (isométrico 2:1).
static func iso(v: Vector2) -> Vector2:
	return Vector2((v.x - v.y) * Defs.TILE_W * 0.5, (v.x + v.y) * Defs.TILE_H * 0.5)


static func _poly(ci: CanvasItem, c: Vector2, pts_grid: Array, col: Color) -> void:
	var pts := PackedVector2Array()
	for g in pts_grid:
		pts.append(c + iso(g))
	ci.draw_colored_polygon(pts, col)


## Esteira plana no tile de centro c (pixels), apontando para rot.
##   side: direção (na grade) de uma esteira que entra PELO LADO e nenhuma
##         por trás => desenha CURVA. Vector2i.ZERO = reta.
##   cap_back / cap_front: ponta solta atrás / na frente (desenha acabamento).
## Sem moldura entre tiles: esteiras vizinhas formam uma correia contínua.
static func draw_conveyor(ci: CanvasItem, c: Vector2, rot: int, t: float, mod := Color.WHITE,
		side := Vector2i.ZERO, cap_back := true, cap_front := true) -> void:
	var d := Vector2(Defs.DIRS[rot])
	var s := Vector2(side)
	var steps := 1 if side == Vector2i.ZERO else 10
	# Correia de couro: borda de um lado indo, do outro voltando.
	ci.draw_colored_polygon(_band(c, d, s, steps, -0.4, 0.4), BELT * mod)
	# Emendas do couro andando junto com os itens (é isso que dá a sensação
	# de movimento) + setas douradas.
	var speed := Conveyor.SPEED * Simulation.TICK_RATE
	for k in 3:
		var u := fposmod(t * speed + k / 3.0, 1.0)
		ci.draw_line(c + iso(belt_at(d, s, u, -0.38)), c + iso(belt_at(d, s, u, 0.38)), BELT_SEAM * mod, 1.0)
	var uc := fposmod(t * speed + 0.15, 1.0)
	if uc > 0.22 and uc < 0.9:
		ci.draw_polyline(PackedVector2Array([
			c + iso(belt_at(d, s, uc - 0.14, -0.2)), c + iso(belt_at(d, s, uc, 0.0)),
			c + iso(belt_at(d, s, uc - 0.14, 0.2))]), Color(CHEVRON, 0.9) * mod, 1.5)
	# Trilhos de madeira dos dois lados (contorno escuro + madeira + brilho).
	for v in [-1.0, 1.0]:
		ci.draw_colored_polygon(_band(c, d, s, steps, v * 0.4, v * 0.56), WOOD_DARK * mod)
		ci.draw_colored_polygon(_band(c, d, s, steps, v * 0.43, v * 0.52), WOOD * mod)
		var hl := PackedVector2Array()
		for k in steps + 1:
			hl.append(c + iso(belt_at(d, s, float(k) / steps, v * 0.45)))
		ci.draw_polyline(hl, WOOD_LIGHT * mod, 1.0)
	# Pontas soltas: rolo de ferro atravessado + cantoneiras.
	if cap_back:
		_cap(ci, c, d, s, 0.04, mod)
	if cap_front:
		_cap(ci, c, d, s, 0.96, mod)


## Faixa da correia entre os desvios v0 e v1 (polígono).
static func _band(c: Vector2, d: Vector2, s: Vector2, steps: int, v0: float, v1: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in steps + 1:
		pts.append(c + iso(belt_at(d, s, float(k) / steps, v0)))
	for k in range(steps, -1, -1):
		pts.append(c + iso(belt_at(d, s, float(k) / steps, v1)))
	return pts


static func _cap(ci: CanvasItem, c: Vector2, d: Vector2, s: Vector2, u: float, mod: Color) -> void:
	ci.draw_line(c + iso(belt_at(d, s, u, -0.42)), c + iso(belt_at(d, s, u, 0.42)), IRON.darkened(0.3) * mod, 3.0)
	ci.draw_line(c + iso(belt_at(d, s, u, -0.4)), c + iso(belt_at(d, s, u, 0.4)), IRON * mod, 1.0)
	for v in [-0.5, 0.5]:
		var p := c + iso(belt_at(d, s, u, v))
		ci.draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), IRON.darkened(0.35) * mod)
		ci.draw_rect(Rect2(p - Vector2(1, 1.5), Vector2(2, 2)), IRON.lightened(0.25) * mod)


## Ponto da correia em coordenadas da grade (relativo ao centro do tile):
## u = 0..1 ao longo do caminho (0 = entrada, 1 = saída), v = desvio lateral.
## Reta: de trás (-d/2) até a frente (+d/2). Curva: arco de 90° em volta do
## canto entre o lado de entrada (s) e a frente (d).
static func belt_at(d: Vector2, s: Vector2, u: float, v: float) -> Vector2:
	if s == Vector2.ZERO:
		return d * (u - 0.5) + Vector2(-d.y, d.x) * v
	var pivot := (s + d) * 0.5
	var a := clampf(u, 0.0, 1.0) * PI * 0.5
	return pivot + (-d * cos(a) - s * sin(a)) * maxf(0.5 + v, 0.0) # trilho de dentro não passa do canto


## Bloco isométrico de "size" tiles de lado e "h" pixels de altura, com a base
## centrada em c. Retorna o centro da face de cima.
static func draw_box(ci: CanvasItem, c: Vector2, size: int, h: float, top: Color, side: Color, mod := Color.WHITE) -> Vector2:
	var e := size * 0.5 * 0.94
	var top_l := c + iso(Vector2(-e, e))
	var bot := c + iso(Vector2(e, e))
	var right := c + iso(Vector2(e, -e))
	var up := Vector2(0, -h)
	ci.draw_colored_polygon(PackedVector2Array([top_l, bot, bot + up, top_l + up]), side.darkened(0.3) * mod)
	ci.draw_colored_polygon(PackedVector2Array([bot, right, right + up, bot + up]), side.darkened(0.1) * mod)
	var tc := c + up
	_poly(ci, tc, [Vector2(-e, -e), Vector2(e, -e), Vector2(e, e), Vector2(-e, e)], top * mod)
	# Arestas claras/escuras dão volume
	ci.draw_line(top_l + up, bot + up, top.lightened(0.2) * mod, 1.0)
	ci.draw_line(bot + up, right + up, top.lightened(0.2) * mod, 1.0)
	ci.draw_line(bot, bot + up, side.darkened(0.45) * mod, 1.0)
	return tc


## Broca 2x2: caixa de metal com a broca girando em cima.
static func draw_drill(ci: CanvasItem, c: Vector2, angle: float, ore_color: Color, mod := Color.WHITE) -> void:
	var tc := draw_box(ci, c, 2, 12.0, Color("7b7e88"), Color("5d606b"), mod)
	_poly(ci, tc, [Vector2(-0.7, -0.7), Vector2(0.7, -0.7), Vector2(0.7, 0.7), Vector2(-0.7, 0.7)], Color("4a4c55") * mod)
	# Parafusos nos cantos
	for g in [Vector2(-0.8, -0.8), Vector2(0.8, -0.8), Vector2(0.8, 0.8), Vector2(-0.8, 0.8)]:
		ci.draw_circle(tc + iso(g), 1.5, Color("b0b3bc") * mod)
	# Anel da cor do minério + broca (elipse = círculo visto em perspectiva).
	# Sem draw_set_transform: assim quem chama pode usar o seu (menu em escala).
	ellipse(ci, tc, 13.0, ore_color.darkened(0.2) * mod)
	ellipse(ci, tc, 10.0, Color("3a3b42") * mod)
	for k in 3:
		var a := angle + k * TAU / 3.0
		var tip := Vector2.from_angle(a) * 9.5
		ci.draw_line(tc, tc + Vector2(tip.x, tip.y * 0.5), Color("c9ccd4") * mod, 3.0)
	ellipse(ci, tc, 3.0, Color("e0e2e8") * mod)


## Núcleo 3x3: base de pedra com borda de bronze e um cristal que pulsa.
static func draw_core(ci: CanvasItem, c: Vector2, t: float, mod := Color.WHITE) -> void:
	var tc := draw_box(ci, c, 3, 20.0, Color("6a5a80"), Color("4c3f60"), mod)
	_poly(ci, tc, [Vector2(-1.1, -1.1), Vector2(1.1, -1.1), Vector2(1.1, 1.1), Vector2(-1.1, 1.1)], UiStyle.PANEL_BORDER * mod)
	_poly(ci, tc, [Vector2(-0.95, -0.95), Vector2(0.95, -0.95), Vector2(0.95, 0.95), Vector2(-0.95, 0.95)], Color("3c3150") * mod)
	var pulse := 0.5 + 0.5 * sin(t * 2.5)
	var glow := Color("7fe0ff")
	ellipse(ci, tc, 16.0 + pulse * 3.0, Color(glow, 0.18 + pulse * 0.12) * mod)
	# Cristal em pé
	var top := tc + Vector2(0, -26 - pulse * 2.0)
	var mid_l := tc + Vector2(-7, -12)
	var mid_r := tc + Vector2(7, -12)
	var bottom := tc + Vector2(0, -2)
	ci.draw_colored_polygon(PackedVector2Array([top, mid_l, bottom]), glow.lightened(0.3) * mod)
	ci.draw_colored_polygon(PackedVector2Array([top, bottom, mid_r]), glow.darkened(0.2) * mod)
	ci.draw_line(top, bottom, Color(1, 1, 1, 0.6 + pulse * 0.4) * mod, 1.0)


## Desenha qualquer construção por tipo (usado pela prévia e pelo menu).
static func draw_type(ci: CanvasItem, type: int, c: Vector2, rot: int, t: float, mod := Color.WHITE) -> void:
	var sh := sheet(type)
	if sh:
		draw_sheet(ci, sh, int(t * ANIM_FPS), c, Defs.BUILDING_INFO[type]["size"], mod, art_scale(type))
		draw_overlay(ci, type, c, rot, t, mod, null)
		return
	match type:
		Defs.Building.ESTEIRA: draw_conveyor(ci, c, rot, t, mod)
		Defs.Building.BROCA, Defs.Building.BROCA_2, Defs.Building.BROCA_3: draw_drill(ci, c, t * 3.0, Color("9a9a9a"), mod)
		Defs.Building.NUCLEO: draw_core(ci, c, t, mod)
		Defs.Building.ESTEIRA_RAPIDA: draw_conveyor(ci, c, rot, t * 2.0, mod * Color(1.0, 0.92, 0.8))
		_: draw_machine(ci, type, c, rot, t, mod, null)


## Construção alta (broca/núcleo): um Node2D leve dentro do YSort.
class TallView extends Node2D:
	var b: Building
	var _angle := 0.0

	var _light: PointLight2D ## brilho roxo da pedra de teleporte (ilumina à noite)

	func _ready() -> void:
		# Arte com "detalhe": filtro suave (com mipmaps) em vez de pixel duro.
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if b.type == Defs.Building.TELEPORTE:
			_light = PointLight2D.new()
			_light.texture = Vfx.light_tex()
			_light.texture_scale = 80.0 * 2.0 / 128.0
			_light.color = Color("b07aff")
			_light.position = Vector2(0, -8)
			_light.energy = 0.0
			add_child(_light)

	func _process(delta: float) -> void:
		if b is Drill and b.is_working():
			_angle += delta * 6.0
		if _light:
			var pulse := 1.0 + 0.2 * sin(Time.get_ticks_msec() * 0.003)
			_light.energy = 0.0 if Vfx.leve() else CaveView.darkness * 0.6 * pulse
		queue_redraw()

	func _draw() -> void:
		var sh := BuildingRenderer.sheet(b.type)
		# Broca parada (cheia, sem minério): sem o operário.
		if b is Drill and not b.is_working():
			sh = BuildingRenderer.idle_sheet(b.type)
		if sh:
			# Broca anima enquanto trabalha; parada (cheia) fica no quadro atual.
			# As outras (ex.: pedra de teleporte) animam sempre.
			var frame := int(_angle / 6.0 * BuildingRenderer.ANIM_FPS) if b is Drill \
				else int(BuildingRenderer.sim_time(Game.sim) * BuildingRenderer.ANIM_FPS)
			BuildingRenderer.draw_sheet(self, sh, frame, Vector2.ZERO, b.size, Color.WHITE, BuildingRenderer.art_scale(b.type))
			BuildingRenderer.draw_overlay(self, b.type, Vector2.ZERO, b.rot, BuildingRenderer.sim_time(Game.sim), Color.WHITE, b)
		elif b is Drill:
			var col: Color = Defs.ITEM_INFO[b.ore_item]["color"] if Defs.ITEM_INFO.has(b.ore_item) else Color.GRAY
			BuildingRenderer.draw_drill(self, Vector2.ZERO, _angle, col)
		elif b is Core:
			BuildingRenderer.draw_core(self, Vector2.ZERO, BuildingRenderer.sim_time(Game.sim))
		else:
			BuildingRenderer.draw_machine(self, b.type, Vector2.ZERO, b.rot, BuildingRenderer.sim_time(Game.sim), Color.WHITE, b)
		if b is Core:
			# Vida do acampamento (os saqueadores batem nela antes de roubar).
			var mx := Defs.core_max_hp()
			var hp := float(Game.world_state.get("core_hp", mx))
			if hp < mx:
				var r := Rect2(Vector2(-22, -58), Vector2(44, 5))
				draw_rect(r.grow(1), Color(0, 0, 0, 0.7))
				draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(hp / mx, 0.0, 1.0), r.size.y)), Color("e05a4a") if hp < mx * 0.3 else Color("6ad06a"))


## Elipse "deitada" (raio r na horizontal, r/2 na vertical), cheia.
static func ellipse(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 20:
		var a := k * TAU / 20.0
		pts.append(c + Vector2(cos(a) * r, sin(a) * r * 0.5))
	ci.draw_colored_polygon(pts, col)


# =============================================================================
#  Arte desenhada: assets/buildings/<sprite>.png + .json (tools/process_sprite.gd)
# =============================================================================

const ANIM_FPS := 6.0 ## quadros por segundo das construções animadas


## Folha de quadros da construção (Defs.BUILDING_INFO[...]["sprite"]), ou null
## se não existir (aí usa o desenho em código).
static func sheet(type: int) -> CharacterSheet:
	var sprite_name: String = Defs.BUILDING_INFO.get(type, {}).get("sprite", "")
	if sprite_name == "":
		return null
	return CharacterSheet.get_cached("res://assets/buildings/" + sprite_name)


## Tamanho da arte (Defs.BUILDING_INFO[...]["art_scale"], 1 = cheio).
static func art_scale(type: int) -> float:
	return Defs.BUILDING_INFO.get(type, {}).get("art_scale", 1.0)


## Versão "parada" (ex.: broca sem o operário), ou a normal se não existir.
static func idle_sheet(type: int) -> CharacterSheet:
	var sprite_name: String = Defs.BUILDING_INFO.get(type, {}).get("sprite", "")
	var path := "res://assets/buildings/" + sprite_name + "_parado"
	if sprite_name != "" and ResourceLoader.exists(path + ".png"):
		return CharacterSheet.get_cached(path)
	return sheet(type)


## Desenha o quadro "frame" com o pé (meio da borda de baixo da imagem) na
## ponta de baixo do losango ocupado: o prédio "pisa" certinho nos tiles dele.
## scale < 1 desenha menor, com a base continuando centrada nos tiles.
static func draw_sheet(ci: CanvasItem, sh: CharacterSheet, frame: int, c: Vector2, size: int, mod := Color.WHITE, scale := 1.0) -> void:
	var foot := c + iso(Vector2(size, size) * 0.5) * scale
	var fw := float(sh.frame_w)
	var fh := float(sh.frame_h)
	var src := Rect2((frame % sh.cols) * fw, 0, fw, fh)
	# Imagem com "detalhe" K: tem K pixels por pixel do mundo => desenha 1/K.
	var k := float(sh.detail) / scale
	# Horizontal pela âncora (centro do quadro original): se algo sai para um
	# lado (ex.: o operário da broca), o prédio continua centrado nos tiles.
	var dst := Rect2(Vector2(foot.x - sh.anchor.x / k, foot.y - fh / k + 1.0).round(), Vector2(fw, fh) / k)
	ci.draw_texture_rect_region(sh.texture, dst, src, mod)


# =============================================================================
#  Máquinas (desenho em código até chegar a arte)
# =============================================================================

## Seta no chão apontando para rot (divisor, filtro, braço, túnel, baú).
static func _arrow(ci: CanvasItem, c: Vector2, rot: int, col: Color, mod: Color) -> void:
	var d := Vector2(Defs.DIRS[rot])
	var s := Vector2(-d.y, d.x)
	_poly(ci, c, [d * 0.42, d * 0.05 + s * 0.25, d * 0.05 - s * 0.25], col * mod)


## Desenha uma máquina. b = a construção de verdade (null na prévia/menu).
static func draw_machine(ci: CanvasItem, type: int, c: Vector2, rot: int, t: float, mod: Color, b: Building) -> void:
	match type:
		Defs.Building.FORNALHA:
			var on: bool = b != null and b.is_working()
			var tc := draw_box(ci, c, 2, 16.0, Color("6a5a50"), Color("5a463a"), mod)
			_poly(ci, tc, [Vector2(-0.75, -0.75), Vector2(0.75, -0.75), Vector2(0.75, 0.75), Vector2(-0.75, 0.75)], Color("3a2e28") * mod)
			# chaminé
			var ch := tc + iso(Vector2(-0.4, -0.4))
			ci.draw_rect(Rect2(ch + Vector2(-4, -18), Vector2(8, 18)), Color("4a3a32") * mod)
			ci.draw_rect(Rect2(ch + Vector2(-5, -20), Vector2(10, 3)), Color("2a201c") * mod)
			# boca do fogo (face da frente)
			var mouth := c + iso(Vector2(0.95, 0.3)) + Vector2(0, -6)
			ci.draw_colored_polygon(PackedVector2Array([mouth + Vector2(-5, 3), mouth + Vector2(-5, -3), mouth + Vector2(2, -6), mouth + Vector2(2, 0)]), (Color("ffb040") if on else Color("2a1a12")) * mod)
			if on:
				var f := 0.5 + 0.5 * sin(t * 9.0)
				ci.draw_circle(mouth + Vector2(-1, -1), 3.0 + f, Color(1.0, 0.6, 0.2, 0.5) * mod)
				for k in 3:
					var sm := ch + Vector2(sin(t * 1.5 + k) * 3.0, -24 - fmod(t * 10.0 + k * 7.0, 20.0))
					ci.draw_circle(sm, 2.5 + k * 0.5, Color(0.5, 0.5, 0.5, 0.35) * mod)
		Defs.Building.BANCADA:
			var tc := draw_box(ci, c, 2, 10.0, Color("9a6a3a"), Color("6a4424"), mod)
			ci.draw_rect(Rect2(tc + Vector2(-10, -6), Vector2(12, 4)), Color("8a8e98") * mod) # bigorna
			ci.draw_rect(Rect2(tc + Vector2(-7, -2), Vector2(6, 4)), Color("5a5e68") * mod)
			ci.draw_line(tc + Vector2(6, -2), tc + Vector2(12, -10), Color("6a4424") * mod, 2.0) # martelo
			ci.draw_rect(Rect2(tc + Vector2(9, -13), Vector2(7, 4)), Color("9a9ea8") * mod)
		Defs.Building.DIVISOR, Defs.Building.FILTRO:
			var tc := draw_box(ci, c, 1, 5.0, Color("6a6e78") if type == Defs.Building.DIVISOR else Color("5a7a6a"), Color("4a4e58"), mod)
			_arrow(ci, tc, rot, CHEVRON, mod)
			_arrow(ci, tc, (rot + 1) % 4, Color(CHEVRON, 0.5), mod)
			_arrow(ci, tc, (rot + 3) % 4, Color(CHEVRON, 0.5), mod)
			if b is ItemFilter and b.filter != Defs.Item.NONE:
				ci.draw_texture_rect(UiStyle.item_icon(b.filter), Rect2(tc + Vector2(-5, -12), Vector2(10, 10)), false, mod)
		Defs.Building.TUNEL:
			var tc := draw_box(ci, c, 1, 7.0, Color("5a5048"), Color("3a322c"), mod)
			_poly(ci, tc, [Vector2(-0.3, -0.3), Vector2(0.3, -0.3), Vector2(0.3, 0.3), Vector2(-0.3, 0.3)], Color("141010") * mod)
			_arrow(ci, tc, rot, CHEVRON, mod)
		Defs.Building.BAU:
			var tc := draw_box(ci, c, 1, 9.0, Color("8a5a30"), Color("6a4224"), mod)
			ci.draw_line(tc + iso(Vector2(-0.45, 0.45)) + Vector2(0, 4), tc + iso(Vector2(0.45, 0.45)) + Vector2(0, 4), Color("d8b050") * mod, 1.5)
			_arrow(ci, tc, rot, Color(CHEVRON, 0.8), mod)
			if b is StorageChest and b.total() > 0:
				var k := float(b.total()) / StorageChest.CAP
				ci.draw_rect(Rect2(tc + Vector2(-6, -12), Vector2(12 * k, 2)), Color("8fd06a") * mod)
		Defs.Building.BRACO:
			ellipse(ci, c, 6.0, Color("4a4e58") * mod)
			var sw: float = b.swing() if b is Inserter else fmod(t, 1.0)
			var d := Vector2(Defs.DIRS[rot])
			var hand := c + iso(d * lerpf(0.45, -0.45, sw)) + Vector2(0, -10)
			var elbow := c + Vector2(0, -14)
			ci.draw_line(c + Vector2(0, -2), elbow, Color("c8a040") * mod, 2.5)
			ci.draw_line(elbow, hand, Color("c8a040") * mod, 2.0)
			ci.draw_circle(hand, 2.5, Color("8a8e98") * mod)
			if b is Inserter and b.held != Defs.Item.NONE:
				ci.draw_texture_rect(UiStyle.item_icon(b.held), Rect2(hand - Vector2(5, 7), Vector2(10, 10)), false, mod)
			_arrow(ci, c, rot, Color(CHEVRON, 0.7), mod)
		Defs.Building.GERADOR:
			var on: bool = b != null and b.is_working()
			var tc := draw_box(ci, c, 2, 14.0, Color("5a6a7a"), Color("3a4a5a"), mod)
			ellipse(ci, tc, 12.0, Color("2a3440") * mod)
			for k in 4:
				var a := (t * 4.0 if on else 0.0) + k * TAU / 4.0
				var tip := Vector2.from_angle(a) * 10.0
				ci.draw_line(tc, tc + Vector2(tip.x, tip.y * 0.5), Color("a8b0bc") * mod, 2.0)
			var glow := Color("7fe0ff") if on else Color("3a4a5a")
			ci.draw_circle(tc + Vector2(0, -12), 3.0, glow * mod)
			if on:
				ellipse(ci, tc + Vector2(0, -12), 8.0 + sin(t * 6.0) * 2.0, Color(0.5, 0.9, 1.0, 0.2) * mod)
		Defs.Building.TORRE:
			var tc := draw_box(ci, c, 2, 18.0, Color("6a6e78"), Color("4a4e58"), mod)
			var aim: Vector2 = iso(b.aim).normalized() if b is Turret else Vector2.from_angle(t)
			var head := tc + Vector2(0, -8)
			ellipse(ci, head + Vector2(0, 4), 9.0, Color("3a3e48") * mod)
			ci.draw_circle(head, 7.0, Color("8a8e98") * mod)
			ci.draw_line(head, head + aim * 14.0, Color("2a2e38") * mod, 4.0)
			if b is Turret:
				if b.ammo <= 0 and not Game.creative:
					ci.draw_string(ThemeDB.fallback_font, head + Vector2(-3, -12), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ff6a4a"))
				var k := float(b.ammo) / Turret.AMMO_MAX
				ci.draw_rect(Rect2(tc + Vector2(-10, 6), Vector2(20 * k, 2)), Color("e8c060") * mod)
		Defs.Building.MONTADORA:
			var on: bool = b != null and b.is_working()
			var tc := draw_box(ci, c, 2, 14.0, Color("6a7280"), Color("454c58"), mod)
			_poly(ci, tc, [Vector2(-0.8, -0.8), Vector2(0.8, -0.8), Vector2(0.8, 0.8), Vector2(-0.8, 0.8)], Color("2e333c") * mod)
			# duas engrenagens girando em cima
			for k in 2:
				var gc := tc + Vector2(-8 + k * 16, -3 + k * 2)
				var rot_a := (t * (3.0 if on else 0.0)) * (1.0 if k == 0 else -1.0)
				for j in 6:
					var a := rot_a + j * TAU / 6.0
					ci.draw_line(gc, gc + Vector2(cos(a) * 7.0, sin(a) * 3.5), Color("c8a040") * mod, 2.5)
				ellipse(ci, gc, 4.5, Color("d8b050") * mod)
				ellipse(ci, gc, 1.8, Color("5a4a20") * mod)
			# braço que monta (sobe e desce trabalhando)
			var arm := tc + Vector2(0, -16 - (absf(sin(t * 6.0)) * 4.0 if on else 0.0))
			ci.draw_line(tc + Vector2(0, -2), arm, Color("8a8e98") * mod, 3.0)
			ci.draw_rect(Rect2(arm + Vector2(-4, -3), Vector2(8, 4)), Color("b0b4bc") * mod)
			if b is Assembler and b.recipe >= 0:
				var item: int = b.recipe_info()["out"]
				ci.draw_texture_rect(UiStyle.item_icon(item), Rect2(tc + Vector2(-7, -38), Vector2(14, 14)), false, mod)
				if on:
					var r := Rect2(tc + Vector2(-12, 8), Vector2(24, 3))
					ci.draw_rect(r, Color(0, 0, 0, 0.6))
					ci.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(b.progress / Assembler.CRAFT_TICKS, 0.0, 1.0), r.size.y)), Color("8fd06a") * mod)
			elif b is Assembler:
				ci.draw_string(ThemeDB.fallback_font, tc + Vector2(-3, -24), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("f0c860"))
		Defs.Building.TELEPORTE:
			var tc := draw_box(ci, c, 2, 6.0, Color("5a5068"), Color("3a3448"), mod)
			for k in 4:
				var a := k * TAU / 4.0 + PI / 4.0
				var p := tc + Vector2(cos(a) * 11.0, sin(a) * 5.5)
				ci.draw_rect(Rect2(p + Vector2(-2, -14), Vector2(4, 14)), Color("6a6078") * mod)
				ci.draw_circle(p + Vector2(0, -15), 1.6, Color("c98cff") * mod)
			var pulse := 0.5 + 0.5 * sin(t * 3.0)
			ellipse(ci, tc, 9.0, Color(0.75, 0.5, 1.0, 0.35 + pulse * 0.3) * mod)
			for k in 3:
				var y := -fmod(t * 14.0 + k * 9.0, 26.0)
				ci.draw_circle(tc + Vector2(sin(t * 2.0 + k * 2.0) * 4.0, y), 1.2, Color(0.85, 0.7, 1.0, 1.0 + y / 26.0) * mod)
		_:
			draw_box(ci, c, Defs.BUILDING_INFO.get(type, {}).get("size", 1), 8.0, Color("777777"), Color("555555"), mod)


## Por cima da arte desenhada: só o que mexe ou informa (fumaça, fogo, canhão,
## seta de direção, item escolhido...). b = null na prévia e no menu.
## Posições em pixels do mundo, relativas ao centro do prédio (c).
static func draw_overlay(ci: CanvasItem, type: int, c: Vector2, rot: int, t: float, mod: Color, b: Building) -> void:
	var s := art_scale(type)
	match type:
		Defs.Building.FORNALHA, Defs.Building.GERADOR:
			if b == null or not b.is_working():
				return
			var fur := type == Defs.Building.FORNALHA
			var chimney := c + (Vector2(-2, -46) if fur else Vector2(-2, -52)) * s
			var mouth := c + (Vector2(3, -6) if fur else Vector2(-4, -2)) * s
			var f := 0.5 + 0.5 * sin(t * 11.0) * sin(t * 7.3)
			ci.draw_circle(mouth, 5.0 + f * 1.5, Color(1.0, 0.55, 0.15, 0.25 + f * 0.2) * mod)
			ci.draw_circle(mouth, 2.5 + f, Color(1.0, 0.85, 0.4, 0.35) * mod)
			for k in 4:
				var life := fmod(t * 0.7 + k * 0.25, 1.0)
				var p := chimney + Vector2(sin(t * 1.3 + k * 1.7) * 3.0 + life * 5.0, -life * 26.0)
				ci.draw_circle(p, 2.0 + life * 4.0, Color(0.55, 0.55, 0.58, 0.45 * (1.0 - life)) * mod)
		Defs.Building.TORRE:
			var head := c + Vector2(0, -44) * s
			var aim: Vector2 = iso(b.aim).normalized() if b is Turret else Vector2.from_angle(t)
			ellipse(ci, head + Vector2(0, 3), 9.0, Color("3a3e48") * mod)
			ci.draw_circle(head, 6.5, Color("8a8e98") * mod)
			ci.draw_circle(head + Vector2(-2, -2), 2.5, Color("b0b4bc") * mod)
			ci.draw_line(head, head + aim * 14.0, Color("2a2e38") * mod, 4.0)
			ci.draw_line(head + aim * 12.0, head + aim * 15.0, Color("15171c") * mod, 5.0)
			if b is Turret:
				if b.ammo <= 0 and not Game.creative:
					ci.draw_string(ThemeDB.fallback_font, head + Vector2(-3, -12), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ff6a4a"))
				var k := float(b.ammo) / Turret.AMMO_MAX
				ci.draw_rect(Rect2(c + Vector2(-10, 14), Vector2(20, 3)), Color(0, 0, 0, 0.6))
				ci.draw_rect(Rect2(c + Vector2(-10, 14), Vector2(20 * k, 3)), Color("e8c060") * mod)
		Defs.Building.DIVISOR, Defs.Building.FILTRO, Defs.Building.TUNEL, Defs.Building.BAU, Defs.Building.BRACO:
			# Seta de direção no chão, na frente da peça (por cima da arte).
			var d := Vector2(Defs.DIRS[rot])
			var tip := c + iso(d * 0.62)
			if type != Defs.Building.BAU: # o baú não gira
				_poly(ci, tip, [d * 0.16, d * -0.1 + Vector2(-d.y, d.x) * 0.16, d * -0.1 - Vector2(-d.y, d.x) * 0.16], CHEVRON * mod)
			if type == Defs.Building.DIVISOR:
				for side in [1, 3]:
					var d2 := Vector2(Defs.DIRS[(rot + side) % 4])
					var t2 := c + iso(d2 * 0.62)
					_poly(ci, t2, [d2 * 0.12, d2 * -0.08 + Vector2(-d2.y, d2.x) * 0.12, d2 * -0.08 - Vector2(-d2.y, d2.x) * 0.12], Color(CHEVRON, 0.55) * mod)
			if b is ItemFilter and b.filter != Defs.Item.NONE:
				ci.draw_texture_rect(UiStyle.item_icon(b.filter), Rect2(c + Vector2(-6, -36) * s, Vector2(12, 12)), false, mod)
			if b is Inserter and b.held != Defs.Item.NONE:
				ci.draw_texture_rect(UiStyle.item_icon(b.held), Rect2(c + Vector2(-2, -46) * s, Vector2(10, 10)), false, mod)
			if b is StorageChest and b.total() > 0:
				var k := float(b.total()) / StorageChest.CAP
				ci.draw_rect(Rect2(c + Vector2(-8, 8), Vector2(16, 2)), Color(0, 0, 0, 0.6))
				ci.draw_rect(Rect2(c + Vector2(-8, 8), Vector2(16 * k, 2)), Color("8fd06a") * mod)
