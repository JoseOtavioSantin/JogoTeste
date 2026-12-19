class_name CharacterSheet
extends RefCounted
## Sprite sheet de personagem já processada por tools/process_sprite.gd:
## um PNG com a grade de quadros + um JSON com o tamanho de cada quadro.
## Linhas: baixo, cima, esquerda, direita. Colunas: parado, passo 1, 2, 3.

const DEFAULT_PATH := "res://assets/characters/explorador"
## Personagem feminina: se existir "exploradora.png" (e as animações
## "exploradora_<nome>"), é usada; senão usa a do explorador + cabelo longo.
const FEMALE_PATH := "res://assets/characters/exploradora"
## Cores de roupa para escolher (a 1ª é a original, sem troca de cor).
const OUTFIT_COLORS := [Color("e0b050"), Color("b3302a"), Color("2f5fb8"), Color("3f9a45"),
	Color("7a45b0"), Color("d070a0"), Color("2aa0a8"), Color("5a5a62"), Color("e8e4dc")]
static var _recolor_shader: Shader
## Animações extras do mesmo personagem: "<DEFAULT_PATH>_<nome>.png/.json".
const ANIM_MINING := "minerando"

## caminho -> sheet carregada (ou null se não existe), para carregar só uma vez.
static var _cache: Dictionary = {}

var texture: Texture2D
var frame_w := 0
var frame_h := 0
var cols := 4
var rows := 4
## Onde ficam os pés do personagem dentro do quadro (em pixels).
var anchor := Vector2.ZERO
## Pixels da imagem por pixel do mundo (arte com "detalhe"; 1 = pixel art).
var detail := 1


## Sprite padrão dos jogadores (caminhada). null se o arquivo não existir.
static func get_default(sex := "m") -> CharacterSheet:
	if sex == "f" and has_female_art():
		return get_cached(FEMALE_PATH)
	return get_cached(DEFAULT_PATH)


## Animação extra do personagem padrão (ex.: ANIM_MINING). null se não existir.
static func get_anim(anim_name: String, sex := "m") -> CharacterSheet:
	if sex == "f" and ResourceLoader.exists(FEMALE_PATH + "_" + anim_name + ".png"):
		return get_cached(FEMALE_PATH + "_" + anim_name)
	return get_cached(DEFAULT_PATH + "_" + anim_name)


## Existe a arte própria da personagem feminina?
static func has_female_art() -> bool:
	return ResourceLoader.exists(FEMALE_PATH + ".png")


