extends SceneTree
## Gera por código as sprites dos bichos que ainda não têm arte (e de
## construções, como a pedra de teleporte: funções _p_<nome>).
##
## Cada bicho é "esculpido" com elipsoides 3D (corpo, pernas, cabeça...) e
## fotografado de cima, no ângulo do jogo, nas 4 direções. A pintura imita a
## pixel art das outras sprites: luz em faixas, textura de pelo/pedra, linha
## escura entre as partes e contorno em volta.
##
## Saída igual à de tools/process_sprite.gd: assets/creatures/<nome>.png + .json
## (grade 4x4; linhas baixo, cima, esquerda, direita; colunas parado + 3 passos).
##
## Uso:
##   godot --headless --path . -s res://tools/gerar_bichos.gd            (todos)
##   godot --headless --path . -s res://tools/gerar_bichos.gd -- urso    (só alguns)

## Todos os bichos já têm arte de IA (Personagem/*.jpg): a lista fica vazia
## para não sobrescrever. Ainda dá para gerar um pelo nome (-- urso).
const ALL := []
const K := 3.0 ## pixels da imagem por pixel do mundo ("detail" das sprites)
const PITCH := 0.56 ## inclinação da câmera (rad): vê um pouco de cima
const CANVAS := 260
const ORIGIN := Vector2(130.0, 190.0) ## onde fica o pé (0,0,0) na imagem
const OUT_DIR := "res://assets/creatures/"
## Ângulo do bicho para cada linha: baixo (de frente), cima (de costas),
## esquerda, direita. O bicho olha para +z.
const VIEWS := [0.0, PI, -PI / 2.0, PI / 2.0]
## Construções (funções _p_<nome>) e quantos tiles ocupam de lado.
const BUILDING_SIZE := {"teleporte": 2}
const TILE_H := 16.0 ## altura do losango do tile (igual Defs.TILE_H)


class Prim:
	var c: Vector3 ## centro
	var r: Vector3 ## raios
	var b := Basis() ## rotação própria
	var col: Color
	var emit := 0.0 ## 1 = brilha (cor chapada, sem sombra)
	var tex := 0.0 ## ruído (pelo, pedra)
	var shine := 0.0 ## brilho de metal/gelo
	var alpha := 1.0
	var part := 0 ## partes diferentes ganham linha escura entre si


var _prims: Array = []
var _part := 0
var _xf := Transform3D() ## transformação aplicada às formas novas
var _st := {} ## opções padrão do bicho atual
var _light := Vector3(-0.5, 0.75, 0.55).normalized()
var _half := (Vector3(-0.5, 0.75, 0.55).normalized() + Vector3(0, 0, 1)).normalized()
var _tone_cache := {}


func _init() -> void:
	var names: Array = ALL
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		names = args
	for n in names:
		if has_method("_p_" + n):
			_make_building(n)
			continue
		if not has_method("_b_" + n):
			push_error("Bicho desconhecido: " + n)
			continue
		_make(n)
	quit()


## Construção: 1 linha com 4 quadros de animação, vista em 45° como o mapa
## (câmera a 30° => losango 2:1). Vai para assets/buildings/<nome>.
## O pé da imagem (borda de baixo) fica na ponta de baixo do losango ocupado.
func _make_building(nome: String) -> void:
	var size: int = BUILDING_SIZE[nome]
	var frames: Array[Image] = []
	for f in 4:
		_prims.clear()
		_part = 0
		_xf = Transform3D()
		_st = {}
		call("_p_" + nome, f)
		frames.append(_render(PI / 4.0, PI / 6.0))
	var rect := Rect2i()
	var first := true
	for img in frames:
		var u := img.get_used_rect()
		if u.size == Vector2i.ZERO:
			continue
		rect = u if first else rect.merge(u)
		first = false
	# A borda de baixo da imagem = ponta de baixo do losango.
	var bottom := int(ORIGIN.y + size * TILE_H * 0.5 * K)
	rect = rect.merge(Rect2i(int(ORIGIN.x), bottom - 1, 1, 1))
	rect.size.y = bottom - rect.position.y
	var fw := rect.size.x
	var fh := rect.size.y
	var sheet := Image.create(fw * 4, fh, false, Image.FORMAT_RGBA8)
	for i in 4:
		sheet.blit_rect(frames[i], rect, Vector2i(i * fw, 0))
	var base := ProjectSettings.globalize_path("res://assets/buildings/" + nome)
	sheet.save_png(base + ".png")
	var meta := {
		"frame_w": fw, "frame_h": fh, "cols": 4, "rows": 1,
		"anchor_x": ORIGIN.x - rect.position.x, "anchor_y": fh,
		"detail": int(K), "scale": 1.0,
		"origem": "gerado por tools/gerar_bichos.gd",
	}
	var f := FileAccess.open(base + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, "  ", true))
	print("ok: %s (%dx%d)" % [nome, fw, fh])


# ===========================================================================
#  Montagem da folha
# ===========================================================================

func _make(nome: String) -> void:
	var frames: Array[Image] = []
	for row in 4:
		for col in 4:
			_prims.clear()
			_part = 0
			_xf = Transform3D()
			_st = {}
			call("_b_" + nome, col)
			frames.append(_render(VIEWS[row]))
	var rect := Rect2i()
	var first := true
	for img in frames:
		var u := img.get_used_rect()
		if u.size == Vector2i.ZERO:
			continue
		rect = u if first else rect.merge(u)
		first = false
	rect = rect.grow(1).intersection(Rect2i(0, 0, CANVAS, CANVAS))
	var fw := rect.size.x
	var fh := rect.size.y
	var sheet := Image.create(fw * 4, fh * 4, false, Image.FORMAT_RGBA8)
	for i in 16:
		sheet.blit_rect(frames[i], rect, Vector2i((i % 4) * fw, (i / 4) * fh))
	var base := ProjectSettings.globalize_path(OUT_DIR + nome)
	sheet.save_png(base + ".png")
	var meta := {
		"frame_w": fw, "frame_h": fh, "cols": 4, "rows": 4,
		"anchor_x": ORIGIN.x - rect.position.x, "anchor_y": ORIGIN.y - rect.position.y,
		"detail": int(K), "scale": 1.0,
		"rows_order": ["baixo", "cima", "esquerda", "direita"],
		"origem": "gerado por tools/gerar_bichos.gd",
	}
	var f := FileAccess.open(base + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, "  ", true))
	print("ok: %s (%dx%d)" % [nome, fw, fh])


