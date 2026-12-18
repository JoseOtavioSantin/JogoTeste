class_name DungeonLayouts
extends RefCounted
## As 6 masmorras do jogo, recriadas a partir das plantas desenhadas pelo
## usuário (Personagem/Massmorra1..6.jpeg). Cada planta é FIXA: salas,
## corredores, rios e pontes sempre no mesmo lugar.
##
## Como os dados foram tirados das imagens: cada sala é anotada com a posição
## (em pixels) do centro dela NA IMAGEM, e o tamanho em tiles. A imagem já é
## isométrica, então a posição vira tile pela mesma conta da tela do jogo
## (to_tile). Assim, a planta no jogo fica com a mesma cara da imagem:
## entrada à esquerda, sala do chefe à direita.
##
## Corredores ligam o centro de duas salas em "L" (primeiro em x, depois em
## y), com 3 tiles de largura. Rios (água, lava, abismo) só ocupam o vazio e
## os corredores: onde um corredor cruza um rio, vira ponte. As salas nunca
## são cortadas por rio, então tudo continua ligado.

const S := 1.4 ## pixels do mundo por pixel da imagem (o boneco fica do tamanho certo)
const PAD := 6 ## margem (tiles) em volta da planta
const SIZE := 140 ## a planta cabe em SIZE x SIZE tiles
const CORRIDOR := 3 ## largura dos corredores

