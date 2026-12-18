extends SceneTree
## Ferramenta: transforma uma sprite sheet gerada por IA (fundo de cor sólida,
## grade de quadros grandes, JPEG com artefatos) num sprite pequeno e nítido
## pronto para o jogo.
##
## Uso (na pasta do projeto):
##   godot --headless -s res://tools/process_sprite.gd -- <entrada> <saida.png> [linhas] [colunas] [altura] [escala]
## Exemplos:
##   Caminhada (define o tamanho do personagem, 28 px de altura):
##     ... -- Personagem/inicial.jpeg assets/characters/explorador.png 4 4 28
##   Outras animações do MESMO personagem (mineração, ataque...): passe a
##   "escala" que a caminhada imprimiu, para ele ter exatamente o mesmo tamanho
##   (a altura é ignorada quando há escala):
##   Altura NEGATIVA = largura desejada (para construções: a largura do
##   losango ocupado, ex.: -96 para 3x3 tiles, -64 para 2x2).
##     ... -- Personagem/inicialminerando.jpeg assets/characters/explorador_minerando.png 4 4 0 7.43
##
## Âncora: o JSON guarda onde ficam os PÉS do personagem no quadro (centro da
## célula original na horizontal, ponto mais baixo na vertical). Assim, mesmo
## com a picareta saindo para o lado, o boneco não "pula" ao trocar de animação.
##
## O que faz:
##  1. Remove o fundo magenta (#FF00FF), inclusive o "halo" roxo do JPEG.
##  2. Acha a área ocupada pelo personagem somando TODOS os quadros, e usa o
##     mesmo recorte em todos (assim os pés ficam alinhados e não "tremem").
##  3. Reduz cada quadro para a altura pedida escolhendo, em cada bloco, a cor
##     MAIS COMUM (e não a média): o resultado continua com cara de pixel art.
##  4. Salva <saida.png> (grade com os quadros) e <saida.json> (tamanhos).

const MAGENTA_LIMIT := 60 ## quão "magenta" um pixel precisa ser para virar fundo
const FRINGE_LIMIT := 25 ## pixel final ainda "arroxeado" vira cor de contorno
const OUTLINE_COLOR := Color8(62, 36, 30) ## contorno marrom-escuro do personagem
const EDGE := 3 ## px da imagem original: até onde o "halo" do magenta entra no desenho

