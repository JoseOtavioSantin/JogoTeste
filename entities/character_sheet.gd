class_name CharacterSheet
extends RefCounted
## Sprite sheet de personagem já processada por tools/process_sprite.gd:
## um PNG com a grade de quadros + um JSON com o tamanho de cada quadro.
## Linhas: baixo, cima, esquerda, direita. Colunas: parado, passo 1, 2, 3.

const DEFAULT_PATH := "res://assets/characters/explorador"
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
static func get_default() -> CharacterSheet:
	return get_cached(DEFAULT_PATH)


## Animação extra do personagem padrão (ex.: ANIM_MINING). null se não existir.
static func get_anim(anim_name: String) -> CharacterSheet:
	return get_cached(DEFAULT_PATH + "_" + anim_name)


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
