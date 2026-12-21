class_name ResearchTree
extends Control
## Árvore de pesquisa desenhada como diagrama (tela T).
##
## Cada pesquisa é um cartão: nome, o que ela LIBERA (ícones das construções e
## dos itens da bancada), um mini-diagrama do que muda (ex.: minério + carvão →
## fornalha → barra) e o custo. Linhas ligam cada pesquisa às que ela libera
## (verdes quando a anterior já está pronta). O acampamento também tem cartão.
##
## Os custos e botões se atualizam no lugar (refresh), sem recriar a tela:
## o estoque muda o tempo todo com as esteiras.

signal researched ## uma pesquisa ou melhoria foi feita (a tela recria tudo)

const CARD_W := 300.0
const COL_GAP := 70.0
const ROW_GAP := 22.0
const ICON := 26.0
const DONE_COLOR := Color("6fd38a")
const READY_COLOR := Color("f0c860")
const LOCKED_COLOR := Color("4a4252")

## Posição (linha) de cada pesquisa na sua coluna; a coluna é a profundidade.
const ROWS := {"fundicao": 1.0, "logistica": 0.0, "energia": 1.0, "aco": 2.0, "defesa": 3.0,
	"automacao": 0.0, "vida": 1.5}

## Mini-diagramas: itens ("i"), construções ("b"), texto ("t"); "+" e ">" são símbolos.
var FLOWS := {
	"fundicao": [
		[["i", Defs.Item.MINERIO_FERRO], "+", ["i", Defs.Item.CARVAO], ">", ["b", Defs.Building.FORNALHA], ">", ["i", Defs.Item.BARRA_FERRO]],
		[["i", Defs.Item.MINERIO_COBRE], "+", ["i", Defs.Item.CARVAO], ">", ["b", Defs.Building.FORNALHA], ">", ["i", Defs.Item.BARRA_COBRE]],
		[["i", Defs.Item.METAL_VIVO], "+", ["i", Defs.Item.CARVAO], ">", ["b", Defs.Building.FORNALHA], ">", ["i", Defs.Item.LIGA_VIVA]],
	],
	"logistica": [
		[["b", Defs.Building.DIVISOR], ["t", "reparte a esteira em várias"]],
		[["b", Defs.Building.FILTRO], ["t", "separa um item escolhido"]],
		[["b", Defs.Building.TUNEL], ["t", "passa por baixo de tudo"]],
	],
	"automacao": [
		[["b", Defs.Building.BRACO], ["t", "pega de uma máquina e põe na outra"]],
		[["b", Defs.Building.ESTEIRA_RAPIDA], ["t", "leva os itens mais rápido"]],
	],
	"energia": [
		[["i", Defs.Item.CARVAO], ">", ["b", Defs.Building.GERADOR], ">", ["t", "brocas e fornalhas +60%"]],
		[["b", Defs.Building.TELEPORTE], ["t", "viaja entre as pedras"]],
	],
	"defesa": [
		[["i", Defs.Item.BARRA_FERRO], "+", ["i", Defs.Item.CARVAO], ">", ["b", Defs.Building.BANCADA], ">", ["i", Defs.Item.MUNICAO]],
		[["i", Defs.Item.MUNICAO], ">", ["b", Defs.Building.TORRE], ">", ["t", "atira nos monstros"]],
	],
	"aco": [
		[["i", Defs.Item.ESPADA], "+", ["i", Defs.Item.BARRA_FERRO], ">", ["b", Defs.Building.BANCADA], ">", ["i", Defs.Item.ESPADA_2]],
	],
	"vida": [
		[["i", Defs.Item.ESPADA_2], "+", ["i", Defs.Item.LIGA_VIVA], ">", ["b", Defs.Building.BANCADA], ">", ["i", Defs.Item.ESPADA_3]],
	],
}

var _cards := {} # tech -> PanelContainer
var _costs := {} # tech -> [[Label, item, quanto]]
var _buttons := {} # tech -> Button
var _core_btn: Button
var _core_costs: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


# --- Montagem -------------------------------------------------------------------

func _depth(tech: String) -> int:
	var d := 0
	for n: String in Defs.TECHS[tech]["needs"]:
		d = maxi(d, _depth(n) + 1)
	return d


var _place := {} # cartão -> Vector2(coluna, linha)