## 1 = pixel do desenho encostado no fundo (onde o roxo é resto de magenta).
var _edge := PackedByteArray()


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		printerr("Uso: -- <entrada> <saida.png> [linhas=4] [colunas=4] [altura=34]")
		quit(1)
		return
	var in_path := _abs(args[0])
	var out_path := _abs(args[1])
	var rows := int(args[2]) if args.size() > 2 else 4
	var cols := int(args[3]) if args.size() > 3 else 4
	var target_h := int(args[4]) if args.size() > 4 else 34
	var fixed_scale := float(args[5]) if args.size() > 5 else 0.0
	# Detalhe: a imagem sai com K pixels por pixel do mundo (o jogo desenha
	# no mesmo tamanho, só que mais nítido). 1 = pixel art clássica.
	var detail := maxi(1, int(args[6])) if args.size() > 6 else 1

	var img := Image.load_from_file(in_path)
	if img == null or img.is_empty():
		printerr("Não consegui abrir ", in_path)
		quit(1)
		return
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var cw := w / cols
	var ch := h / rows

	# 1) Máscara: 1 = personagem, 0 = fundo.
	var mask := PackedByteArray()
	mask.resize(w * h)
	for i in w * h:
		var r := data[i * 4]
		var g := data[i * 4 + 1]
		var b := data[i * 4 + 2]
		mask[i] = 0 if _is_background(r, g, b) else 1
	# Borda: pixels do desenho a até EDGE px do fundo. Só ali um tom arroxeado
	# é resto do magenta; no meio do desenho é roxo de verdade (capa, túnica).
	_edge = _near_background(mask, w, h, EDGE)

	# 2) Recorte comum: união das caixas de todos os quadros (coordenadas do quadro).
	var ux0 := cw
	var uy0 := ch
	var ux1 := 0
	var uy1 := 0
	for row in rows:
		for col in cols:
			for y in ch:
				for x in cw:
					if mask[(row * ch + y) * w + col * cw + x] == 1:
						ux0 = mini(ux0, x)
						uy0 = mini(uy0, y)
						ux1 = maxi(ux1, x)
						uy1 = maxi(uy1, y)
	var union_w := ux1 - ux0 + 1
	var union_h := uy1 - uy0 + 1
	var s := float(union_h) / target_h if target_h > 0 else float(union_w) / -target_h # pixels originais por pixel final
	if fixed_scale > 0.0:
		s = fixed_scale
	var fw := ceili(union_w / s)
	var fh := ceili(union_h / s)
	# Pés do personagem dentro do quadro final: centro horizontal da célula
	# original (a IA centraliza o boneco) e a linha mais baixa ocupada.
	var anchor_x := (cw / 2.0 - ux0) / s
	var anchor_y := float(fh)
	print("Quadro original %dx%d, personagem ocupa %dx%d -> quadro final %dx%d (escala 1/%.2f)" % [cw, ch, union_w, union_h, fw, fh, s])

	# 3) Redução. Detalhe 1: "cor mais comum" em cada bloco (pixel art nítida).
	#    Detalhe > 1: média do bloco (imagem lisa, bordas suaves), K vezes maior.
	if detail > 1:
		s /= detail
		fw = ceili(union_w / s)
		fh = ceili(union_h / s)
		anchor_x *= detail
		anchor_y = float(fh)
		print("Detalhe %dx: imagem final %dx%d por quadro" % [detail, fw, fh])
	var out := Image.create_empty(fw * cols, fh * rows, false, Image.FORMAT_RGBA8)
	for row in rows:
		for col in cols:
			var ox := col * cw + ux0
			var oy := row * ch + uy0
			for ty in fh:
				for tx in fw:
					var c: Color
					if detail > 1:
						c = _block_average(data, mask, w, h, ox + tx * s, oy + ty * s, s)
					else:
						c = _block_color(data, mask, w, ox + tx * s, oy + ty * s, s)
					out.set_pixel(col * fw + tx, row * fh + ty, c)

	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	out.save_png(out_path)
	var meta := {
		"frame_w": fw, "frame_h": fh, "cols": cols, "rows": rows,
		"scale": snappedf(s, 0.001), "anchor_x": snappedf(anchor_x, 0.1), "anchor_y": anchor_y,
		"detail": detail,
		"rows_order": ["baixo", "cima", "esquerda", "direita"],
		"origem": args[0],
	}
	var f := FileAccess.open(out_path.get_basename() + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, "  "))
	f.close()
	print("Salvo: ", out_path)
	quit(0)


## Cor de um bloco s x s: transparente se menos da metade for personagem;
## senão, a cor mais frequente (agrupando cores parecidas).
func _block_color(data: PackedByteArray, mask: PackedByteArray, w: int, fx: float, fy: float, s: float) -> Color:
	var x0 := int(fx)
	var y0 := int(fy)
	var x1 := maxi(int(fx + s), x0 + 1)
	var y1 := maxi(int(fy + s), y0 + 1)
	var total := 0
	var solid := 0
	var bins := {} # cor agrupada -> [contagem, soma r, soma g, soma b]
	# Ignora a borda do bloco (artefatos de JPEG ficam nas transições).
	var m := int(s * 0.15)
	for y in range(y0 + m, y1 - m):
		for x in range(x0 + m, x1 - m):
			total += 1
			var i := y * w + x
			if mask[i] == 0:
				continue
			solid += 1
			var r := data[i * 4]
			var g := data[i * 4 + 1]
			var b := data[i * 4 + 2]
			var key := (r >> 5) << 6 | (g >> 5) << 3 | (b >> 5)
			if not bins.has(key):
				bins[key] = [0, 0, 0, 0]
			var e: Array = bins[key]
			e[0] += 1
			e[1] += r
			e[2] += g
			e[3] += b
	if total == 0 or solid * 2 < total:
		return Color(0, 0, 0, 0)
	var best: Array = []
	for k in bins:
		if best.is_empty() or bins[k][0] > best[0]:
			best = bins[k]
	var r: int = best[1] / best[0]
	var g: int = best[2] / best[0]
	var b: int = best[3] / best[0]
	# Restinho do fundo magenta misturado na borda: vira contorno.
	# (Só quando vermelho ≈ azul, como o magenta: o violeta do cristal
	# tem bem mais azul que vermelho e não é confundido.)
	if _is_fringe(r, g, b) and _edge[(y0 + (y1 - y0) / 2) * w + x0 + (x1 - x0) / 2] == 1:
		return OUTLINE_COLOR
	return Color8(r, g, b, 255)