## Desenha o bicho atual visto com o ângulo dado.
func _render(angle: float, pitch := PITCH) -> Image:
	var R := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.UP, angle)
	var n := CANVAS * CANVAS
	var zb := PackedFloat32Array()
	zb.resize(n)
	zb.fill(-1e9)
	var idb := PackedInt32Array()
	idb.resize(n)
	idb.fill(-1)
	var nb := PackedVector3Array()
	nb.resize(n)
	var hb := PackedVector3Array()
	hb.resize(n)
	var down := Vector3(0, 0, -1)
	for i in _prims.size():
		var p: Prim = _prims[i]
		var M := R * p.b
		var inv := M.transposed()
		var cc := R * p.c
		var rm := maxf(p.r.x, maxf(p.r.y, p.r.z))
		var ir := Vector3(1.0 / p.r.x, 1.0 / p.r.y, 1.0 / p.r.z)
		var dl := (inv * down) * ir
		var qa := dl.dot(dl)
		var x0 := clampi(int(floor(ORIGIN.x + (cc.x - rm) * K)), 0, CANVAS - 1)
		var x1 := clampi(int(ceil(ORIGIN.x + (cc.x + rm) * K)), 0, CANVAS - 1)
		var y0 := clampi(int(floor(ORIGIN.y - (cc.y + rm) * K)), 0, CANVAS - 1)
		var y1 := clampi(int(ceil(ORIGIN.y - (cc.y - rm) * K)), 0, CANVAS - 1)
		for py in range(y0, y1 + 1):
			var wy := -(py + 0.5 - ORIGIN.y) / K
			for px in range(x0, x1 + 1):
				var wx := (px + 0.5 - ORIGIN.x) / K
				var ol := (inv * Vector3(wx - cc.x, wy - cc.y, 100.0 - cc.z)) * ir
				var qb := 2.0 * ol.dot(dl)
				var qc := ol.dot(ol) - 1.0
				var disc := qb * qb - 4.0 * qa * qc
				if disc < 0.0:
					continue
				var t := (-qb - sqrt(disc)) / (2.0 * qa)
				var z := 100.0 - t
				var k := py * CANVAS + px
				if z <= zb[k]:
					continue
				zb[k] = z
				idb[k] = i
				var hl := ol + dl * t
				nb[k] = (M * (hl * ir)).normalized()
				hb[k] = p.c + p.b * (hl * p.r)
	# Pintura: luz em faixas + textura.
	var cols := PackedColorArray()
	cols.resize(n)
	for k in n:
		var id := idb[k]
		if id < 0:
			continue
		var p: Prim = _prims[id]
		var nrm := nb[k]
		var v := nrm.dot(_light)
		var tone := 0 if v < -0.2 else (1 if v < 0.22 else (2 if v < 0.68 else 3))
		if p.tex > 0.0:
			var h := _noise(hb[k])
			if h < p.tex * 0.3:
				tone -= 1
			elif h > 1.0 - p.tex * 0.18:
				tone += 1
		tone = clampi(tone, 0, 3)
		if p.shine > 0.0 and nrm.dot(_half) > 1.0 - 0.07 * p.shine:
			tone = 4
		var c: Color = _tones(p.col)[tone]
		if p.emit > 0.0:
			c = c.lerp(p.col.lightened(0.08), p.emit)
		c.a = p.alpha
		cols[k] = c
	# Linha escura atrás das partes que ficam na frente de outra.
	var out := cols.duplicate()
	for y in range(1, CANVAS - 1):
		for x in range(1, CANVAS - 1):
			var k := y * CANVAS + x
			var id := idb[k]
			if id < 0:
				continue
			var part: int = (_prims[id] as Prim).part
			for nk in [k - 1, k + 1, k - CANVAS, k + CANVAS]:
				var nid := idb[nk]
				if nid >= 0 and (_prims[nid] as Prim).part != part and zb[nk] > zb[k] + 0.7:
					out[k] = cols[k].darkened(0.42)
					break
	# Contorno de fora.
	var img := Image.create(CANVAS, CANVAS, false, Image.FORMAT_RGBA8)
	for y in range(1, CANVAS - 1):
		for x in range(1, CANVAS - 1):
			var k := y * CANVAS + x
			if idb[k] >= 0:
				img.set_pixel(x, y, out[k])
				continue
			var best := -1
			var bz := -1e9
			for nk in [k - 1, k + 1, k - CANVAS, k + CANVAS]:
				if idb[nk] >= 0 and zb[nk] > bz:
					bz = zb[nk]
					best = idb[nk]
			if best >= 0:
				var p: Prim = _prims[best]
				var oc := p.col.darkened(0.86)
				oc.a = p.alpha
				img.set_pixel(x, y, oc)
	return img


func _tones(c: Color) -> Array:
	if not _tone_cache.has(c):
		var shadow := c.darkened(0.58).lerp(Color("281838"), 0.2)
		_tone_cache[c] = [shadow, c.darkened(0.3), c, c.lightened(0.22), c.lightened(0.55)]
	return _tone_cache[c]


func _noise(p: Vector3) -> float:
	var q := Vector3i(floori(p.x * 1.6), floori(p.y * 1.6), floori(p.z * 1.6))
	return float(hash(q) & 0xffff) / 65535.0


# ===========================================================================
#  Formas
# ===========================================================================

## Elipsoide. Opções: basis, emit, tex, shine, alpha, same (mesma parte da anterior).
func E(c: Vector3, r: Vector3, col: Color, o := {}) -> void:
	var opt: Dictionary = _st.duplicate()
	opt.merge(o, true)
	var p := Prim.new()
	var sc := _xf.basis.get_scale().x
	var b: Basis = opt.get("basis", Basis())
	p.c = _xf * c
	p.b = _xf.basis.orthonormalized() * b
	p.r = r * sc
	p.col = col
	p.emit = opt.get("emit", 0.0)
	p.tex = opt.get("tex", 0.0)
	p.shine = opt.get("shine", 0.0)
	p.alpha = opt.get("alpha", 1.0)
	if not opt.get("same", false):
		_part += 1
	p.part = _part
	_prims.append(p)


## Membro: elipsoide comprido de a até b.
func L(a: Vector3, b: Vector3, rad: float, col: Color, o := {}) -> void:
	var d := b - a
	var ln := d.length()
	var y := d / ln if ln > 0.001 else Vector3.UP
	var ref := Vector3(0, 0, 1) if absf(y.z) < 0.9 else Vector3(1, 0, 0)
	var x := ref.cross(y).normalized()
	var z := x.cross(y)
	var o2: Dictionary = o.duplicate()
	o2["basis"] = Basis(x, y, z)
	E((a + b) * 0.5, Vector3(rad, ln * 0.5 + rad * 0.4, rad), col, o2)


## Cadeia de membros passando pelos pontos (raios afinando), tudo uma parte só.
func chain(pts: Array, radii: Array, col: Color, o := {}) -> void:
	for i in pts.size() - 1:
		var o2: Dictionary = o.duplicate()
		if i > 0:
			o2["same"] = true
		L(pts[i], pts[i + 1], (radii[i] + radii[i + 1]) * 0.5, col, o2)