func _build() -> void:
	var done: Dictionary = Game.world_state.get("research", {})
	var extra_row := {} # coluna -> próxima linha livre (para pesquisas sem lugar em ROWS)
	for tech: String in Defs.TECHS:
		var card := _tech_card(tech, done)
		card.custom_minimum_size.x = CARD_W
		_cards[tech] = card
		add_child(card)
		var col := _depth(tech)
		var row: float = ROWS.get(tech, -1.0)
		if row < 0.0:
			row = extra_row.get(col, 4.0)
			extra_row[col] = row + 1.0
		_place[card] = Vector2(col, row)
	var core := _core_card()
	core.custom_minimum_size.x = CARD_W
	add_child(core)
	_place[core] = Vector2(0, -1) # acampamento: em cima, na primeira coluna
	refresh()
	visible = false
	for card: Control in _place: # cartões crescem quando o texto quebra: reposiciona
		card.minimum_size_changed.connect(_queue_layout)
	await get_tree().process_frame # os cartões ganham o tamanho de verdade
	await get_tree().process_frame
	_layout()
	visible = true


var _layout_queued := false


func _queue_layout() -> void:
	if not _layout_queued:
		_layout_queued = true
		(func() -> void:
			_layout_queued = false
			_layout()).call_deferred()


## Linhas com a altura do maior cartão; cartões centrados na linha (linhas
## "quebradas", como 1.5, ficam no meio de duas).
func _layout() -> void:
	# Colunas: a mais cheia é empilhada; nas outras, cada cartão fica na altura
	# média dos cartões ligados a ele (o acampamento fica em cima da Fundição).
	var by_col := {}
	for card: Control in _place:
		card.size = card.get_combined_minimum_size()
		var col := int(_place[card].x)
		if not by_col.has(col):
			by_col[col] = []
		by_col[col].append(card)
	for col: int in by_col:
		by_col[col].sort_custom(func(a: Control, b: Control) -> bool: return _place[a].y < _place[b].y)
	var main_col := 0
	for col: int in by_col:
		if by_col[col].size() > by_col[main_col].size():
			main_col = col
	var center := {} # cartão -> y do centro
	var y := 0.0
	for card: Control in by_col[main_col]:
		center[card] = y + card.size.y * 0.5
		y += card.size.y + ROW_GAP
	var tech_of := {}
	for tech: String in _cards:
		tech_of[_cards[tech]] = tech
	var cols: Array = by_col.keys()
	cols.sort()
	for col: int in cols:
		if col == main_col:
			continue
		var top := 0.0
		for card: Control in by_col[col]:
			var want := 0.0
			var linked: Array = _linked(tech_of.get(card, ""))
			var n := 0
			for other: Control in linked:
				if center.has(other):
					want += center[other]
					n += 1
			want = want / n if n > 0 else top + card.size.y * 0.5
			want = maxf(want, top + card.size.y * 0.5) # não encavala no de cima
			center[card] = want
			top = want + card.size.y * 0.5 + ROW_GAP
	var bottom := 0.0
	for card: Control in _place:
		card.position = Vector2(_place[card].x * (CARD_W + COL_GAP), center.get(card, 0.0) - card.size.y * 0.5)
		bottom = maxf(bottom, card.position.y + card.size.y)
	custom_minimum_size = Vector2(cols.size() * CARD_W + (cols.size() - 1) * COL_GAP + 8, bottom + 8)
	queue_redraw()


## Cartões ligados a uma pesquisa (as que ela precisa e as que precisam dela).
func _linked(tech: String) -> Array:
	var out: Array = []
	if tech == "":
		return out
	for n: String in Defs.TECHS[tech]["needs"]:
		out.append(_cards[n])
	for t: String in Defs.TECHS:
		if tech in Defs.TECHS[t]["needs"]:
			out.append(_cards[t])
	return out


func _card_box(border: Color, glow := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.15, 0.13, 0.19, 0.97)
	sb.border_color = border
	sb.set_border_width_all(2 if not glow else 3)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	if glow:
		sb.shadow_color = Color(border, 0.35)
		sb.shadow_size = 6
	return sb