## Tema por nível (0 = mais perto do acampamento).
## floor/wall/liquid: Defs.Ground. solid: enfeites que bloqueiam (só na beira
## das salas). loose: enfeites soltos pelo chão. boss: arte em assets/bosses.
## rooms: [x, y (px na imagem), largura, altura (tiles), marca]
##   marcas: "entrada", "bau" (baú de recompensa), "chefe".
## links: pares de salas ligadas por corredor.
## rivers: [largura (tiles), [pontos na imagem...]].
## portal: ponto na imagem do portal de saída (fundo da sala do chefe).
const THEMES := [
	{
		"name": "Cripta Antiga", "boss_name": "Rei Esqueleto", "boss": "rei_esqueleto", "pillar": Defs.Feature.CR_PILAR, "brazier": Defs.Feature.CR_BRASEIRO,
		"floor": Defs.Ground.CRIPTA_CHAO, "wall": Defs.Ground.CRIPTA_PAREDE, "liquid": Defs.Ground.ABISMO,
		"solid": [Defs.Feature.CR_BARRIL, Defs.Feature.CR_CAIXOTE, Defs.Feature.CR_VASO, Defs.Feature.CR_SARCOFAGO, Defs.Feature.CR_ESTATUA, Defs.Feature.CR_MESA, Defs.Feature.CR_ARMAS, Defs.Feature.CR_CANDELABRO, Defs.Feature.CR_PILAR_QUEBRADO, Defs.Feature.CR_TOCHA, Defs.Feature.CR_BRASEIRO],
		"loose": [Defs.Feature.CR_OSSOS, Defs.Feature.CR_TEIA, Defs.Feature.CR_ENTULHO, Defs.Feature.CR_GRADE],
		"dark": Color(0.3, 0.28, 0.34), "glow": Color(1.0, 0.7, 0.4),
		"entry": [55, 360], "portal": [1250, 265],
		"rooms": [
			[190, 360, 11, 10, "entrada"], [310, 165, 9, 8, ""], [590, 135, 10, 8, ""],
			[850, 140, 9, 8, ""], [470, 330, 6, 6, ""], [640, 330, 6, 5, ""],
			[270, 590, 10, 8, "bau"], [470, 640, 7, 6, ""], [800, 625, 9, 7, ""],
			[1020, 590, 8, 7, "bau"], [800, 470, 6, 5, ""], [1130, 330, 17, 15, "chefe"],
			[830, 300, 5, 4, "bau"],
		],
		"links": [[0, 4], [4, 1], [4, 6], [4, 5], [5, 2], [5, 12], [12, 3], [5, 10], [6, 7], [10, 7], [10, 8], [10, 9], [10, 11]],
		"rivers": [],
	},
	{
		"name": "Mina de Cristal", "boss_name": "Golem de Cristal", "boss": "golem_cristal",
		"floor": Defs.Ground.MINA_CHAO, "wall": Defs.Ground.MINA_PAREDE, "liquid": Defs.Ground.AGUA_FUNDA,
		"solid": [Defs.Feature.CRISTAL_GRANDE, Defs.Feature.BARRIL, Defs.Feature.BRASEIRO, Defs.Feature.CRISTAL_GRANDE],
		"loose": [Defs.Feature.PEDRINHAS, Defs.Feature.OSSOS],
		"dark": Color(0.26, 0.24, 0.34), "glow": Color(0.8, 0.5, 1.0),
		"entry": [60, 190], "portal": [1250, 190],
		"rooms": [
			[170, 150, 11, 9, "entrada"], [440, 110, 9, 7, ""], [630, 100, 8, 7, ""],
			[840, 120, 9, 7, ""], [180, 410, 9, 8, ""], [410, 400, 7, 6, ""],
			[610, 290, 8, 6, ""], [230, 610, 10, 7, "bau"], [620, 570, 9, 6, ""],
			[880, 620, 10, 7, "bau"], [1100, 560, 8, 6, ""], [800, 420, 6, 5, ""],
			[1140, 250, 17, 15, "chefe"],
		],
		"links": [[0, 1], [0, 4], [1, 2], [2, 6], [2, 3], [3, 11], [4, 5], [5, 6], [4, 7], [5, 8], [7, 8], [8, 9], [6, 11], [11, 10], [9, 10], [11, 12]],
		"rivers": [[3, [[530, 200], [500, 330], [520, 460], [600, 520], [690, 600], [700, 768]]]],
	},
	{
		"name": "Templo Esquecido", "boss_name": "Ent Ancião", "boss": "ent_anciao",
		"floor": Defs.Ground.TEMPLO_CHAO, "wall": Defs.Ground.TEMPLO_PAREDE, "liquid": Defs.Ground.AGUA_FUNDA,
		"solid": [Defs.Feature.PILAR, Defs.Feature.VASO, Defs.Feature.BRASEIRO],
		"loose": [Defs.Feature.ARBUSTO, Defs.Feature.ARBUSTO, Defs.Feature.PEDRINHAS],
		"dark": Color(0.36, 0.4, 0.34), "glow": Color(1.0, 0.75, 0.4),
		"entry": [110, 170], "portal": [1250, 220],
		"rooms": [
			[180, 230, 11, 9, "entrada"], [470, 150, 10, 8, ""], [740, 150, 10, 8, "bau"],
			[130, 450, 9, 8, ""], [430, 330, 9, 6, ""], [610, 400, 8, 6, ""],
			[330, 610, 9, 7, ""], [600, 640, 9, 6, ""], [770, 560, 7, 6, ""],
			[1150, 570, 9, 7, "bau"], [1150, 290, 17, 15, "chefe"], [930, 430, 6, 6, ""],
		],
		"links": [[0, 1], [1, 2], [0, 3], [0, 4], [4, 5], [3, 6], [6, 7], [5, 8], [7, 8], [2, 11], [8, 11], [11, 10], [8, 9]],
		"rivers": [[3, [[820, 440], [900, 560], [950, 700], [960, 768]]], [3, [[290, 520], [470, 530]]]],
	},
	{
		"name": "Caverna Congelada", "boss_name": "Yeti das Geleiras", "boss": "yeti",
		"floor": Defs.Ground.GELO_CHAO, "wall": Defs.Ground.GELO_PAREDE, "liquid": Defs.Ground.ABISMO,
		"solid": [Defs.Feature.CRISTAL_GELO, Defs.Feature.CRISTAL_GELO, Defs.Feature.BARRIL],
		"loose": [Defs.Feature.PEDRINHAS, Defs.Feature.OSSOS],
		"dark": Color(0.2, 0.25, 0.36), "glow": Color(0.55, 0.85, 1.0),
		"entry": [70, 80], "portal": [1250, 160],
		"rooms": [
			[140, 150, 10, 8, "entrada"], [400, 110, 10, 7, ""], [760, 110, 10, 7, ""],
			[110, 390, 9, 7, "bau"], [140, 540, 9, 6, "bau"], [330, 610, 9, 6, ""],
			[590, 630, 10, 7, "bau"], [880, 420, 9, 7, ""], [820, 290, 8, 6, "bau"],
			[1120, 570, 9, 7, ""], [450, 330, 7, 6, ""], [1130, 210, 17, 15, "chefe"],
		],
		"links": [[0, 1], [1, 2], [1, 10], [10, 3], [3, 4], [4, 5], [5, 6], [10, 6], [2, 8], [10, 8], [8, 7], [7, 9], [6, 9], [7, 11]],
		"rivers": [[4, [[360, 440], [470, 470], [560, 440]]], [3, [[720, 520], [800, 600]]]],
	},
	{
		"name": "Forja Infernal", "boss_name": "Demônio da Forja", "boss": "demonio_forja",
		"floor": Defs.Ground.FORJA_CHAO, "wall": Defs.Ground.FORJA_PAREDE, "liquid": Defs.Ground.LAVA,
		"solid": [Defs.Feature.BRASEIRO, Defs.Feature.PILAR, Defs.Feature.PEDRA],
		"loose": [Defs.Feature.OSSOS, Defs.Feature.PEDRINHAS],
		"dark": Color(0.36, 0.26, 0.24), "glow": Color(1.0, 0.55, 0.2),
		"entry": [60, 200], "portal": [1250, 200],
		"rooms": [
			[130, 240, 9, 8, "entrada"], [300, 120, 10, 7, ""], [600, 110, 10, 6, ""],
			[130, 410, 9, 7, "bau"], [220, 600, 10, 7, ""], [600, 360, 9, 6, ""],
			[800, 270, 8, 6, "bau"], [500, 700, 9, 5, ""], [980, 600, 9, 7, "bau"],
			[780, 520, 7, 6, ""], [1120, 280, 17, 15, "chefe"], [420, 500, 6, 6, ""],
		],
		"links": [[0, 1], [1, 2], [0, 3], [3, 4], [0, 11], [11, 5], [2, 5], [2, 6], [5, 9], [11, 7], [4, 7], [7, 9], [9, 8], [6, 10], [9, 10]],
		"rivers": [
			[3, [[460, 150], [470, 300], [430, 450], [350, 560], [250, 650], [330, 768]]],
			[3, [[650, 200], [700, 330], [720, 450], [650, 560], [640, 768]]],
			[4, [[760, 60], [860, 120]]],
		],
	},
	{
		"name": "Castelo Sombrio", "boss_name": "Lich Coroado", "boss": "lich", "brazier": Defs.Feature.BRASEIRO_ROXO,
		"floor": Defs.Ground.CASTELO_CHAO, "wall": Defs.Ground.CASTELO_PAREDE, "liquid": Defs.Ground.AGUA_FUNDA,
		"solid": [Defs.Feature.PILAR, Defs.Feature.BRASEIRO_ROXO, Defs.Feature.BARRIL, Defs.Feature.BRASEIRO_ROXO],
		"loose": [Defs.Feature.OSSOS],
		"dark": Color(0.28, 0.24, 0.36), "glow": Color(0.75, 0.45, 1.0),
		"entry": [60, 690], "portal": [1250, 120],
		"rooms": [
			[150, 610, 8, 7, "entrada"], [280, 510, 10, 8, "bau"], [170, 250, 10, 8, ""],
			[360, 140, 9, 7, ""], [560, 140, 8, 7, ""], [810, 110, 10, 8, "bau"],
			[430, 330, 10, 7, ""], [780, 300, 8, 6, ""], [470, 640, 10, 7, ""],
			[780, 650, 10, 7, ""], [1010, 640, 8, 6, "bau"], [1180, 500, 8, 7, "bau"],
			[620, 420, 6, 5, ""], [1150, 210, 17, 15, "chefe"],
		],
		"links": [[0, 1], [1, 2], [2, 3], [3, 4], [4, 5], [2, 6], [6, 12], [12, 7], [5, 7], [1, 8], [12, 8], [8, 9], [9, 10], [12, 9], [10, 11], [7, 13], [11, 13]],
		"rivers": [[3, [[560, 370], [690, 460], [760, 470]]], [3, [[830, 500], [900, 570]]]],
	},
]