func same(o := {}) -> Dictionary:
	var o2: Dictionary = o.duplicate()
	o2["same"] = true
	return o2


## Ponto na superfície do elipsoide (c, r) na direção d.
func surf(c: Vector3, r: Vector3, d: Vector3) -> Vector3:
	var n := d.normalized()
	return c + Vector3(r.x * n.x, r.y * n.y, r.z * n.z)


## Gira em volta de um ponto (para mandíbulas, inclinações).
func pivot(b: Basis, at: Vector3) -> Transform3D:
	return Transform3D(b, at - b * at)


## Passo da caminhada: x = perna (-1..1), y = sobe o corpo.
func walk(f: int) -> Vector2:
	return [Vector2(0, 0), Vector2(1, 0.2), Vector2(0, 0.7), Vector2(-1, 0.2)][f]


func eyes(c: Vector3, r: Vector3, spread: float, up: float, size: Vector3, col: Color) -> void:
	for sx: float in [-1.0, 1.0]:
		E(surf(c, r, Vector3(sx * spread, up, 0.85)), size, col, {"emit": 1.0, "tex": 0.0, "shine": 0.0})


## Quatro patas (pares diagonais andam juntos).
func legs4(hip_y: float, lx: float, lz: float, r: float, col: Color, s: float, swing: float, paw: Color) -> void:
	for leg in [[-1.0, 1.0, 1.0], [1.0, -1.0, 1.0], [1.0, 1.0, -1.0], [-1.0, -1.0, -1.0]]:
		var ph: float = s * leg[2]
		var hip := Vector3(leg[0] * lx, hip_y, leg[1] * lz)
		var knee := Vector3(leg[0] * lx * 1.04, hip_y * 0.5 + maxf(ph, 0.0) * 0.8, leg[1] * lz + ph * swing * 0.55 + 0.4)
		var foot := Vector3(leg[0] * lx * 1.06, r * 0.55 + maxf(ph, 0.0) * 1.0, leg[1] * lz + ph * swing)
		L(hip, knee, r * 1.15, col)
		L(knee, foot, r * 0.85, col, same())
		E(foot + Vector3(0, 0, r * 0.3), Vector3(r, r * 0.6, r * 1.2), paw, same())


# ===========================================================================
#  Bichos (olham para +z; pé no chão em y = 0; medidas em pixels do mundo)
# ===========================================================================

func _wolf(f: int, col: Color, eye: Color, scale: float) -> float:
	var w := walk(f)
	_xf = Transform3D(Basis().scaled(Vector3.ONE * scale), Vector3.ZERO)
	var by := 8.5 + w.y
	E(Vector3(0, by, -0.5), Vector3(3.6, 3.6, 6.8), col)
	E(Vector3(0, by + 0.6, 3.6), Vector3(4.0, 4.3, 3.8), col, same())
	legs4(by - 1.0, 2.3, 4.3, 1.25, col.darkened(0.06), w.x, 2.2, col.darkened(0.25))
	E(Vector3(0, by + 2.5, 5.8), Vector3(2.6, 3.0, 2.6), col, same())
	var hc := Vector3(0, by + 4.4, 7.2)
	var hr := Vector3(3.0, 2.8, 3.0)
	E(hc, hr, col)
	E(hc + Vector3(0, -0.9, 2.8), Vector3(1.6, 1.4, 2.4), col.lightened(0.08), same())
	E(hc + Vector3(0, -0.4, 5.1), Vector3(0.75, 0.6, 0.5), Color("1a1416"), {"emit": 1.0})
	for sx: float in [-1.0, 1.0]:
		L(hc + Vector3(sx * 1.7, 1.8, -0.6), hc + Vector3(sx * 2.2, 4.6, -1.1), 0.85, col)
	eyes(hc, hr, 0.55, 0.3, Vector3(0.6, 0.5, 0.4), eye)
	L(Vector3(0, by + 1.0, -6.5), Vector3(w.x * 0.4, by - 2.5, -11.0), 1.6, col)
	return by


func _b_lobo_neve(f: int) -> void:
	_st = {"tex": 0.5}
	var col := Color("dfe6ee")
	var by := _wolf(f, col, Color("6fd0ff"), 1.0)
	E(Vector3(0, by + 2.2, -0.8), Vector3(2.9, 1.8, 5.8), Color("a8b2c4"), same())


func _b_lobo_gelo(f: int) -> void:
	_st = {"tex": 0.45}
	var by := _wolf(f, Color("bcd2e6"), Color("8ff0ff"), 1.1)
	var ice := {"shine": 1.0, "emit": 0.25, "tex": 0.0}
	var z := 4.0
	for i in 4:
		L(Vector3(0, by + 2.8, z), Vector3(0, by + 6.6 - i * 0.6, z - 1.8), 0.95 - i * 0.1, Color("8fdcff"), ice)
		z -= 2.6
	for sx: float in [-1.0, 1.0]:
		L(Vector3(sx * 2.8, by + 2.2, 3.0), Vector3(sx * 4.2, by + 4.8, 2.0), 0.7, Color("8fdcff"), ice)


func _b_cao_infernal(f: int) -> void:
	_st = {"tex": 0.6}
	var by := _wolf(f, Color("4a2420"), Color("ffb030"), 1.2)
	var fire := {"emit": 0.9, "tex": 0.0}
	var flick: float = [0.0, 0.6, -0.4, 0.3][f]
	var z := 6.0
	for i in 5:
		var tip := Vector3(flick * (1 if i % 2 else -1), by + 7.0 - i * 0.5 + (i % 2) * 1.0, z - 2.6)
		L(Vector3(0, by + 3.0, z), tip, 1.25 - i * 0.12, Color("ff6a1c"), fire)
		L(Vector3(0, by + 3.4, z - 0.3), Vector3(0, by + 3.4, z - 0.3).lerp(tip, 0.6), 0.6, Color("ffd04a"), fire)
		z -= 2.4
	L(Vector3(0, by - 2.0, -10.6), Vector3(flick, by + 1.0, -13.0), 1.2, Color("ff6a1c"), fire)


func _b_urso(f: int) -> void:
	_st = {"tex": 0.6}
	var w := walk(f)
	var col := Color("6a4a32")
	var by := 10.0 + w.y
	E(Vector3(0, by, -0.5), Vector3(5.0, 5.0, 7.5), col)
	E(Vector3(0, by + 3.0, 3.0), Vector3(4.4, 3.6, 4.0), col, same())
	legs4(by - 1.5, 3.2, 4.6, 2.0, col.darkened(0.06), w.x, 2.0, col.darkened(0.35))
	var hc := Vector3(0, by + 2.6, 8.2)
	var hr := Vector3(3.6, 3.3, 3.3)
	E(hc, hr, col)
	E(hc + Vector3(0, -1.0, 2.8), Vector3(2.0, 1.6, 2.0), Color("a07a52"), same())
	E(hc + Vector3(0, -0.5, 4.7), Vector3(0.9, 0.7, 0.6), Color("1a1210"), {"emit": 1.0})
	for sx: float in [-1.0, 1.0]:
		E(hc + Vector3(sx * 2.5, 2.6, -0.6), Vector3(1.2, 1.2, 0.8), col)
	eyes(hc, hr, 0.5, 0.3, Vector3(0.5, 0.5, 0.4), Color("140c0a"))
	E(Vector3(0, by + 1.0, -7.8), Vector3(1.2, 1.2, 1.0), col)


