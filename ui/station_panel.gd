class_name StationPanel
extends CanvasLayer
## Telas das máquinas e da pesquisa:
##  - E perto da bancada: receitas (custo da mochila + acampamento);
##  - E perto de um baú construído: abre o depósito (ChestPanel); perto de um filtro: o item da
##    mão vira o filtro (mão vazia limpa);
##  - T: árvore de pesquisa (gasta do acampamento).
## Mostra "E: ..." em cima da barra rápida quando há algo perto.

const REACH := 3.0

var state: PlayerState
var _root := Control.new()
var _title := Label.new()
var _sub := Label.new()
var _list := VBoxContainer.new()
var _mode := "" ## "craft" ou "research"
var _hint_panel := PanelContainer.new()
var _hint := Label.new()
var _near: Building
var _near_other := "" ## "trader" ou "relic" (sem construção)
var _relic := Vector2i.ZERO
var _tp_from: Building ## pedra de teleporte de onde se viaja
var _asm: Assembler ## montadora sendo configurada
var _scroll := ScrollContainer.new()
var _tree: ResearchTree ## árvore de pesquisa (só no modo "research")
var _chest_panel: ChestPanel ## tela do baú (depósito)


func _ready() -> void:
	layer = 11
	_chest_panel = ChestPanel.new()
	_chest_panel.state = state
	add_child(_chest_panel)
	var base := Control.new()
	base.theme = UiStyle.theme()
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	_hint_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_panel.position.y -= 112
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_panel.visible = false
	_hint.add_theme_font_size_override("font_size", 13)
	_hint_panel.add_child(_hint)
	base.add_child(_hint_panel)

	_root.theme = UiStyle.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			close())
	_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel_box(16))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	box.add_child(_title)
	_sub.add_theme_font_size_override("font_size", 12)
	_sub.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	box.add_child(_sub)
	var scroll := _scroll
	scroll.custom_minimum_size = Vector2(640, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	var foot := Label.new()
	foot.text = "Esc: fechar"
	foot.add_theme_font_size_override("font_size", 12)
	foot.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	box.add_child(foot)
	Game.sim.storage_changed.connect(_on_storage)
	state.inventory_changed.connect(_on_storage)


func is_open() -> bool:
	return _root.visible


func open(mode: String) -> void:
	_mode = mode
	_root.visible = true
	Game.ui_blocking = true
	Sfx.play("ui")
	_rebuild()


func close() -> void:
	if _root.visible:
		_root.visible = false
		Game.ui_blocking = false
		Sfx.play("ui_back")


func _process(_delta: float) -> void:
	_near = null
	if _root.visible or Game.ui_blocking or Game.sim == null or state.dungeon_id != "":
		_hint_panel.visible = false
		return
	_near_other = ""
	var best := REACH
	for b: Building in Game.sim.buildings.values():
		if b.type in [Defs.Building.BANCADA, Defs.Building.BAU, Defs.Building.FILTRO, Defs.Building.TELEPORTE, Defs.Building.MONTADORA]:
			var d: float = state.grid_pos.distance_to(b.grid_center()) - b.size * 0.5
			if d < best:
				best = d
				_near = b
	if state.grid_pos.distance_to(Trader.spot()) < best:
		_near = null
		_near_other = "trader"
		best = state.grid_pos.distance_to(Trader.spot())
	var me := Vector2i(state.grid_pos.round())
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if Game.chunks.get_feature(me + Vector2i(dx, dy)) == Defs.Feature.RELICARIO:
				_near = null
				_near_other = "relic"
				_relic = me + Vector2i(dx, dy)
	_hint_panel.visible = _near != null or _near_other != ""
	if _near_other == "trader":
		_hint.text = "E: trocar com o mascate"
		_hint_panel.reset_size()
	elif _near_other == "relic":
		_hint.text = "E: abrir o relicário"
		_hint_panel.reset_size()
	elif _near:
		match _near.type:
			Defs.Building.TELEPORTE: _hint.text = "E: viajar (pedra de teleporte)"
			Defs.Building.BANCADA: _hint.text = "E: bancada do ferreiro"
			Defs.Building.MONTADORA: _hint.text = _asm_hint(_near)
			Defs.Building.BAU: _hint.text = "E: abrir o baú (%d itens)" % _near.total()
			Defs.Building.FILTRO: _hint.text = "E: filtrar o item da mão"
		_hint_panel.reset_size()


func _unhandled_input(event: InputEvent) -> void:
	if _root.visible:
		if event is InputEventKey and event.pressed and (event.keycode == KEY_ESCAPE or (event.keycode == KEY_T and _mode == "research")):
			close()
			get_viewport().set_input_as_handled()
		return
	if Game.ui_blocking:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T and state.dungeon_id == "":
		open("research")
		get_viewport().set_input_as_handled()
		return
	if _near_other != "" and event.is_action_pressed("interagir"):
		get_viewport().set_input_as_handled()
		if _near_other == "trader":
			open("trade")
		elif Game.submit_command(Commands.open_relic(_relic)):
			Sfx.play("chest")
			Game.notify("Relicário aberto!", Color("f0c860"))
		return
	if _near and event.is_action_pressed("interagir"):
		get_viewport().set_input_as_handled()
		match _near.type:
			Defs.Building.TELEPORTE:
				_tp_from = _near
				open("teleport")
			Defs.Building.BANCADA:
				open("craft")
			Defs.Building.MONTADORA:
				_asm = _near
				open("assembler")
			Defs.Building.BAU:
				_chest_panel.open(_near)
			Defs.Building.FILTRO:
				var item := state.slot_item[state.selected_slot]
				if Game.submit_command(Commands.set_filter(_near.origin, item)):
					Sfx.play("ui")
					Game.notify("Filtro: " + (Defs.item_name(item) if item != Defs.Item.NONE else "nenhum (passa tudo)"), Color("8fd06a"))


func _rebuild() -> void:
	if not _root.visible:
		return
	for c in _list.get_children():
		c.queue_free()
	_tree = null
	var research := _mode == "research"
	_scroll.custom_minimum_size = Vector2(1090, 680) if research else Vector2(640, 440)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if research else ScrollContainer.SCROLL_MODE_DISABLED
	if _mode == "craft":
		_title.text = "Bancada do ferreiro"
		_sub.text = "Usa o que está na mochila e no acampamento. O item feito vai para a mochila."
		for i in Defs.RECIPES.size():
			var r: Dictionary = Defs.RECIPES[i]
			var locked := not Defs.has_tech(r.get("tech", ""))
			var ok := CommandProcessor.can_craft(state, r)
			var row := _row(r["out"], "%s%s" % [Defs.item_name(r["out"]), " x%d" % r["n"] if r["n"] > 1 else ""],
				Defs.ITEM_INFO[r["out"]].get("desc", ""), r["cost"], func(item: int) -> int: return CommandProcessor.available(state, item))
			var btn := Button.new()
			btn.text = ("Pesquisa: " + Defs.TECHS[r["tech"]]["name"]) if locked else "Fazer"
			btn.disabled = not ok
			btn.custom_minimum_size = Vector2(110, 0)
			btn.pressed.connect(func() -> void:
				if Game.submit_command(Commands.craft(i)):
					Sfx.play("craft")
					Game.notify("Feito: " + Defs.item_name(r["out"]), Color("8fd06a")))
			row.add_child(btn)
			_list.add_child(row)
	elif _mode == "assembler":
		_title.text = "Montadora"
		_sub.text = "Escolha o que ela fabrica sozinha. Os ingredientes têm que CHEGAR nela por esteira (ou braço); o pronto sai por uma esteira encostada (leve até a torre ou até o acampamento)."
		var stop := _row(-1, "Parada", "Não fabrica nada.", {}, func(_i: int) -> int: return 0)
		var sbtn := Button.new()
		sbtn.text = "Escolhida" if _asm.recipe < 0 else "Parar"
		sbtn.disabled = _asm.recipe < 0
		sbtn.custom_minimum_size = Vector2(110, 0)
		sbtn.pressed.connect(func() -> void:
			if Game.submit_command(Commands.set_recipe(_asm.origin, -1)):
				Sfx.play("ui")
				_rebuild())
		stop.add_child(sbtn)
		_list.add_child(stop)
		for i in Defs.RECIPES.size():
			var r: Dictionary = Defs.RECIPES[i]
			var locked := not Defs.has_tech(r.get("tech", ""))
			var row := _row(r["out"], "%s%s" % [Defs.item_name(r["out"]), " x%d" % r["n"] if r["n"] > 1 else ""],
				Defs.ITEM_INFO[r["out"]].get("desc", ""), r["cost"], func(item: int) -> int: return Game.sim.storage.get(item, 0))
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(110, 0)
			if _asm.recipe == i:
				btn.text = "Fazendo"
				btn.disabled = true
			elif locked:
				btn.text = "Pesquisa: " + Defs.TECHS[r["tech"]]["name"]
				btn.disabled = true
			else:
				btn.text = "Fazer sempre"
			btn.pressed.connect(func() -> void:
				if Game.submit_command(Commands.set_recipe(_asm.origin, i)):
					Sfx.play("craft")
					Game.notify("Montadora fazendo: " + Defs.item_name(r["out"]), Color("8fd06a"))
					_rebuild())
			row.add_child(btn)
			_list.add_child(row)
	elif _mode == "trade":
		_title.text = "Mascate"
		_sub.text = "Trocas de hoje (mudam todo dia). Paga com a mochila e o acampamento."
		for i: int in Defs.trades_today():
			var r: Dictionary = Defs.TRADE_POOL[i]
			var row := _row(r["out"], "%s%s" % [Defs.item_name(r["out"]), " x%d" % r["n"] if r["n"] > 1 else ""],
				Defs.ITEM_INFO[r["out"]].get("desc", ""), r["cost"], func(item: int) -> int: return CommandProcessor.available(state, item))
			var btn := Button.new()
			btn.text = "Trocar"
			btn.disabled = not CommandProcessor.can_craft(state, r)
			btn.custom_minimum_size = Vector2(110, 0)
			btn.pressed.connect(func() -> void:
				if Game.submit_command(Commands.trade(i)):
					Sfx.play("coin")
					Game.notify("Troca feita: " + Defs.item_name(r["out"]), Color("8fd06a")))
			row.add_child(btn)
			_list.add_child(row)
	elif _mode == "teleport":
		_title.text = "Pedras de teleporte"
		_sub.text = "Escolha para onde ir."
		var any := false
		for b: Building in Game.sim.buildings.values():
			if b.type != Defs.Building.TELEPORTE or b == _tp_from:
				continue
			any = true
			var c := b.grid_center()
			var biome: int = Game.chunks.get_biome(Vector2i(c.round())) if Game.chunks else 0
			var row := _row(-1, "Pedra em %d, %d  (%s)" % [int(c.x), int(c.y), Defs.BIOME_NAMES.get(biome, "?")],
				"A %d tiles daqui." % int(c.distance_to(state.grid_pos)), {}, func(_i: int) -> int: return 0)
			var btn := Button.new()
			btn.text = "Ir"
			btn.custom_minimum_size = Vector2(110, 0)
			var to := b.origin
			btn.pressed.connect(func() -> void:
				if Game.submit_command(Commands.teleport(_tp_from.origin, to)):
					Sfx.play("portal")
					close())
			row.add_child(btn)
			_list.add_child(row)
		if not any:
			var l := Label.new()
			l.text = "Nenhuma outra pedra construída ainda."
			_list.add_child(l)
	else:
		_title.text = "Pesquisa"
		_sub.text = "Gasta do acampamento. Cada pesquisa libera o que aparece nos ícones (passe o mouse para ver o nome)."
		_tree = ResearchTree.new()
		_tree.researched.connect(_rebuild, CONNECT_DEFERRED)
		_list.add_child(_tree)


## Linha: ícone, nome, descrição e custo (vermelho quando falta).
func _asm_hint(m: Assembler) -> String:
	if m.recipe < 0:
		return "E: escolher o que a montadora faz"
	var s := "E: montadora (fazendo: %s)" % Defs.item_name(m.recipe_info()["out"])
	var miss: Array = m.missing()
	if not m.crafting and not miss.is_empty():
		var names := []
		for it: int in miss:
			names.append(Defs.item_name(it))
		s += "  — esperando chegar: " + ", ".join(names)
	return s


func _row(item: int, name_text: String, desc: String, cost: Dictionary, have: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	if item >= 0:
		var icon := TextureRect.new()
		icon.texture = UiStyle.item_icon(item)
		icon.custom_minimum_size = Vector2(36, 36)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		row.add_child(icon)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	row.add_child(col)
	var n := Label.new()
	n.text = name_text
	n.add_theme_font_size_override("font_size", 15)
	col.add_child(n)
	if desc != "":
		var d := Label.new()
		d.text = desc
		d.add_theme_font_size_override("font_size", 11)
		d.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size = Vector2(380, 0)
		col.add_child(d)
	var costs := HBoxContainer.new()
	costs.add_theme_constant_override("separation", 10)
	col.add_child(costs)
	for c in cost:
		var ic := TextureRect.new()
		ic.texture = UiStyle.item_icon(c)
		ic.custom_minimum_size = Vector2(16, 16)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.tooltip_text = Defs.item_name(c)
		costs.add_child(ic)
		var l := Label.new()
		var h: int = have.call(c)
		l.text = "%d/%d" % [mini(h, 9999), cost[c]]
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", UiStyle.TEXT if (h >= cost[c] or Game.creative) else Color("ff7a6a"))
		costs.add_child(l)
	return row


## O estoque muda toda hora (esteiras): na pesquisa só atualiza os números.
func _on_storage() -> void:
	if _mode == "research" and is_instance_valid(_tree):
		_tree.refresh()
	else:
		_rebuild()