# Marcas usadas durante a montagem.
const _VOID := 0
const _ROOM := 1
const _PATH := 2


## Planta pronta, já em tiles (uma por tema, montada uma vez só).
class Layout:
	var theme := 0
	var ground := PackedByteArray() ## SIZE*SIZE, Defs.Ground
	var feature := PackedByteArray() ## SIZE*SIZE, Defs.Feature
	var stairs := Vector2i.ZERO ## escada de saída (perto da entrada)
	var spawn := Vector2i.ZERO ## onde o jogador aparece ao entrar
	var boss := Vector2i.ZERO ## centro da sala do chefe
	var portal := Vector2i.ZERO ## portal de saída no fundo da sala do chefe
	var chests: Array[Vector2i] = [] ## baús de recompensa
	var boss_room := Rect2i()

	func idx(t: Vector2i) -> int:
		return t.y * DungeonLayouts.SIZE + t.x

	func inside(t: Vector2i) -> bool:
		return t.x >= 0 and t.y >= 0 and t.x < DungeonLayouts.SIZE and t.y < DungeonLayouts.SIZE

	func ground_at(t: Vector2i) -> int:
		return ground[idx(t)] if inside(t) else Defs.Ground.DG_VAZIO

	func feature_at(t: Vector2i) -> int:
		return feature[idx(t)] if inside(t) else Defs.Feature.NONE