func _tech_card(tech: String, done: Dictionary) -> PanelContainer:
	var info: Dictionary = Defs.TECHS[tech]
	var is_done := done.has(tech)
	var needs_ok := true
	for n in info["needs"]:
		if not done.has(n):
			needs_ok = false
	var avail := not is_done and (needs_ok or Game.creative)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_box(DONE_COLOR if is_done else (READY_COLOR if avail else LOCKED_COLOR), avail))
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	card.add_child(box)

	# Cabeçalho: nome + situação
	var head := HBoxContainer.new()
	box.add_child(head)
	var name := Label.new()
	name.text = info["name"]
	name.add_theme_font_size_override("font_size", 17)
	name.add_theme_color_override("font_color", DONE_COLOR if is_done else (UiStyle.TEXT if avail else UiStyle.TEXT_DIM))
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name)
	if is_done:
		var ok := Label.new()
		ok.text = "✔ Pronto"
		ok.add_theme_color_override("font_color", DONE_COLOR)
		ok.add_theme_font_size_override("font_size", 13)
		head.add_child(ok)
	var desc := Label.new()
	desc.text = info["desc"]
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(CARD_W - 24, 0)
	box.add_child(desc)

	# Libera: ícones das construções e dos itens da bancada
	var unlocks := HFlowContainer.new()
	unlocks.add_theme_constant_override("h_separation", 4)
	unlocks.add_theme_constant_override("v_separation", 4)
	var lib := _small("Libera:", UiStyle.TEXT_DIM)
	unlocks.add_child(lib)
	for b: int in Defs.BUILDING_INFO:
		if Defs.BUILDING_INFO[b].get("tech", "") == tech:
			unlocks.add_child(_building_icon(b, 38.0))
	for r: Dictionary in Defs.RECIPES:
		if r.get("tech", "") == tech:
			unlocks.add_child(_item_icon(r["out"], 32.0))
	box.add_child(unlocks)

	# Mini-diagramas
	var flows: Array = FLOWS.get(tech, [])
	if not flows.is_empty():
		var fbox := VBoxContainer.new()
		fbox.add_theme_constant_override("separation", 2)
		var bg := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0.22)
		sb.set_corner_radius_all(4)
		sb.set_content_margin_all(5)
		bg.add_theme_stylebox_override("panel", sb)
		bg.add_child(fbox)
		for f: Array in flows:
			fbox.add_child(_flow_row(f))
		box.add_child(bg)

	# Custo + botão
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	box.add_child(foot)
	var costs := HFlowContainer.new()
	costs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	costs.add_theme_constant_override("h_separation", 6)
	foot.add_child(costs)
	_costs[tech] = []
	if not is_done:
		for item: int in info["cost"]:
			var pair := HBoxContainer.new()
			pair.add_theme_constant_override("separation", 2)
			pair.add_child(_item_icon(item, 22.0))
			var l := _small("", UiStyle.TEXT)
			pair.add_child(l)
			costs.add_child(pair)
			_costs[tech].append([l, item, info["cost"][item]])
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(96, 0)
		if avail:
			btn.text = "Pesquisar"
			btn.pressed.connect(func() -> void:
				if Game.submit_command(Commands.research(tech)):
					Sfx.play("levelup")
					Game.notify("Pesquisa concluída: " + info["name"], Color("7fe0ff"))
					researched.emit())
		else:
			var names: Array = []
			for n in info["needs"]:
				if not done.has(n):
					names.append(Defs.TECHS[n]["name"])
			btn.text = "Antes: " + ", ".join(names)
			btn.disabled = true
		foot.add_child(btn)
		_buttons[tech] = btn
	return card


func _core_card() -> PanelContainer:
	var lvl := Defs.core_level()
	var cur: Dictionary = Defs.CORE_LEVELS[lvl - 1]
	var maxed := lvl >= Defs.CORE_LEVELS.size()
	var nxt: Dictionary = cur if maxed else Defs.CORE_LEVELS[lvl]
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_box(UiStyle.PANEL_BORDER))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	card.add_child(box)
	var name := Label.new()
	name.text = "Acampamento  nível %d%s" % [lvl, " (máximo)" if maxed else "  →  %d" % (lvl + 1)]
	name.add_theme_font_size_override("font_size", 17)
	box.add_child(name)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 4)
	line.add_child(_building_icon(Defs.Building.NUCLEO, 30.0))
	line.add_child(_small("Estoque %d de cada · vida %d" % [cur["cap"], cur["hp"]], UiStyle.TEXT))
	if not maxed:
		line.add_child(_small("  →  %d · %d" % [nxt["cap"], nxt["hp"]], DONE_COLOR))
	box.add_child(line)
	if not maxed:
		var foot := HBoxContainer.new()
		box.add_child(foot)
		var costs := HFlowContainer.new()
		costs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		costs.add_theme_constant_override("h_separation", 6)
		foot.add_child(costs)
		for item: int in nxt["cost"]:
			var pair := HBoxContainer.new()
			pair.add_child(_item_icon(item, 22.0))
			var l := _small("", UiStyle.TEXT)
			pair.add_child(l)
			costs.add_child(pair)
			_core_costs.append([l, item, nxt["cost"][item]])
		_core_btn = Button.new()
		_core_btn.text = "Melhorar"
		_core_btn.custom_minimum_size = Vector2(96, 0)
		_core_btn.pressed.connect(func() -> void:
			if Game.submit_command(Commands.upgrade_core()):
				Sfx.play("levelup")
				Game.notify("Acampamento melhorado: nível %d!" % Defs.core_level(), Color("7fe0ff"))
				researched.emit())
		foot.add_child(_core_btn)
	return card