func _b_cervo(f: int) -> void:
	_st = {"tex": 0.35}
	var w := walk(f)
	var col := Color("a8784a")
	var ant := Color("e8dcc0")
	var by := 10.5 + w.y
	E(Vector3(0, by, 0), Vector3(3.2, 3.4, 6.2), col)
	E(Vector3(0, by - 1.6, 0), Vector3(2.6, 1.8, 4.8), Color("e8d8b8"), same())
	legs4(by - 1.0, 1.9, 4.0, 0.85, col, w.x, 2.4, Color("3a2a1a"))
	L(Vector3(0, by + 1.5, 4.5), Vector3(0, by + 5.4, 6.6), 1.6, col, same())
	var hc := Vector3(0, by + 6.4, 7.4)
	var hr := Vector3(1.9, 1.9, 2.4)
	E(hc, hr, col)
	E(hc + Vector3(0, -0.6, 2.2), Vector3(1.2, 1.1, 1.6), col.lightened(0.1), same())
	E(hc + Vector3(0, -0.3, 3.8), Vector3(0.55, 0.45, 0.4), Color("1a1210"), {"emit": 1.0})
	for sx: float in [-1.0, 1.0]:
		L(hc + Vector3(sx * 1.3, 1.2, -0.5), hc + Vector3(sx * 3.6, 2.0, -0.9), 0.65, col)
		var base := hc + Vector3(sx * 0.8, 1.6, -0.3)
		var a1 := base + Vector3(sx * 1.2, 3.0, -0.6)
		var a2 := a1 + Vector3(sx * 1.4, 2.4, -0.5)
		var ao := {"tex": 0.0}
		L(base, a1, 0.42, ant, ao)
		L(a1, a2, 0.36, ant, same(ao))
		L(a1, a1 + Vector3(-sx * 0.2, 2.0, 1.3), 0.3, ant, same(ao))
		L(a1.lerp(a2, 0.6), a1.lerp(a2, 0.6) + Vector3(sx * 1.2, 1.2, 0.9), 0.28, ant, same(ao))
	eyes(hc, hr, 0.55, 0.3, Vector3(0.45, 0.45, 0.35), Color("140c0a"))
	E(Vector3(0, by + 1.4, -6.2), Vector3(1.0, 1.3, 0.8), Color("f4efe4"))


func _b_escorpiao(f: int) -> void:
	_st = {"tex": 0.3, "shine": 0.4}
	var w := walk(f)
	var s := w.x
	var col := Color("b8863a")
	var dark := Color("6a4520")
	var by := 3.6 + w.y * 0.4
	E(Vector3(0, by, 2.0), Vector3(3.6, 2.0, 3.6), col)
	E(Vector3(0, by - 0.2, -2.6), Vector3(3.2, 1.8, 3.2), col.darkened(0.1))
	var tail := [Vector3(0, by + 0.6, -5.4), Vector3(0, by + 3.2, -7.6), Vector3(0, by + 6.6, -7.8),
		Vector3(0, by + 9.0, -6.0), Vector3(0, by + 9.6, -3.4)]
	for i in tail.size():
		var r := 1.55 - i * 0.1
		E(tail[i] + Vector3(s * 0.25 * i, 0, 0), Vector3(r, r, r), col)
	var tip: Vector3 = tail[4] + Vector3(s, 0, 0)
	E(tip + Vector3(0, -0.3, 1.3), Vector3(1.0, 1.0, 1.3), col.lightened(0.1))
	L(tip + Vector3(0, -0.4, 2.2), tip + Vector3(0, -2.6, 3.0), 0.45, dark)
	for sx: float in [-1.0, 1.0]:
		var sh := Vector3(sx * 2.6, by, 4.6)
		var el := Vector3(sx * 4.6, by + 0.8, 6.6 + s * sx * 0.5)
		var cl := Vector3(sx * 4.8, by + 1.2, 9.2 + s * sx * 0.5)
		L(sh, el, 0.8, col)
		L(el, cl, 0.75, col, same())
		E(cl, Vector3(1.4, 1.1, 2.1), col)
		L(cl + Vector3(-sx * 0.6, 0, 1.4), cl + Vector3(-sx * 1.3, 0, 3.4), 0.5, col, same())
		L(cl + Vector3(sx * 0.6, 0, 1.4), cl + Vector3(sx * 0.2, 0, 3.2), 0.45, col)
		for i in 4:
			var z := 2.8 - i * 1.7
			var ph := s * (1.0 if (i % 2 == 0) == (sx > 0) else -1.0)
			var hip := Vector3(sx * 2.8, by, z)
			var knee := Vector3(sx * 5.4, by + 2.0, z + ph * 0.6)
			var foot := Vector3(sx * 7.0, 0.3 + maxf(ph, 0.0) * 0.6, z + ph * 1.2 - 0.3 * i)
			L(hip, knee, 0.5, dark)
			L(knee, foot, 0.42, dark, same())
	eyes(Vector3(0, by, 2.0), Vector3(3.6, 2.0, 3.6), 0.25, 0.45, Vector3(0.4, 0.4, 0.3), Color("100808"))