## Material que pinta a roupa com a cor escolhida (null = cor original).
static func outfit_material(col: Color) -> ShaderMaterial:
	if col.is_equal_approx(OUTFIT_COLORS[0]):
		return null
	if _recolor_shader == null:
		_recolor_shader = load("res://entities/tunic_recolor.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _recolor_shader
	# A túnica original tem saturação ~0.74 e brilho ~0.70: as cores claras/escuras
	# ajustam o brilho; as cinzas tiram a saturação.
	m.set_shader_parameter("target_hsv", Vector3(col.h, col.s * 0.95, col.v * 0.85))
	return m


## Cabelo longo da exploradora (sem arte própria), desenhado junto da sprite
## do explorador. A cabeça da sprite vai de y -27 a -14 e x -7.5 a 7.5 (pés no
## 0,0). behind = parte de trás (desenhada ANTES do corpo); senão a da frente.
## row = direção (baixo, cima, esquerda, direita).
static func draw_long_hair(ci: CanvasItem, row: int, behind: bool) -> void:
	var hair := Color("e3ba63") # mesma cor do cabelo da sprite
	var dark := hair.darkened(0.38)
	match row:
		0: # de frente: mechas caindo dos lados do rosto até o peito
			if behind:
				for s in [-1.0, 1.0]:
					_strand(ci, [Vector2(6.0 * s, -21.0), Vector2(7.4 * s, -15.0), Vector2(7.0 * s, -9.5)], 3.6, 2.0, hair, dark)
		1: # de costas: cabelo descendo pelas costas
			if not behind:
				_strand(ci, [Vector2(0, -18.0), Vector2(0, -12.0), Vector2(0, -7.5)], 11.0, 7.0, hair, dark)
		2, 3: # de lado: rabo de cavalo atrás da cabeça
			if behind:
				var s := 1.0 if row == 2 else -1.0 # a nuca fica do lado oposto ao olhar
				_strand(ci, [Vector2(5.0 * s, -23.0), Vector2(9.0 * s, -19.0), Vector2(9.6 * s, -13.0), Vector2(8.2 * s, -8.5)], 4.2, 1.6, hair, dark)
				ci.draw_rect(Rect2(Vector2(7.0 * s - 1.4, -21.4), Vector2(2.8, 1.8)), Color("c0405a")) # laço


## Mecha: faixa que segue os pontos, afinando de w0 até w1, com contorno.
static func _strand(ci: CanvasItem, pts: Array, w0: float, w1: float, col: Color, edge: Color) -> void:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var n := pts.size()
	for i in n:
		var p: Vector2 = pts[i]
		var dir: Vector2 = (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var w := lerpf(w0, w1, float(i) / (n - 1)) * 0.5
		left.append(p + dir.orthogonal() * w)
		right.append(p - dir.orthogonal() * w)
	right.reverse()
	var poly := left + right
	var outline := PackedVector2Array(poly)
	outline.append(poly[0])
	ci.draw_colored_polygon(poly, col)
	ci.draw_polyline(outline, edge, 0.8)
	# fio de luz no meio
	var mid := PackedVector2Array()
	for i in n - 1:
		mid.append(pts[i] + Vector2(-0.6, 0))
	ci.draw_polyline(mid, col.lightened(0.3), 0.6)


static func get_cached(path: String) -> CharacterSheet:
	if not _cache.has(path):
		_cache[path] = load_sheet(path)
	return _cache[path]


## Carrega "<path>.png" + "<path>.json". Retorna null se faltar algum.
static func load_sheet(path: String) -> CharacterSheet:
	if not ResourceLoader.exists(path + ".png"):
		push_warning("Sprite de personagem não encontrada: %s.png (usando boneco simples)" % path)
		return null
	var meta := _read_json(path + ".json")
	if meta.is_empty():
		return null
	var s := CharacterSheet.new()
	s.texture = load(path + ".png")
	s.frame_w = int(meta["frame_w"])
	s.frame_h = int(meta["frame_h"])
	s.cols = int(meta.get("cols", 4))
	s.rows = int(meta.get("rows", 4))
	# Sheets antigas sem âncora: pés no meio da borda de baixo.
	s.anchor = Vector2(float(meta.get("anchor_x", s.frame_w / 2.0)), float(meta.get("anchor_y", s.frame_h)))
	s.detail = maxi(1, int(meta.get("detail", 1)))
	return s


static func _read_json(p: String) -> Dictionary:
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		push_warning("Sem metadados da sprite: " + p)
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed if parsed is Dictionary else {}


## Desenha um quadro com os PÉS no ponto (0,0) do CanvasItem.
func draw_frame(ci: CanvasItem, row: int, col: int, modulate := Color.WHITE) -> void:
	var src := Rect2(col * frame_w, row * frame_h, frame_w, frame_h)
	var k := float(detail)
	var dst := Rect2(-roundf(anchor.x / k), -anchor.y / k + 1.0, frame_w / k, frame_h / k)
	ci.draw_texture_rect_region(texture, dst, src, modulate)


## Desenha só uma faixa horizontal do quadro: de "top" até "bottom", em
## pixels do mundo medidos a partir dos pés (negativo = para cima).
## Usado para montar o boneco em duas partes (ex.: tronco com a arma + pernas
## andando).
func draw_frame_band(ci: CanvasItem, row: int, col: int, top: float, bottom: float, modulate := Color.WHITE) -> void:
	var k := float(detail)
	# linha do quadro (em pixels da imagem) para uma altura y do mundo
	var y0 := clampf(anchor.y - 1.0 * k + top * k, 0.0, frame_h)
	var y1 := clampf(anchor.y - 1.0 * k + bottom * k, 0.0, frame_h)
	if y1 <= y0:
		return
	var src := Rect2(col * frame_w, row * frame_h + y0, frame_w, y1 - y0)
	var dst := Rect2(-roundf(anchor.x / k), -anchor.y / k + 1.0 + y0 / k, frame_w / k, (y1 - y0) / k)
	ci.draw_texture_rect_region(texture, dst, src, modulate)