## Atualiza os números do custo e os botões (sem recriar nada).
func refresh() -> void:
	for tech: String in _costs:
		var all_ok := true
		for c: Array in _costs[tech]:
			var have: int = Game.sim.storage.get(c[1], 0)
			var l: Label = c[0]
			l.text = "%d/%d" % [mini(have, 9999), c[2]]
			var ok: bool = have >= c[2] or Game.creative
			l.add_theme_color_override("font_color", UiStyle.TEXT if ok else Color("ff7a6a"))
			all_ok = all_ok and ok
		var btn: Button = _buttons.get(tech)
		if btn and btn.text == "Pesquisar":
			btn.disabled = not all_ok
	if _core_btn:
		var all_ok := true
		for c: Array in _core_costs:
			var have: int = Game.sim.storage.get(c[1], 0)
			var l: Label = c[0]
			l.text = "%d/%d" % [mini(have, 9999), c[2]]
			var ok: bool = have >= c[2] or Game.creative
			l.add_theme_color_override("font_color", UiStyle.TEXT if ok else Color("ff7a6a"))
			all_ok = all_ok and ok
		_core_btn.disabled = not all_ok


# --- Peças ----------------------------------------------------------------------

func _small(text: String, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", col)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


func _item_icon(item: int, s: float) -> TextureRect:
	var ic := TextureRect.new()
	ic.texture = UiStyle.item_icon(item)
	ic.custom_minimum_size = Vector2(s, s)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.tooltip_text = Defs.item_name(item)
	ic.mouse_filter = Control.MOUSE_FILTER_PASS
	return ic


func _building_icon(type: int, s: float) -> Control:
	var c := BuildingIcon.new()
	c.type = type
	c.custom_minimum_size = Vector2(s, s)
	c.tooltip_text = Defs.BUILDING_INFO[type]["name"]
	return c


func _flow_row(f: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	for tok in f:
		if tok is String:
			row.add_child(_small("→" if tok == ">" else "+", READY_COLOR))
		elif tok[0] == "i":
			row.add_child(_item_icon(tok[1], 28.0))
		elif tok[0] == "b":
			row.add_child(_building_icon(tok[1], 34.0))
		else:
			var l := _small(tok[1], UiStyle.TEXT)
			l.add_theme_font_size_override("font_size", 11)
			row.add_child(l)
	return row


# --- Linhas entre os cartões ---------------------------------------------------------

func _draw() -> void:
	var done: Dictionary = Game.world_state.get("research", {})
	for tech: String in Defs.TECHS:
		var to: Control = _cards.get(tech)
		if to == null:
			continue
		for n: String in Defs.TECHS[tech]["needs"]:
			var from: Control = _cards.get(n)
			if from == null:
				continue
			var a := from.position + Vector2(from.size.x, from.size.y * 0.5)
			var b := to.position + Vector2(0, to.size.y * 0.5)
			var col := DONE_COLOR if done.has(n) else Color(0.55, 0.5, 0.6, 0.8)
			var pts := PackedVector2Array()
			var mid := (a.x + b.x) * 0.5
			for i in 25:
				var t := i / 24.0
				# curva em "S" (Bézier cúbica)
				var p0 := a
				var p1 := Vector2(mid, a.y)
				var p2 := Vector2(mid, b.y)
				var p3 := b
				var u := 1.0 - t
				pts.append(u * u * u * p0 + 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t * p3)
			draw_polyline(pts, Color(0, 0, 0, 0.4), 5.0, true)
			draw_polyline(pts, col, 2.5, true)
			draw_colored_polygon(PackedVector2Array([b, b + Vector2(-9, -5), b + Vector2(-9, 5)]), col)


## Miniatura de uma construção (a arte do jogo, encaixada no quadrado).
class BuildingIcon extends Control:
	var type := 0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _draw() -> void:
		var info: Dictionary = Defs.BUILDING_INFO[type]
		var n: int = info["size"]
		var s := size.y
		var sh := BuildingRenderer.sheet(type)
		if sh:
			var k := float(sh.detail)
			var sc := minf(s / (sh.frame_h / k), s / (sh.frame_w / k))
			draw_set_transform(Vector2(size.x * 0.5, s - 1), 0.0, Vector2(sc, sc))
			BuildingRenderer.draw_sheet(self, sh, 0, -BuildingRenderer.iso(Vector2(n, n) * 0.5), n)
		else:
			var sc := s / (34.0 * n + 6.0)
			draw_set_transform(Vector2(size.x * 0.5, s * 0.55), 0.0, Vector2(sc, sc))
			BuildingRenderer.draw_type(self, type, Vector2(0, n * 3.0), 0, 0.0)
		draw_set_transform(Vector2.ZERO)