func _b_morcego(f: int) -> void:
	_st = {"tex": 0.4}
	var col := Color("4a3a5a")
	var wing := Color("2e2238")
	var flap: float = [0.25, 0.85, 0.1, -0.55][f]
	var bc := Vector3(0, [8.0, 8.8, 8.3, 7.6][f], 0)
	E(bc, Vector3(2.4, 2.8, 2.2), col)
	var hc := bc + Vector3(0, 3.0, 0.7)
	var hr := Vector3(2.1, 1.9, 1.9)
	E(hc, hr, col)
	for sx: float in [-1.0, 1.0]:
		L(hc + Vector3(sx * 1.1, 1.2, 0), hc + Vector3(sx * 1.8, 3.6, -0.2), 0.7, col)
		E(surf(hc, hr, Vector3(sx * 0.25, -0.6, 0.8)), Vector3(0.22, 0.4, 0.22), Color("f0ece0"), {"emit": 1.0})
		# Asas um pouco para trás: assim aparecem também de lado.
		var sweep := Basis(Vector3.UP, sx * 0.6)
		var dir := sweep * Vector3(sx * cos(flap), sin(flap), 0)
		var root := bc + Vector3(0, 0.6, -0.3)
		E(root + dir * 3.8, Vector3(3.2, 2.4, 0.3), wing, {"basis": sweep * Basis(Vector3(0, 0, 1), sx * flap), "tex": 0.0})
		var dir2 := sweep * Vector3(sx * cos(flap - 0.35), sin(flap - 0.35), 0)
		E(root + dir * 6.6 + dir2 * 2.4 + Vector3(0, -0.4, 0), Vector3(3.0, 2.2, 0.28), wing, same({"basis": sweep * Basis(Vector3(0, 0, 1), sx * (flap - 0.35)), "tex": 0.0}))
		L(root + dir * 1.5 + Vector3(0, 1.6, 0), root + dir * 6.6 + dir2 * 4.6 + Vector3(0, 1.2, 0), 0.35, col)
		L(bc + Vector3(sx * 1.0, -2.4, 0), bc + Vector3(sx * 1.1, -3.6, -0.3), 0.4, col)
	eyes(hc, hr, 0.45, 0.2, Vector3(0.5, 0.5, 0.35), Color("ff4040"))


func _b_golem_pedra(f: int) -> void:
	_st = {"tex": 0.8}
	var w := walk(f)
	var s := w.x
	var col := Color("7a6a8a")
	var cry := Color("c08aff")
	var co := {"shine": 1.0, "emit": 0.35, "tex": 0.0}
	for sx: float in [-1.0, 1.0]:
		var ph := s * sx
		var hip := Vector3(sx * 3.0, 9.5, 0)
		var foot := Vector3(sx * 3.4, 1.6 + maxf(ph, 0.0) * 1.2, ph * 2.2)
		L(hip, foot, 2.5, col)
		E(foot + Vector3(0, -0.5, 0.6), Vector3(2.6, 1.6, 3.0), col.darkened(0.1), same())
	E(Vector3(0, 10.5 + w.y, 0), Vector3(4.8, 2.6, 3.4), col)
	var tc := Vector3(0, 17.0 + w.y, 0)
	var tr := Vector3(7.0, 6.2, 4.8)
	E(tc, tr, col)
	E(surf(tc, tr, Vector3(0, 0.2, 1)), Vector3(1.4, 1.4, 0.7), cry, {"emit": 0.9, "tex": 0.0})
	var hc := Vector3(0, 23.6 + w.y, 1.8)
	var hr := Vector3(2.8, 2.6, 2.8)
	E(hc, hr, col.lightened(0.05))
	eyes(hc, hr, 0.45, 0.1, Vector3(0.65, 0.4, 0.4), Color("ecc8ff"))
	for sx: float in [-1.0, 1.0]:
		var sc := Vector3(sx * 7.6, 20.0 + w.y, 0)
		E(sc, Vector3(3.2, 3.0, 3.2), col)
		var hand := Vector3(sx * 9.8, 10.0 + w.y, -s * sx * 2.4)
		L(sc + Vector3(sx * 0.5, -1.0, 0), hand, 2.3, col)
		E(hand, Vector3(2.9, 2.9, 2.9), col.darkened(0.05))
		L(sc + Vector3(0, 2.0, -0.5), sc + Vector3(sx * 1.6, 6.5, -1.6), 1.0, cry, co)
		L(sc + Vector3(-sx * 1.2, 2.4, -1.0), sc + Vector3(-sx * 0.6, 5.2, -2.4), 0.7, cry, co)
	L(tc + Vector3(0, 3.0, -3.8), tc + Vector3(-0.6, 8.5, -6.0), 1.3, cry, co)
	L(tc + Vector3(1.8, 1.5, -4.2), tc + Vector3(3.2, 5.5, -6.5), 0.9, cry, co)


func _b_slime_cristal(f: int) -> void:
	var col := Color("b07ae8")
	var shape: Vector3 = [Vector3(1.0, 1.0, 0.0), Vector3(1.2, 0.82, 0.0), Vector3(0.88, 1.18, 2.5), Vector3(1.1, 0.9, 0.6)][f]
	var r := Vector3(6.0 * shape.x, 5.2 * shape.y, 5.6 * shape.x)
	var bc := Vector3(0, r.y * 0.92 + shape.z, 0)
	E(bc, r, col, {"alpha": 0.92, "shine": 0.8})
	var co := {"shine": 1.0, "emit": 0.4}
	for d in [[Vector3(0, 1, -0.2), 4.5, 1.1], [Vector3(0.6, 0.8, -0.3), 3.0, 0.8],
			[Vector3(-0.5, 0.9, 0.2), 3.2, 0.8], [Vector3(0.3, 0.6, -0.8), 2.4, 0.7]]:
		var dir: Vector3 = (d[0] as Vector3).normalized()
		var base := surf(bc, r, dir)
		L(base - dir * 0.8, base + dir * d[1], d[2], Color("ecd2ff"), co)
	for sx: float in [-1.0, 1.0]:
		var e := surf(bc, r, Vector3(sx * 0.32, 0.18, 0.93))
		E(e, Vector3(0.9, 1.1, 0.5), Color("2a1040"), {"emit": 1.0})
		E(e + Vector3(-0.25, 0.35, 0.4), Vector3(0.3, 0.3, 0.2), Color.WHITE, {"emit": 1.0})


