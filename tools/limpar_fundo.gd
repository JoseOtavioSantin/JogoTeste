extends SceneTree
## Prepara uma imagem de IA para o tools/process_sprite.gd:
##  1. Descobre a cor do fundo (mediana das bordas) e troca por magenta puro
##     (#FF00FF), mesmo que a IA tenha feito rosa, vinho ou roxo.
##  2. Apaga o selo "Made with AI" do canto de cima à direita.
##  3. (opcional) espelha a linha 3 (olhando para a esquerda) para a linha 4,
##     quando a IA desenhou as duas olhando para o mesmo lado.
##
## Uso:
##   godot --headless --path . -s res://tools/limpar_fundo.gd -- <entrada> <saida.png> [linhas] [colunas] [espelhar]
##   (espelhar = 1 para refazer a linha "direita")
##   Depois, quadros para copiar: "0,3=0,1e" (o 0,1 espelhado vai para o 0,3).
##   "sombra" = também apaga a sombra que a IA pinta no tom do fundo (cuidado:
##   come partes do desenho que tenham esse mesmo tom).

const FLOOD_DIST := 60.0 ## fundo ligado à borda: até esta distância de cor
const GLOBAL_DIST := 35.0 ## fundo solto (entre as pernas etc.): bem parecido
const MAGENTA := Color8(255, 0, 255)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Uso: -- <entrada> <saida.png> [linhas] [colunas] [espelhar]")
		quit(1)
		return
	var img := Image.load_from_file(_abs(args[0]))
	if img == null or img.is_empty():
		printerr("Não consegui abrir ", args[0])
		quit(1)
		return
	img.convert(Image.FORMAT_RGBA8)
	var rows := int(args[2]) if args.size() > 2 else 4
	var cols := int(args[3]) if args.size() > 3 else 4
	var mirror := args.size() > 4 and args[4] == "1"
	var shadow := args.has("sombra")
	var w := img.get_width()
	var h := img.get_height()
	var bg := _border_color(img)
	print("Fundo detectado: ", bg.to_html(false))
	_remove_badge(img, bg)
	# Fundo ligado à borda (flood fill) + pixels quase iguais ao fundo.
	var is_bg := PackedByteArray()
	is_bg.resize(w * h)
	var stack: Array[int] = []
	for x in w:
		stack.append(x)
		stack.append((h - 1) * w + x)
	for y in h:
		stack.append(y * w)
		stack.append(y * w + w - 1)
	while not stack.is_empty():
		var i: int = stack.pop_back()
		if is_bg[i] == 1:
			continue
		var x := i % w
		var y := i / w
		if _dist(img.get_pixel(x, y), bg) > FLOOD_DIST:
			continue
		is_bg[i] = 1
		if x > 0: stack.append(i - 1)
		if x < w - 1: stack.append(i + 1)
		if y > 0: stack.append(i - w)
		if y < h - 1: stack.append(i + w)
	for y in h:
		for x in w:
			if is_bg[y * w + x] == 1 or _dist(img.get_pixel(x, y), bg) < GLOBAL_DIST:
				img.set_pixel(x, y, MAGENTA)
				is_bg[y * w + x] = 1
	# Franja e "sombra": na borda do desenho sobra uma mistura com o fundo, e a
	# IA ainda pinta uma sombra no tom do fundo (vinho escuro). Preenche a partir
	# do fundo tudo que puxa para a cor ou para o TOM do fundo (tom raro na arte).
	var front: Array[int] = []
	if not shadow:
		is_bg = PackedByteArray() # nada a espalhar
	for i in is_bg.size():
		if is_bg[i] == 1:
			front.append(i)
	while not front.is_empty():
		var i: int = front.pop_back()
		var x := i % w
		var y := i / w
		for n in [i - 1 if x > 0 else -1, i + 1 if x < w - 1 else -1, i - w if y > 0 else -1, i + w if y < h - 1 else -1]:
			if n < 0 or is_bg[n] == 1:
				continue
			var c := img.get_pixel(n % w, n / w)
			var dh := absf(c.h - bg.h)
			dh = minf(dh, 1.0 - dh)
			if _dist(c, bg) < FLOOD_DIST * 1.7 or (dh < 0.05 and c.s > 0.4 and bg.s > 0.4):
				is_bg[n] = 1
				img.set_pixel(n % w, n / w, MAGENTA)
				front.append(n)
	var cw := w / cols
	var ch := h / rows
	if mirror and rows >= 4:
		for c in cols:
			var cell := img.get_region(Rect2i(c * cw, 2 * ch, cw, ch))
			cell.flip_x()
			img.blit_rect(cell, Rect2i(0, 0, cw, ch), Vector2i(c * cw, 3 * ch))
	# Copiar quadro: "linha,coluna=linha,coluna" (+ "e" no fim = espelhado),
	# ex.: 0,3=0,1e põe no quadro 0,3 o 0,1 espelhado.
	for extra in args.slice(5):
		if extra == "sombra":
			continue
		var parts: PackedStringArray = extra.trim_suffix("e").split("=")
		var dst := parts[0].split(",")
		var src := parts[1].split(",")
		var cell := img.get_region(Rect2i(int(src[1]) * cw, int(src[0]) * ch, cw, ch))
		if extra.ends_with("e"):
			cell.flip_x()
		img.blit_rect(cell, Rect2i(0, 0, cw, ch), Vector2i(int(dst[1]) * cw, int(dst[0]) * ch))
		print("Quadro ", parts[0], " <- ", parts[1], " (espelhado)" if extra.ends_with("e") else "")
	img.save_png(_abs(args[1]))
	print("Salvo: ", args[1])
	quit(0)