static var _cache: Dictionary = {} ## tema -> Layout


static func count() -> int:
	return THEMES.size()


static func theme_info(theme: int) -> Dictionary:
	return THEMES[clampi(theme, 0, THEMES.size() - 1)]


static func get_layout(theme: int) -> Layout:
	theme = clampi(theme, 0, THEMES.size() - 1)
	if not _cache.has(theme):
		_cache[theme] = _build(theme)
	return _cache[theme]


## Ponto da imagem (px) -> tile da planta. Mesma conta da tela do jogo,
## ao contrário: x_tela = (gx - gy) * 16, y_tela = (gx + gy) * 8.
static func to_tile(px: float, py: float) -> Vector2i:
	var sx := px * S
	var sy := py * S
	var gx := sx / 32.0 + sy / 16.0
	var gy := sy / 16.0 - sx / 32.0 + 1344.0 * S / 32.0
	return Vector2i(roundi(gx) + PAD, roundi(gy) + PAD)


static func _build(theme: int) -> Layout:
	var info: Dictionary = THEMES[theme]
	var lay := Layout.new()
	lay.theme = theme
	var n := SIZE * SIZE
	var kind := PackedByteArray()
	kind.resize(n)
	var liquid := PackedByteArray()
	liquid.resize(n)

	# 1) Salas.
	var rects: Array[Rect2i] = []
	for r: Array in info["rooms"]:
		var c := to_tile(r[0], r[1])
		var rect := Rect2i(c - Vector2i(int(r[2]) / 2, int(r[3]) / 2), Vector2i(r[2], r[3]))
		rect = rect.intersection(Rect2i(2, 2, SIZE - 4, SIZE - 4))
		rects.append(rect)
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				kind[y * SIZE + x] = _ROOM

	# 2) Corredores em "L" entre os centros das salas.
	var half := CORRIDOR / 2
	for link: Array in info["links"]:
		var a := _center(rects[link[0]])
		var b := _center(rects[link[1]])
		var p := a
		while true:
			for oy in range(-half, half + 1):
				for ox in range(-half, half + 1):
					var t := p + Vector2i(ox, oy)
					if lay.inside(t) and kind[lay.idx(t)] == _VOID:
						kind[lay.idx(t)] = _PATH
			if p == b:
				break
			if p.x != b.x:
				p.x += signi(b.x - p.x)
			else:
				p.y += signi(b.y - p.y)

	# 3) Rios: ocupam o vazio; em cima de corredor viram ponte.
	for river: Array in info["rivers"]:
		var w: float = river[0]
		var pts: Array[Vector2] = []
		for q: Array in river[1]:
			pts.append(Vector2(to_tile(q[0], q[1])))
		for y in range(1, SIZE - 1):
			for x in range(1, SIZE - 1):
				var t := Vector2(x, y)
				for i in pts.size() - 1:
					if TileArt._seg(t, pts[i], pts[i + 1]).x <= w / 2.0:
						liquid[y * SIZE + x] = 1
						break

	# 4) Terreno final. Parede = vazio encostado em chão (8 vizinhos).
	lay.ground.resize(n)
	lay.feature.resize(n)
	var floor_id: int = info["floor"]
	for i in n:
		match kind[i]:
			_ROOM:
				lay.ground[i] = floor_id
			_PATH:
				lay.ground[i] = Defs.Ground.PONTE if liquid[i] == 1 else floor_id
			_:
				lay.ground[i] = info["liquid"] if liquid[i] == 1 else Defs.Ground.DG_VAZIO
	var wall_id: int = info["wall"]
	for y in SIZE:
		for x in SIZE:
			var i := y * SIZE + x
			if kind[i] != _VOID or liquid[i] == 1:
				continue
			if _touches_walkable(kind, x, y):
				lay.ground[i] = wall_id

	# 5) Pontos especiais.
	var entry_room := rects[0]
	var boss_i := 0
	for k in info["rooms"].size():
		var mark: String = info["rooms"][k][4]
		if mark == "chefe":
			boss_i = k
		elif mark == "entrada":
			entry_room = rects[k]
	lay.boss_room = rects[boss_i]
	lay.boss = _center(lay.boss_room)
	var e: Array = info["entry"]
	lay.stairs = _clamp_in(to_tile(e[0], e[1]), entry_room, 1)
	var to_center := _center(entry_room) - lay.stairs
	lay.spawn = lay.stairs + Vector2i(signi(to_center.x), signi(to_center.y)) * 2
	var pp: Array = info["portal"]
	lay.portal = _clamp_in(to_tile(pp[0], pp[1]), lay.boss_room, 2)
	for k in info["rooms"].size():
		if info["rooms"][k][4] == "bau":
			lay.chests.append(_center(rects[k]))

	# 6) Enfeites (sorteio fixo por tile). Os que bloqueiam só na beira das
	#    salas, longe das portas e dos pontos especiais: nunca fecham caminho.
	var keep_clear: Array[Vector2i] = [lay.stairs, lay.spawn, lay.boss, lay.portal]
	keep_clear.append_array(lay.chests)
	var solid: Array = info["solid"]
	var loose: Array = info["loose"]
	for y in range(1, SIZE - 1):
		for x in range(1, SIZE - 1):
			var i := y * SIZE + x
			if kind[i] != _ROOM:
				continue
			var near_special := false
			for s in keep_clear:
				if absi(s.x - x) <= 2 and absi(s.y - y) <= 2:
					near_special = true
					break
			if near_special:
				continue
			var r := _rand(theme, x, y)
			if _at_edge(kind, x, y) and not _near_path(kind, x, y) and r < 0.2:
				lay.feature[i] = solid[int(r * 1000.0) % solid.size()]
			elif r > 0.965:
				lay.feature[i] = loose[int(r * 10000.0) % loose.size()]
	# Pilares e braseiros na sala do chefe (duas fileiras, como nas plantas).
	var br := lay.boss_room
	for k: float in [0.2, 0.8]:
		for j: float in [0.2, 0.5, 0.8]:
			var t := br.position + Vector2i(int(br.size.x * k), int(br.size.y * j))
			lay.feature[lay.idx(t)] = info.get("brazier", Defs.Feature.BRASEIRO) if j == 0.5 else info.get("pillar", Defs.Feature.PILAR)
	return lay