func _abs(p: String) -> String:
	if p.begins_with("res://") or p.begins_with("user://"):
		return ProjectSettings.globalize_path(p)
	if p.is_absolute_path():
		return p
	return ProjectSettings.globalize_path("res://" + p)


## Fundo = magenta "de verdade" (com ruído de JPEG): vermelho e azul altos e
## parecidos, verde baixo. Cores roxas/violetas de verdade (cristal) passam.
func _is_background(r: int, g: int, b: int) -> bool:
	return r > 170 and b > 170 and g < 80 and absi(r - b) < 50 and mini(r, b) - g > MAGENTA_LIMIT


## Tom "magenta sujo" (vermelho ≈ azul, verde baixo).
func _is_fringe(r: int, g: int, b: int) -> bool:
	return mini(r, b) - g > FRINGE_LIMIT and absi(r - b) < 35 and g < 90


## Marca os pixels do desenho a até "radius" px de algum pixel de fundo
## (dilatação do fundo em duas passadas: horizontal e vertical).
static func _near_background(mask: PackedByteArray, w: int, h: int, radius: int) -> PackedByteArray:
	var horiz := PackedByteArray()
	horiz.resize(w * h)
	for y in h:
		var last_bg := -100000
		var row := y * w
		# esquerda -> direita, depois direita -> esquerda
		for x in w:
			if mask[row + x] == 0:
				last_bg = x
			if x - last_bg <= radius:
				horiz[row + x] = 1
		last_bg = 100000
		for x in range(w - 1, -1, -1):
			if mask[row + x] == 0:
				last_bg = x
			if last_bg - x <= radius:
				horiz[row + x] = 1
	var out := PackedByteArray()
	out.resize(w * h)
	for x in w:
		var last := -100000
		for y in h:
			if mask[y * w + x] == 0:
				last = y
			if y - last <= radius:
				out[y * w + x] = 1
		last = 100000
		for y in range(h - 1, -1, -1):
			if mask[y * w + x] == 0:
				last = y
			if last - y <= radius:
				out[y * w + x] = 1
	# Pixels perto do fundo na horizontal também contam.
	for i in w * h:
		if horiz[i] == 1:
			out[i] = 1
	return out


## Média do bloco (para "detalhe" > 1): a cor é a média só dos pixels do
## desenho; a transparência é a fração do bloco coberta por ele (borda suave).
## Restos arroxeados do fundo viram a cor de contorno antes da média.
func _block_average(data: PackedByteArray, mask: PackedByteArray, w: int, h: int, fx: float, fy: float, s: float) -> Color:
	var x0 := int(fx)
	var y0 := int(fy)
	var x1 := mini(maxi(int(fx + s), x0 + 1), w)
	var y1 := mini(maxi(int(fy + s), y0 + 1), h)
	var total := 0
	var solid := 0
	var sr := 0.0
	var sg := 0.0
	var sb := 0.0
	for y in range(y0, y1):
		for x in range(x0, x1):
			total += 1
			var i := y * w + x
			if mask[i] == 0:
				continue
			solid += 1
			var r := data[i * 4]
			var g := data[i * 4 + 1]
			var b := data[i * 4 + 2]
			if _edge[i] == 1 and _is_fringe(r, g, b):
				r = int(OUTLINE_COLOR.r8)
				g = int(OUTLINE_COLOR.g8)
				b = int(OUTLINE_COLOR.b8)
			sr += r
			sg += g
			sb += b
	if solid == 0:
		return Color(0, 0, 0, 0)
	return Color8(int(sr / solid), int(sg / solid), int(sb / solid), int(255.0 * solid / total))