## Cor do fundo: mediana dos pixels da borda (sem o canto do selo).
func _border_color(img: Image) -> Color:
	var w := img.get_width()
	var h := img.get_height()
	var rs: Array[float] = []
	var gs: Array[float] = []
	var bs: Array[float] = []
	for i in range(0, w, 3):
		for y: int in [2, h - 3]:
			if y < h * 0.1 and i > w * 0.75:
				continue
			var c := img.get_pixel(i, y)
			rs.append(c.r)
			gs.append(c.g)
			bs.append(c.b)
	for i in range(0, h, 3):
		for x: int in [2, w - 3]:
			if i < h * 0.1 and x > w * 0.75:
				continue
			var c := img.get_pixel(x, i)
			rs.append(c.r)
			gs.append(c.g)
			bs.append(c.b)
	rs.sort()
	gs.sort()
	bs.sort()
	var m := rs.size() / 2
	return Color(rs[m], gs[m], bs[m])


## Selo "Made with AI": pílula clara com texto escuro no canto de cima à
## direita. Acha a caixa da parte clara e pinta de fundo o claro e o texto.
func _remove_badge(img: Image, bg: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var x0 := w
	var y0 := h
	var x1 := -1
	var y1 := -1
	for y in int(h * 0.1):
		for x in range(int(w * 0.7), w):
			var c := img.get_pixel(x, y)
			if minf(c.r, minf(c.g, c.b)) > 0.85 and maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) < 0.12:
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
	if x1 < 0 or (x1 - x0) < 20:
		return
	# Pinta a caixa inteira: o que estava embaixo do selo já foi coberto por
	# ele (se cobriu um quadro, conserte com a opção "copiar quadro").
	for y in range(maxi(y0 - 6, 0), mini(y1 + 7, h)):
		for x in range(maxi(x0 - 6, 0), mini(x1 + 7, w)):
			img.set_pixel(x, y, bg)


func _dist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() * 255.0


func _abs(p: String) -> String:
	if p.is_absolute_path():
		return p
	return ProjectSettings.globalize_path("res://" + p)