func _b_planta(f: int) -> void:
	_st = {"tex": 0.3}
	var leaf := Color("3f7a32")
	var head := Color("4a8a3a")
	var lip := Color("c03040")
	var jaw: float = [0.2, 0.5, 0.25, 0.05][f]
	var sway: float = [0.0, 0.08, 0.0, -0.08][f]
	for i in 5:
		var ang := i * TAU / 5.0 + 0.3
		var dir := Vector3(sin(ang), 0, cos(ang))
		E(dir * 4.0 + Vector3(0, 0.8, 0), Vector3(1.9, 0.5, 4.2), leaf, {"basis": Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, -0.2)})
	var sw := pivot(Basis(Vector3(0, 0, 1), sway), Vector3.ZERO)
	_xf = sw
	L(Vector3(0, 0.5, 0), Vector3(0.4, 7.0, -0.6), 1.4, Color("3a6a2a"))
	L(Vector3(0.4, 7.0, -0.6), Vector3(0, 13.0, 0.6), 1.2, Color("3a6a2a"), same())
	E(Vector3(1.6, 8.0, 0), Vector3(2.2, 0.4, 1.2), leaf, {"basis": Basis(Vector3(0, 0, 1), 0.5)})
	var hinge := Vector3(0, 17.0, -2.0)
	E(Vector3(0, 17.0, 2.4), Vector3(3.6, 0.9, 3.8), Color("6a1424"), {"emit": 0.3})
	# Mandíbula de cima
	_xf = sw * pivot(Basis(Vector3.RIGHT, -jaw), hinge)
	E(Vector3(0, 18.4, 2.0), Vector3(4.6, 3.0, 4.8), head)
	E(Vector3(0, 17.5, 2.2), Vector3(4.7, 0.8, 4.9), lip, same())
	for k in 5:
		var a := -1.0 + k * 0.5
		var p := Vector3(sin(a) * 3.9, 17.2, 2.2 + cos(a) * 4.1)
		L(p, p + Vector3(0, -1.5, 0.1), 0.35, Color("f0ead0"), {"emit": 0.3, "tex": 0.0})
	for sp in [Vector3(-2.0, 20.6, 2.5), Vector3(1.8, 20.9, 0.5), Vector3(0.4, 20.2, 4.6)]:
		E(sp, Vector3(0.9, 0.5, 0.9), Color("a8d870"), {"tex": 0.0})
	# Mandíbula de baixo
	_xf = sw * pivot(Basis(Vector3.RIGHT, jaw * 0.6), hinge)
	E(Vector3(0, 15.6, 2.0), Vector3(4.3, 2.4, 4.5), head)
	E(Vector3(0, 16.6, 2.2), Vector3(4.4, 0.7, 4.6), lip, same())
	for k in 4:
		var a := -0.75 + k * 0.5
		var p := Vector3(sin(a) * 3.6, 16.7, 2.2 + cos(a) * 3.8)
		L(p, p + Vector3(0, 1.3, 0.1), 0.32, Color("f0ead0"), {"emit": 0.3, "tex": 0.0})


func _b_espirito(f: int) -> void:
	var col := Color("8ae0a0")
	_st = {"emit": 0.45, "alpha": 0.9}
	var h: float = [6.0, 6.8, 6.3, 5.6][f]
	var sw: float = [0.0, 0.5, 0.0, -0.5][f]
	chain([Vector3(0, h + 7.5, 0), Vector3(0, h + 4.5, -0.3), Vector3(sw * 0.6, h + 1.5, -1.0),
		Vector3(sw * 1.5, h - 1.0, -2.0), Vector3(sw * 2.5, h - 3.0, -2.8)], [3.2, 2.6, 1.8, 1.1, 0.5], col)
	var hc := Vector3(0, h + 11.0, 0.5)
	var hr := Vector3(3.2, 3.3, 3.0)
	E(hc, hr, col)
	for sx: float in [-1.0, 1.0]:
		var e := surf(hc, hr, Vector3(sx * 0.4, 0.05, 0.9))
		E(e, Vector3(0.7, 0.9, 0.4), Color("12361e"), {"emit": 1.0, "alpha": 1.0})
		E(e + Vector3(0, 0, 0.25), Vector3(0.25, 0.3, 0.2), Color("f0fff4"), {"emit": 1.0, "alpha": 1.0})
		var twig := {"emit": 0.0, "alpha": 1.0, "tex": 0.3}
		var t0 := hc + Vector3(sx * 1.2, 2.4, -0.4)
		var t1 := hc + Vector3(sx * 2.4, 5.5, -1.0)
		L(t0, t1, 0.45, Color("6a4a2a"), twig)
		L(t0.lerp(t1, 0.5), t0.lerp(t1, 0.5) + Vector3(sx * 1.6, 1.2, 0.4), 0.35, Color("6a4a2a"), same(twig))
		E(t1 + Vector3(0, 0.6, 0), Vector3(0.9, 0.4, 1.3), Color("4ab060"), {"emit": 0.2, "alpha": 1.0})
		var arm: float = [0.0, 0.6, 0.2, -0.4][f] * sx
		L(Vector3(sx * 2.8, h + 6.0, 0), Vector3(sx * 4.6, h + 3.0 + arm, 1.5), 0.9, col)
	for i in 4:
		var a := i * TAU / 4.0 + 0.4
		E(Vector3(sin(a) * 2.6, h + 8.2, cos(a) * 2.4), Vector3(1.4, 0.45, 0.9), Color("5ab868"),
			{"emit": 0.15, "alpha": 1.0, "basis": Basis(Vector3.UP, a)})


func _b_elemental_gelo(f: int) -> void:
	var col := Color("8ad0f0")
	var core := Color("eafcff")
	_st = {"shine": 1.0, "alpha": 0.95}
	var h: float = [5.0, 5.8, 5.3, 4.6][f]
	var bob: float = [0.0, 0.8, 0.3, -0.5][f]
	var tc := Vector3(0, h + 9.0, 0)
	var tr := Vector3(4.2, 5.6, 3.4)
	E(tc, tr, col, {"basis": Basis(Vector3.UP, 0.4)})
	E(surf(tc, tr, Vector3(0, 0.1, 1)), Vector3(1.4, 1.6, 0.8), core, {"emit": 1.0})
	var hc := Vector3(0, h + 16.2, 0.3)
	var hr := Vector3(2.3, 3.0, 2.3)
	E(hc, hr, col, {"basis": Basis(Vector3.UP, 0.785)})
	L(hc + Vector3(0, 2.0, 0), hc + Vector3(0, 5.0, -0.6), 0.9, col)
	eyes(hc, hr, 0.45, 0.1, Vector3(0.55, 0.4, 0.35), core)
	for sx: float in [-1.0, 1.0]:
		L(tc + Vector3(sx * 2.4, 2.0, 0.5), tc + Vector3(sx * 5.0, 6.5, -0.5), 1.2, col)
		L(hc + Vector3(sx * 1.4, 1.4, 0), hc + Vector3(sx * 2.6, 4.0, -0.4), 0.6, col)
		var up := Vector3(sx * 7.0, h + 11.0 + bob * sx, 0.5)
		L(up, up + Vector3(sx * 0.6, -6.0, 1.2), 1.6, col)
		L(up + Vector3(sx * 0.6, -6.0, 1.2), up + Vector3(sx * 0.8, -8.8, 1.6), 1.9, col.lightened(0.15))
		L(tc + Vector3(sx * 1.8, -4.5, 0), tc + Vector3(sx * 1.2, -10.5, 0), 1.2, col)
	L(tc + Vector3(0, -4.0, 0), tc + Vector3(0, -12.5, 0.3), 2.4, col)
	for i in 3:
		var a := i * TAU / 3.0 + f * 0.5
		var p := tc + Vector3(sin(a) * 7.5, 3.0 + cos(a * 2.0), cos(a) * 5.0)
		L(p, p + Vector3(0, 2.0, 0), 0.6, col.lightened(0.2), {"emit": 0.5})


