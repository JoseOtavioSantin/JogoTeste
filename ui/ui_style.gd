class_name UiStyle
extends RefCounted
## Visual comum de toda a interface (HUD e menus): cores, painéis e ícones dos
## itens. Tudo gerado em código, como a arte do mundo (TileArt), para não
## depender de arquivos de imagem. Os ícones podem ser trocados por arte
## desenhada depois: é só mudar item_icon().

# --- Paleta -------------------------------------------------------------------
const PANEL_BG := Color(0.11, 0.10, 0.14, 0.92)
const PANEL_BORDER := Color("7a6440") ## bronze
const SLOT_BG := Color(0.17, 0.15, 0.20, 0.95)
const SLOT_BORDER := Color("4a4252")
const SLOT_HOVER := Color("8a7a96")
const SLOT_SELECTED := Color("f0c860") ## dourado
const TEXT := Color("f2e8d5")
const TEXT_DIM := Color(0.95, 0.91, 0.84, 0.55)
const HP_COLOR := Color("d24a4a")
const XP_COLOR := Color("d8b04a")
const MANA_COLOR := Color("4a7ad8")

static var _theme: Theme
static var _icons: Dictionary = {} ## Defs.Item -> ImageTexture


## Tema aplicado na raiz da HUD e dos menus: fontes com contorno, painéis e
## dicas (tooltips) no mesmo estilo.
static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font_size = 15
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.85))
	t.set_constant("outline_size", "Label", 4)
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_stylebox("panel", "TooltipPanel", panel_box(6))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 14)
	_theme = t
	return t


## Painel com borda bronze e cantos arredondados.
static func panel_box(margin := 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = PANEL_BORDER
	sb.set_border_width_all(2)
	sb.border_width_top = 3
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(margin)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	return sb


## Desenha uma barra (vida/XP) com fundo, preenchimento, brilho e texto.
static func draw_bar(ci: CanvasItem, rect: Rect2, value: float, max_value: float, color: Color, text := "") -> void:
	ci.draw_rect(rect, Color(0, 0, 0, 0.55))
	var ratio := clampf(value / maxf(max_value, 1.0), 0.0, 1.0)
	if ratio > 0.0:
		var fill := Rect2(rect.position + Vector2(1, 1), Vector2((rect.size.x - 2) * ratio, rect.size.y - 2))
		ci.draw_rect(fill, color)
		# faixa clara em cima dá volume à barra
		ci.draw_rect(Rect2(fill.position, Vector2(fill.size.x, maxf(2.0, fill.size.y * 0.3))), color.lightened(0.25))
	ci.draw_rect(rect, Color(0, 0, 0, 0.9), false, 1.0)
	if text != "":
		draw_text(ci, rect.position + Vector2(rect.size.x / 2.0, rect.size.y / 2.0 + 4.5), text, 12, TEXT, true)


## Texto com contorno. centered = x é o centro do texto.
static func draw_text(ci: CanvasItem, pos: Vector2, text: String, size: int, color: Color, centered := false) -> void:
	var font := ThemeDB.fallback_font
	if centered:
		pos.x -= font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0
	ci.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, 0.9))
	ci.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


# =============================================================================
#  Ícones dos itens (16x16, mostrados em 2x)
# =============================================================================

static func item_icon(item: int) -> Texture2D:
	if item == Defs.Item.NONE:
		return null
	if not _icons.has(item):
		var art := _art_icon(item)
		if art and Defs.ITEM_INFO[item].has("element"):
			_tint_art(art, Defs.ITEM_INFO[item]["color"])
		_icons[item] = ImageTexture.create_from_image(art if art else _make_icon(item))
	return _icons[item]