static func _center(r: Rect2i) -> Vector2i:
	return r.position + r.size / 2


## Ponto puxado para dentro do retângulo, a "margin" tiles da borda.
static func _clamp_in(p: Vector2i, r: Rect2i, margin: int) -> Vector2i:
	return Vector2i(
		clampi(p.x, r.position.x + margin, r.end.x - 1 - margin),
		clampi(p.y, r.position.y + margin, r.end.y - 1 - margin))


static func _touches_walkable(kind: PackedByteArray, x: int, y: int) -> bool:
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			var nx := x + ox
			var ny := y + oy
			if nx < 0 or ny < 0 or nx >= SIZE or ny >= SIZE:
				continue
			if kind[ny * SIZE + nx] != _VOID:
				return true
	return false


## Tile de sala encostado no vazio (onde vai a parede).
static func _at_edge(kind: PackedByteArray, x: int, y: int) -> bool:
	for d: Vector2i in Defs.DIRS:
		if kind[(y + d.y) * SIZE + x + d.x] == _VOID:
			return true
	return false


## Perto (2 tiles) de um corredor: é uma porta, não pode ter obstáculo.
static func _near_path(kind: PackedByteArray, x: int, y: int) -> bool:
	for oy in range(-2, 3):
		for ox in range(-2, 3):
			var nx := x + ox
			var ny := y + oy
			if nx < 0 or ny < 0 or nx >= SIZE or ny >= SIZE:
				continue
			if kind[ny * SIZE + nx] == _PATH:
				return true
	return false


static func _rand(theme: int, x: int, y: int) -> float:
	return float(hash(Vector3i(x, y, theme * 7 + 3)) & 0xffff) / 65535.0