func _b_diabrete(f: int) -> void:
	_st = {"tex": 0.3}
	var w := walk(f)
	var s := w.x
	var skin := Color("d0502a")
	var dark := Color("5a1a14")
	var horn := Color("2a1c1c")
	for sx: float in [-1.0, 1.0]:
		var ph := s * sx
		var hip := Vector3(sx * 1.6, 7.0, 0)
		var knee := Vector3(sx * 1.9, 4.4, 1.4 + ph * 1.2)
		var hock := Vector3(sx * 1.9, 2.2, -0.6 + ph * 1.6)
		var foot := Vector3(sx * 1.9, 0.5 + maxf(ph, 0.0) * 0.7, 0.4 + ph * 2.0)
		L(hip, knee, 1.1, skin)
		L(knee, hock, 0.8, skin, same())
		L(hock, foot, 0.7, dark, same())
	var bc := Vector3(0, 9.5 + w.y, 0)
	E(bc, Vector3(3.0, 3.4, 2.5), skin)
	E(bc + Vector3(0, -0.6, 1.0), Vector3(2.2, 2.4, 1.8), Color("e88a50"), same())
	L(bc + Vector3(0, -2.0, -2.0), bc + Vector3(0, -4.0, -5.0), 0.5, skin)
	L(bc + Vector3(0, -4.0, -5.0), bc + Vector3(s * 0.6, -2.6, -7.5), 0.45, skin, same())
	E(bc + Vector3(s * 0.6, -2.2, -8.2), Vector3(0.9, 0.9, 0.5), dark)
	var flap: float = [0.0, 0.5, 0.1, -0.4][f]
	for sx: float in [-1.0, 1.0]:
		var wb := bc + Vector3(sx * 1.2, 2.0, -2.2)
		E(wb + Vector3(sx * 3.0, 1.2 + flap, -0.8), Vector3(3.2, 2.2, 0.3), Color("8a2418"),
			{"basis": Basis(Vector3.UP, -sx * 0.5) * Basis(Vector3(0, 0, 1), sx * (0.4 + flap * 0.3)), "tex": 0.0})
		var hand := bc + Vector3(sx * 4.2, -1.4, 1.2 - s * sx)
		L(bc + Vector3(sx * 2.8, 2.2, 0), hand, 0.75, skin)
		E(hand, Vector3(0.8, 0.8, 0.8), skin, same())
		if sx > 0:
			E(hand + Vector3(0, 1.8, 0.4), Vector3(1.3, 1.8, 1.3), Color("ff8a28"), {"emit": 1.0, "tex": 0.0})
			E(hand + Vector3(0, 1.5, 0.8), Vector3(0.7, 1.0, 0.7), Color("ffe080"), {"emit": 1.0, "tex": 0.0})
	var hc := Vector3(0, 14.8 + w.y, 0.6)
	var hr := Vector3(3.4, 3.1, 3.0)
	E(hc, hr, skin)
	for sx: float in [-1.0, 1.0]:
		var a := hc + Vector3(sx * 1.6, 2.2, -0.3)
		var b := a + Vector3(sx * 1.4, 2.6, -0.8)
		L(a, b, 0.75, horn, {"tex": 0.0, "shine": 0.4})
		L(b, b + Vector3(-sx * 0.2, 1.6, -1.4), 0.5, horn, same({"tex": 0.0}))
		L(hc + Vector3(sx * 3.0, 0.4, -0.3), hc + Vector3(sx * 5.6, 1.6, -1.0), 0.6, skin)
	eyes(hc, hr, 0.42, 0.15, Vector3(0.7, 0.55, 0.4), Color("ffd040"))
	E(surf(hc, hr, Vector3(0, -0.45, 0.9)), Vector3(1.6, 0.35, 0.3), Color("2a0a08"), {"emit": 1.0})
	E(surf(hc, hr, Vector3(0, -0.4, 0.92)) + Vector3(0, 0.1, 0.1), Vector3(1.2, 0.15, 0.15), Color("f0e8d8"), {"emit": 1.0})


func _b_cavaleiro(f: int) -> void:
	_st = {"tex": 0.15, "shine": 0.7}
	var w := walk(f)
	var s := w.x
	var armor := Color("3a3448")
	var trim := Color("7a4ab8")
	var glow := Color("d0a0ff")
	for sx: float in [-1.0, 1.0]:
		var ph := s * sx
		var hip := Vector3(sx * 2.1, 11.0, 0)
		var knee := Vector3(sx * 2.3, 6.0, 0.6 + ph * 1.2)
		var foot := Vector3(sx * 2.4, 1.2 + maxf(ph, 0.0), ph * 2.4)
		L(hip, knee, 1.8, armor)
		E(knee + Vector3(0, 0, 0.7), Vector3(1.4, 1.4, 1.2), armor, same())
		L(knee, foot, 1.5, armor, same())
		E(foot + Vector3(0, -0.3, 0.8), Vector3(1.6, 1.1, 2.4), armor, same())
	E(Vector3(0, 11.5 + w.y, 0), Vector3(4.0, 2.6, 3.2), armor.darkened(0.12))
	E(Vector3(0, 15.5 + w.y, -3.4), Vector3(4.8, 8.0, 0.7), Color("2a1a3a"), {"basis": Basis(Vector3.RIGHT, 0.15 + s * 0.04), "shine": 0.0})
	var tc := Vector3(0, 17.0 + w.y, 0)
	E(tc, Vector3(4.8, 5.2, 3.5), armor)
	E(Vector3(0, 12.9 + w.y, 0), Vector3(4.3, 0.9, 3.4), trim, same())
	var hc := Vector3(0, 25.6 + w.y, 0.3)
	var hr := Vector3(2.9, 3.3, 3.1)
	E(hc, hr, armor)
	E(surf(hc, hr, Vector3(0, -0.05, 1)), Vector3(1.9, 0.4, 0.35), glow, {"emit": 1.0})
	L(hc + Vector3(0, 3.0, 0), hc + Vector3(0, 4.2, -4.5), 1.0, trim, {"shine": 0.0, "tex": 0.4})
	L(hc + Vector3(0, 4.2, -4.5), hc + Vector3(0, 1.5, -6.0), 0.8, trim, same({"shine": 0.0, "tex": 0.4}))
	for sx: float in [-1.0, 1.0]:
		E(Vector3(sx * 5.0, 21.0 + w.y, 0), Vector3(2.6, 2.1, 2.9), armor)
		E(Vector3(sx * 5.0, 20.0 + w.y, 0), Vector3(2.7, 0.6, 3.0), trim, same())
		var sh := Vector3(sx * 5.3, 19.5 + w.y, 0)
		var hand := Vector3(sx * 6.0, 13.0 + w.y, 1.6 - s * sx * 0.6)
		L(sh, hand, 1.4, armor)
		E(hand, Vector3(1.3, 1.3, 1.3), armor.darkened(0.1), same())
		if sx > 0:
			L(hand + Vector3(0, 0.8, 0.6), hand + Vector3(0.4, 13.0, 4.5), 0.55, Color("cfd2e0"), {"shine": 1.0, "tex": 0.0})
			L(hand + Vector3(-1.5, 0.8, 0.5), hand + Vector3(1.5, 0.8, 0.5), 0.4, trim)
		else:
			var sc := hand + Vector3(-1.0, 1.5, 1.0)
			var sb := Basis(Vector3.UP, -0.6)
			E(sc, Vector3(0.8, 4.4, 3.4), armor.lightened(0.06), {"basis": sb})
			E(sc + sb * Vector3(-0.7, 0, 0), Vector3(0.4, 1.4, 1.1), trim, {"basis": sb, "emit": 0.5})