static func _make_icon(item: int) -> Image:
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = item * 7919
	var c: Color = Defs.ITEM_INFO[item]["color"]
	match item:
		Defs.Item.CRISTAL_PULSANTE:
			_icon_crystal(img, c)
		Defs.Item.CARVAO:
			_icon_lump(img, Color("2e2b2b"), rng)
			for k in 5: # brilho de carvão
				_put(img, rng.randi_range(5, 11), rng.randi_range(5, 11), Color("6d6a72"))
		Defs.Item.METAL_VIVO:
			_icon_lump(img, c.darkened(0.25), rng)
			_blob(img, 8, 8, 3.2, 2.6, c.lightened(0.2))
			_put(img, 7, 6, Color.WHITE)
		Defs.Item.ESPADA:
			_line(img, Vector2(12, 3), Vector2(5, 10), c, 2) # lâmina
			_line(img, Vector2(13, 3), Vector2(6, 10), c.lightened(0.4), 1)
			_line(img, Vector2(3, 8), Vector2(7, 12), Color("c9a040"), 1) # guarda
			_line(img, Vector2(4, 11), Vector2(2, 13), Color("6b4428"), 2) # cabo
		Defs.Item.ARCO:
			for k in 11:
				var a := lerpf(-1.25, 1.25, k / 10.0)
				_put(img, int(round(4 + cos(a) * 7.0)), int(round(8 + sin(a) * 6.5)), c)
				_put(img, int(round(5 + cos(a) * 7.0)), int(round(8 + sin(a) * 6.5)), c.darkened(0.3))
			_line(img, Vector2(6, 2), Vector2(6, 14), Color("e8e0d0"), 1) # corda
		Defs.Item.CAJADO:
			_line(img, Vector2(4, 14), Vector2(10, 5), Color("7a5232"), 2)
			_blob(img, 11, 4, 2.6, 2.6, c)
			_put(img, 10, 3, Color.WHITE)
		Defs.Item.PICARETA_1, Defs.Item.PICARETA_2, Defs.Item.PICARETA_3, Defs.Item.PICARETA_4:
			_line(img, Vector2(4, 14), Vector2(10, 4), Color("7a5232"), 2) # cabo
			for k in 9: # cabeça curva
				var a := lerpf(-0.9, 0.9, k / 8.0)
				_put(img, int(round(10 + cos(a + 2.4) * 6.0)), int(round(5 + sin(a + 2.4) * 3.5)), c)
				_put(img, int(round(10 + cos(a + 2.4) * 6.0)), int(round(6 + sin(a + 2.4) * 3.5)), c.darkened(0.3))
		Defs.Item.MADEIRA:
			for y in range(5, 12):
				for x in range(2, 14):
					_put(img, x, y, c.darkened(0.1 if (y % 3) == 0 else 0.0))
			_blob(img, 13, 8.5, 2.2, 3.6, Color("d8b080")) # ponta cortada
			_put(img, 13, 8, Color("8a5a30"))
		Defs.Item.PEDRA:
			_icon_lump(img, c, rng)
		Defs.Item.MACHADO:
			_line(img, Vector2(3, 14), Vector2(11, 4), Color("7a5232"), 2)
			_blob(img, 11, 5, 3.2, 3.4, c)
			_line(img, Vector2(13, 2), Vector2(14, 8), c.lightened(0.4), 1)
		_:
			# Minério: pedra puxada para a cor do metal, com veios grandes dele
			# (precisa dar para diferenciar ferro de cobre mesmo pequenininho).
			_icon_lump(img, Color("6f6a66").lerp(c, 0.45), rng)
			for k in 4:
				var x := rng.randi_range(4, 10)
				var y := rng.randi_range(5, 10)
				_put(img, x, y, c.lightened(0.15))
				_put(img, x + 1, y, c)
				_put(img, x, y + 1, c.darkened(0.15))
				_put(img, x + 1, y + 1, c.darkened(0.25))
				_put(img, x, y - 1, c.lightened(0.4))
	_outline(img, Color(0.08, 0.06, 0.06))
	return img


