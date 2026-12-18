class_name Minimap
extends Control
## Minimapa em losango (mesma orientação da visão isométrica do jogo).
##
## Guarda uma imagem de GRID x GRID tiles em volta do jogador, um pixel por
## tile. Como montar a imagem inteira custaria um "soluço", ela é refeita aos
## poucos (ROWS_PER_FRAME linhas por quadro) e só trocada quando fica pronta.
## Entre uma troca e outra, o desenho é deslocado pela posição do jogador,
## então o mapa anda liso.
## Respeita a névoa: o que não foi descoberto aparece escuro.

const GRID := 56 ## tiles de lado (raio de 28 tiles em volta do jogador)
const PX := 2.2 ## meia largura, em pixels de tela, de cada tile no losango
const ROWS_PER_FRAME := 7

var state: PlayerState

var _img := Image.create_empty(GRID, GRID, false, Image.FORMAT_RGBA8)
var _tex: ImageTexture
var _tex_origin := Vector2i.ZERO ## tile do canto (0,0) da textura em uso
var _build_origin := Vector2i.ZERO ## tile do canto da imagem sendo montada
var _build_row := 0
var _rest := 0.0 ## pausa entre uma remontagem e outra (economiza processamento)
var _last_pos := Vector2.INF


func _ready() -> void:
	custom_minimum_size = Vector2(GRID * 2.0 * PX, GRID * PX) + Vector2(8, 8)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tex = ImageTexture.create_from_image(_img)
	_start_build()


func _start_build() -> void:
	_build_origin = Vector2i(state.grid_pos.round()) - Vector2i(GRID / 2, GRID / 2)
	_build_row = 0


func _process(delta: float) -> void:
	if Game.chunks == null:
		return
	if state.grid_pos.distance_squared_to(_last_pos) > 0.0004:
		_last_pos = state.grid_pos
		queue_redraw()
	if _rest > 0.0:
		_rest -= delta
		return
	var end := mini(_build_row + ROWS_PER_FRAME, GRID)
	for y in range(_build_row, end):
		for x in GRID:
			_img.set_pixel(x, y, _tile_color(_build_origin + Vector2i(x, y)))
	_build_row = end
	if _build_row >= GRID:
		_tex.update(_img)
		_tex_origin = _build_origin
		_start_build()
		_rest = 0.5
		queue_redraw()


func _tile_color(t: Vector2i) -> Color:
	var chunks := Game.chunks
	if not chunks.reveal_all and not Game.is_revealed(t):
		return Color(0.04, 0.04, 0.06, 0.85)
	var g := chunks.get_ground(t)
	if g < 0:
		return Color(0, 0, 0, 0.6) # chunk não carregado
	if Game.sim and Game.sim.cells.has(t):
		var b := Game.sim.building_at(t)
		return Color("8a8478") if b is Conveyor else Color("d8b060") # esteira / broca e núcleo
	var ore := chunks.get_ore(t)
	if ore > Defs.Ore.NONE:
		return Defs.ITEM_INFO[Defs.ORE_INFO[ore]["item"]]["color"].lightened(0.15)
	var info: Dictionary = Defs.GROUND_INFO[g]
	var c: Color = info["color"]
	c = c.lightened(info["height"] * 0.08) # montanhas mais claras no alto
	if Defs.is_feature_solid(chunks.get_feature(t)):
		c = c.darkened(0.35) # árvores e pedras
	return c


func _draw() -> void:
	# Eixos do losango: um passo em x na grade vai para (+PX, +PX/2) na tela,
	# um passo em y vai para (-PX, +PX/2). Igual ao Game.grid_to_world.
	var center := size / 2.0
	var ax := Vector2(PX, PX / 2.0)
	var ay := Vector2(-PX, PX / 2.0)
	# Onde o jogador está dentro da textura (em tiles, com fração).
	var p := state.grid_pos - Vector2(_tex_origin) + Vector2(0.5, 0.5)
	# Desenha a textura de modo que o ponto "p" caia no centro do controle.
	var origin := center - (ax * p.x + ay * p.y)
	# Recorte: só o losango fixo do centro (raio 30 tiles) aparece.
	var r := (GRID / 2.0 - 2.0)
	var clip := PackedVector2Array([
		center + ax * -r + ay * -r, center + ax * r + ay * -r,
		center + ax * r + ay * r, center + ax * -r + ay * r])
	draw_colored_polygon(clip, Color(0.05, 0.05, 0.07, 0.9))
	# Textura como polígono com UV, cortada pelo losango (sem shader).
	var uvs := PackedVector2Array()
	for v in clip:
		# inverte "origin + ax*u + ay*v" para achar a UV de cada canto
		var d := v - origin
		var det := ax.x * ay.y - ax.y * ay.x
		var u := (d.x * ay.y - d.y * ay.x) / det
		var w := (ax.x * d.y - ax.y * d.x) / det
		uvs.append(Vector2(u, w) / GRID)
	draw_polygon(clip, PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]), uvs, _tex)
	# Borda bronze e o jogador (ponto dourado com contorno).
	clip.append(clip[0])
	draw_polyline(clip, UiStyle.PANEL_BORDER, 2.0)
	draw_circle(center, 3.5, Color.BLACK)
	draw_circle(center, 2.5, UiStyle.SLOT_SELECTED)
	# Marcas do mapa e a sacola (se estiverem no pedaço mostrado).
	var marks: Array = []
	for pin in Game.world_state.get("pins", []):
		marks.append([pin, Color("e05a4a")])
	var drops: Dictionary = Game.world_state.get("drops", {})
	for id in drops:
		if drops[id]["kind"] == "bag":
			marks.append([drops[id]["pos"], Color("ffb05a")])
	for m in marks:
		var d: Vector2 = Vector2(m[0]) - state.grid_pos
		if absf(d.x) < r and absf(d.y) < r:
			var q := center + ax * d.x + ay * d.y
			draw_circle(q, 3.0, Color.BLACK)
			draw_circle(q, 2.0, m[1])