func _b_espectro(f: int) -> void:
	var robe := Color("4a3a6a")
	var pale := Color("d8d0e8")
	_st = {"tex": 0.3, "alpha": 0.9}
	var h: float = [5.0, 5.8, 5.3, 4.6][f]
	var sw: float = [0.0, 0.6, 0.0, -0.6][f]
	chain([Vector3(0, h + 14.0, 0), Vector3(0, h + 10.0, -0.3), Vector3(0, h + 6.0, -0.6),
		Vector3(sw * 0.5, h + 2.5, -1.0), Vector3(sw * 1.2, h - 0.5, -1.6), Vector3(sw * 2.0, h - 3.0, -2.2)],
		[3.6, 3.9, 3.5, 2.7, 1.6, 0.6], robe)
	for sx: float in [-1.0, 1.0]:
		L(Vector3(sx * 2.4, h + 3.5, -0.6), Vector3(sx * 2.8 + sw, h - 1.5, -1.2), 0.8, robe)
	var hc := Vector3(0, h + 18.0, 0.2)
	var hr := Vector3(3.5, 3.6, 3.4)
	E(hc, hr, robe)
	L(hc + Vector3(0, 2.5, -1.5), hc + Vector3(0, 3.8, -4.0), 1.0, robe, same())
	var vc := surf(hc, hr, Vector3(0, -0.15, 1)) + Vector3(0, 0, -0.9)
	var vr := Vector3(2.4, 2.6, 1.4)
	E(vc, vr, Color("0c0814"), {"emit": 1.0, "alpha": 1.0})
	for sx: float in [-1.0, 1.0]:
		E(surf(vc, vr, Vector3(sx * 0.4, 0.15, 0.9)), Vector3(0.6, 0.45, 0.3), Color("e8d8ff"), {"emit": 1.0, "alpha": 1.0})
		var arm: float = [0.0, 0.6, 0.2, -0.4][f]
		var sh := Vector3(sx * 3.4, h + 14.0, 0)
		var hand := Vector3(sx * 6.0, h + 9.5 + arm, 3.0)
		L(sh, hand, 1.3, robe)
		E(hand, Vector3(0.8, 0.9, 0.8), pale, {"alpha": 1.0, "tex": 0.0})
		for k in 3:
			L(hand + Vector3(sx * (k - 1) * 0.4, -0.4, 0.4), hand + Vector3(sx * (k - 1) * 0.7, -2.0, 1.4), 0.25, pale, same({"alpha": 1.0, "tex": 0.0}))


# ===========================================================================
#  Construções (vistas em 45°; x/z = eixos da grade; 2 tiles = 45 de lado)
# ===========================================================================

## Pedra de teleporte: plataforma de pedra com runas, 4 obeliscos com
## cristais, poça de portal girando e um cristal flutuando no meio.
func _p_teleporte(f: int) -> void:
	var stone := Color("6e6880")
	var dark := Color("5a546c")
	var cry := Color("c98cff")
	var spin := f * TAU / 16.0
	var pulse: float = [0.45, 0.65, 0.85, 0.65][f]
	_st = {"tex": 0.6}
	E(Vector3(0, 1.8, 0), Vector3(22.5, 2.0, 22.5), stone)
	E(Vector3(0, 3.5, 0), Vector3(16.5, 1.4, 16.5), stone.lightened(0.12))
	# Runas na borda: a luz corre em volta.
	for k in 8:
		var a := k * TAU / 8.0 + PI / 8.0
		var lit := (k + f * 2) % 8 < 2
		E(Vector3(cos(a) * 19.6, 3.5, sin(a) * 19.6), Vector3(1.3, 0.5, 1.3),
			Color("f0d0ff") if lit else Color("8a5ac8"), {"emit": 1.0 if lit else 0.6, "tex": 0.0})
	# Poça do portal girando.
	E(Vector3(0, 4.7, 0), Vector3(11.5, 0.4, 11.5), Color("4a2288"), {"emit": 0.85, "tex": 0.0})
	for k in 6:
		var a := k * TAU / 6.0 + spin
		var r := 3.5 + (k % 3) * 2.2
		E(Vector3(cos(a) * r, 5.0, sin(a) * r), Vector3(2.2, 0.2, 0.7), Color("b88aff"),
			{"emit": 1.0, "tex": 0.0, "basis": Basis(Vector3.UP, -a + PI / 2.0)})
	E(Vector3(0, 5.05, 0), Vector3(2.2, 0.2, 2.2), Color("f4e4ff"), {"emit": 1.0, "tex": 0.0})
	# Obeliscos nos cantos, com cristal na ponta.
	for p: Vector2 in [Vector2(-18, -18), Vector2(18, -18), Vector2(18, 18), Vector2(-18, 18)]:
		E(Vector3(p.x, 2.6, p.y), Vector3(4.2, 2.6, 4.2), dark)
		L(Vector3(p.x, 4.5, p.y), Vector3(p.x, 19.0, p.y), 2.3, stone)
		E(Vector3(p.x, 13.0, p.y) + Vector3(1.6, 0, 1.6), Vector3(0.7, 1.4, 0.7), cry, {"emit": pulse, "tex": 0.0})
		L(Vector3(p.x, 19.5, p.y), Vector3(p.x, 25.5, p.y), 1.4, cry, {"shine": 1.0, "emit": pulse, "tex": 0.0})
	# Cristal flutuando no meio, girando, com lascas em volta.
	var cy: float = 16.0 + [0.0, 0.8, 1.2, 0.6][f]
	E(Vector3(0, cy, 0), Vector3(3.2, 6.4, 3.2), Color("d6a8ff"),
		{"shine": 1.0, "emit": 0.45, "tex": 0.0, "basis": Basis(Vector3.UP, spin * 2.0)})
	for k in 3:
		var a := k * TAU / 3.0 - spin * 2.0
		var p := Vector3(cos(a) * 6.0, cy - 1.0 + sin(a * 2.0 + f) * 1.2, sin(a) * 6.0)
		L(p, p + Vector3(0, 2.2, 0), 0.6, cry, {"shine": 1.0, "emit": 0.6, "tex": 0.0})