## Pedra arredondada com luz em cima-esquerda.
static func _icon_lump(img: Image, base: Color, rng: RandomNumberGenerator) -> void:
	for y in 16:
		for x in 16:
			var nx := (x + 0.5 - 8.0) / 6.2
			var ny := (y + 0.5 - 9.0) / 5.2
			if nx * nx + ny * ny <= 1.0:
				var light := -(nx + ny) * 0.5
				var col := base.lightened(light * 0.35) if light > 0 else base.darkened(-light * 0.4)
				_put(img, x, y, col.darkened(rng.randf_range(0.0, 0.08)))


static func _blob(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	for y in 16:
		for x in 16:
			var nx := (x + 0.5 - cx) / rx
			var ny := (y + 0.5 - cy) / ry
			if nx * nx + ny * ny <= 1.0:
				_put(img, x, y, col)


## Cristal: losango alongado com face clara e face escura.
static func _icon_crystal(img: Image, c: Color) -> void:
	for y in range(1, 15):
		var half := 5.5 * (1.0 - absf(y - 8.0) / 7.0)
		for x in 16:
			var dx := x + 0.5 - 8.0
			if absf(dx) <= half:
				var col := c.lightened(0.3) if dx < 0 else c.darkened(0.15)
				if absf(dx) < 0.8:
					col = c.lightened(0.55) # aresta do meio
				_put(img, x, y, col)


## Contorno escuro de 1 px em volta de tudo que não é transparente.
static func _outline(img: Image, col: Color) -> void:
	var copy := img.duplicate() as Image
	for y in 16:
		for x in 16:
			if copy.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var p: Vector2i = Vector2i(x, y) + d
				if p.x >= 0 and p.x < 16 and p.y >= 0 and p.y < 16 and copy.get_pixel(p.x, p.y).a > 0.0:
					img.set_pixel(x, y, col)
					break


static func _put(img: Image, x: int, y: int, col: Color) -> void:
	if x >= 0 and x < 16 and y >= 0 and y < 16:
		img.set_pixel(x, y, col)


## Linha grossa no ícone (para as armas).
static func _line(img: Image, a: Vector2, b: Vector2, col: Color, width: int) -> void:
	var steps := int(ceil(a.distance_to(b) * 2.0)) + 1
	for i in steps:
		var p := a.lerp(b, i / float(maxi(steps - 1, 1)))
		for w in width:
			_put(img, int(round(p.x)) + w, int(round(p.y)), col)


## Arquivo com a arte dos itens que têm "art" no Defs (quadro da folha).
const ITEM_ART := "res://assets/items/armas"


## Folha de arte dos itens (ou null se não existir).
static func item_sheet() -> CharacterSheet:
	if not ResourceLoader.exists(ITEM_ART + ".png"):
		return null
	return CharacterSheet.get_cached(ITEM_ART)


## Ícone a partir da arte desenhada (32x32, reduzido com suavidade), ou null.
static func _art_icon(item: int) -> Image:
	var frame: int = Defs.ITEM_INFO[item].get("art", -1)
	var sh := item_sheet()
	if frame < 0 or sh == null:
		return null
	var img := sh.texture.get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	var r := img.get_region(Rect2i(frame * sh.frame_w, 0, sh.frame_w, sh.frame_h))
	r.resize(32, 32, Image.INTERPOLATE_LANCZOS)
	return r


## Arma com elemento usando a arte da arma base: puxa as cores para a do
## elemento e põe uma "joia" no canto, para diferenciar no inventário.
static func _tint_art(img: Image, col: Color) -> void:
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.05:
				var l := c.get_luminance()
				var t := Color(col.r * (0.4 + l), col.g * (0.4 + l), col.b * (0.4 + l), c.a)
				img.set_pixel(x, y, c.lerp(t, 0.45))
	var w := img.get_width()
	for y in range(w - 9, w - 2):
		for x in range(w - 9, w - 2):
			var d := Vector2(x - (w - 5.5), y - (w - 5.5)).length()
			if d <= 3.6:
				img.set_pixel(x, y, Color(0.08, 0.06, 0.06) if d > 2.6 else col.lightened(0.25 if d < 1.2 else 0.0))
