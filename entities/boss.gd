class_name Boss
extends Creature
## Chefe de masmorra. Fica dormindo na sala dele até o jogador chegar perto;
## aí ruge e luta, escolhendo ataques da sua lista. Com menos da metade da
## vida fica furioso (mais rápido). Se o jogador fugir da sala, ele volta e
## se cura. Morrendo: tesouro no chão, troféu, muito XP e o portal abre.
##
## Ataques:
##  melee    -> prepara e golpeia na frente
##  slam     -> círculo avisado em volta dele
##  rain     -> vários círculos avisados em volta do jogador
##  fan      -> leque de tiros na direção do jogador
##  ring     -> tiros em todas as direções
##  summon   -> chama ajudantes
##  charge   -> investida em linha reta
##  teleport -> some e aparece perto do jogador
## Arte: assets/bosses/<sprite> (linhas = direção, colunas = quadros do golpe).

const BOSSES := {
	"rei_esqueleto": {"hp": 520, "speed": 1.6, "damage": 15, "xp": 160,
		"attacks": ["melee", "melee", "summon", "slam", "charge"], "minion": Defs.Creature.ESQUELETO, "color": Color("c8f0ff")},
	"golem_cristal": {"hp": 820, "speed": 1.1, "damage": 20, "xp": 230,
		"attacks": ["melee", "slam", "fan", "rain", "melee"], "color": Color("c98cff")},
	"ent_anciao": {"hp": 950, "speed": 0.9, "damage": 20, "xp": 300,
		"attacks": ["melee", "rain", "rain", "summon", "fan"], "minion": Defs.Creature.ESPIRITO, "color": Color("9ad84a")},
	"yeti": {"hp": 1150, "speed": 1.7, "damage": 26, "xp": 380,
		"attacks": ["melee", "charge", "rain", "slam", "melee"], "minion": Defs.Creature.LOBO_GELO, "color": Color("aee8ff")},
	"demonio_forja": {"hp": 1350, "speed": 1.5, "damage": 28, "xp": 460,
		"attacks": ["melee", "ring", "fan", "slam", "rain", "summon"], "minion": Defs.Creature.DIABRETE, "color": Color("ff8a3a")},
	"lich": {"hp": 1550, "speed": 1.2, "damage": 26, "xp": 560,
		"attacks": ["ring", "fan", "teleport", "summon", "rain", "fan"], "minion": Defs.Creature.ESPECTRO, "color": Color("c08aff")},
}
const WAKE_DIST := 9.0 ## acorda quando o jogador chega a esta distância
const LEASH := 20.0 ## longe assim da sala: desiste e se cura
const MAX_MINIONS := 5

var dungeon: Dictionary
var boss_name := ""
var sprite := ""
var data: Dictionary
var awake := false
var enraged := false

var _cd := 1.5 ## tempo até o próximo ataque
var _attack := "" ## ataque em andamento
var _atk_t := 0.0 ## tempo dentro do ataque
var _charge_dir := Vector2.ZERO
var _charge_hit := false
var _minions: Array[Creature] = []
var _vanish := 0.0 ## teleporte: 1 = invisível
var _idle_t := 0.0


func setup_boss(d: Dictionary, theme: Dictionary, tile: Vector2i) -> void:
	dungeon = d
	boss_name = theme["boss_name"]
	sprite = theme["boss"]
	data = BOSSES.get(sprite, BOSSES["rei_esqueleto"])
	body_type = {"rei_esqueleto": "osso", "golem_cristal": "cristal", "ent_anciao": "madeira", "yeti": "gelo",
		"demonio_forja": "fogo", "lich": "espirito"}.get(sprite, "")
	level = int(d["level"])
	# Masmorras além do nível do tema (castelos bem longe): chefe mais forte.
	var extra := maxf(0.0, level - (int(d["theme"]) + 1))
	max_hp = int(data["hp"] * (1.0 + 0.35 * extra))
	hp = max_hp
	info = {"name": boss_name, "biome": Defs.Biome.MASMORRA, "grounds": [], "hostile": true,
		"hp": max_hp, "speed": data["speed"], "run_speed": data["speed"], "xp": data["xp"],
		"height": 48, "sprite": "", "color": data["color"]}
	grid_pos = Vector2(tile)
	home = grid_pos
	_rng.seed = hash([d["id"], "chefe"])
	on_death = _on_boss_death


func _ready() -> void:
	super()
	add_to_group("bosses")
	var path := "res://assets/bosses/" + sprite
	if ResourceLoader.exists(path + ".png"):
		_sheet = CharacterSheet.get_cached(path)
		info["height"] = _sheet.frame_h / float(_sheet.detail)


func hit_radius() -> float:
	return 1.1


func _dmg_boss(mult := 1.0) -> int:
	var extra := maxf(0.0, level - (int(dungeon["theme"]) + 1))
	return int(round(data["damage"] * mult * (1.0 + 0.25 * extra)))


## Chefe quase não é empurrado.
func take_hit(dmg: int, from: Vector2, knock: float, attacker: PlayerState) -> void:
	if _vanish > 0.5:
		return
	if puppet:
		super(dmg, from, knock, attacker)
		return
	if not awake:
		_wake()
	super(dmg, from, knock * 0.08, attacker)
	_state = State.CACANDO
	if not enraged and hp > 0 and hp < max_hp / 2:
		enraged = true
		Game.notify("%s está furioso!" % boss_name, Color("ff7a5a"))
		Sfx.play_at("roar", position, 0.0, 1.2)
		Game.shake(6.0)


func _wake() -> void:
	awake = true
	_cd = 1.2
	Game.notify(boss_name, Color("f0c860"))
	Sfx.play_at("roar", position)
	Game.shake(8.0)


func _on_boss_death() -> void:
	DungeonState.mark_boss_dead(dungeon["id"])
	Drops.spawn(grid_pos, Loot.boss(level, int(dungeon["theme"]), hash([Game.world_seed, dungeon["id"], DungeonState.clears(dungeon["id"])])))
	Game.notify("%s foi derrotado!  O portal se abriu." % boss_name, Color("8fe06a"))
	Sfx.play("levelup")
	Sfx.play_at("portal", position)
	Game.shake(10.0)
	for m in _minions:
		if is_instance_valid(m) and not m.is_dead():
			m.take_hit(9999, grid_pos, 0.0, null)


func _physics_process(delta: float) -> void:
	_flash = maxf(_flash - delta * 5.0, 0.0)
	_slow_t = maxf(_slow_t - delta, 0.0)
	_stun_t = maxf(_stun_t - delta, 0.0)
	_idle_t += delta
	if _dead:
		_death_t += delta
		modulate.a = maxf(1.0 - _death_t / 1.5, 0.0)
		if _death_t >= 1.5:
			queue_free()
		queue_redraw()
		return
	if puppet:
		_puppet_step(delta)
		modulate.a = minf(modulate.a, 1.0 - _vanish)
		return
	if _poison_t > 0.0:
		_poison_t -= delta
		_poison_acc += _poison_dps * delta
		if _poison_acc >= 1.0:
			var pd := int(_poison_acc)
			_poison_acc -= pd
			take_hit(pd, grid_pos, 0.0, _poison_by)
	var target := _nearest_player_node()
	var player: PlayerState = target.state if target else null
	var dist := INF if player == null else player.grid_pos.distance_to(grid_pos)
	visible = Game.chunks.reveal_all or Game.is_revealed(Vector2i(grid_pos.round()))
	modulate.a = 1.0 - _vanish

	if not awake:
		if dist < WAKE_DIST:
			_wake()
		position = Game.grid_to_world(grid_pos)
		queue_redraw()
		return
	# Jogador fugiu (ou morreu e voltou ao acampamento): volta e se cura.
	if player == null or dist > LEASH or player.dungeon_id != dungeon["id"]:
		_reset()
		return

	var speed: float = data["speed"] * (1.3 if enraged else 1.0) * (0.4 if _slow_t > 0.0 else 1.0)
	if _stun_t > 0.0:
		_attack = ""
	elif _attack != "":
		_run_attack(delta, player, target)
	else:
		_cd -= delta
		var to := player.grid_pos - grid_pos
		_face_grid(to)
		if _cd <= 0.0:
			_start_attack(player)
		elif dist > 1.8:
			_moving = true
			_move(to.normalized() * speed * delta)
			_walk_time += delta
		else:
			_moving = false
	position = Game.grid_to_world(grid_pos)
	queue_redraw()


func _reset() -> void:
	awake = false
	enraged = false
	_attack = ""
	_vanish = 0.0
	hp = max_hp
	grid_pos = home
	_moving = false
	position = Game.grid_to_world(grid_pos)
	for m in _minions:
		if is_instance_valid(m):
			m.queue_free()
	_minions.clear()


func _start_attack(player: PlayerState) -> void:
	var list: Array = data["attacks"]
	_attack = list[_rng.randi() % list.size()]
	if _attack == "summon":
		_minions = _minions.filter(func(m: Creature) -> bool: return is_instance_valid(m) and not m.is_dead())
		if not data.has("minion") or _minions.size() >= MAX_MINIONS:
			_attack = "melee"
	if _attack == "melee" and player.grid_pos.distance_to(grid_pos) > 3.0:
		_attack = "charge" if list.has("charge") else ("fan" if list.has("fan") else "rain")
	_atk_t = 0.0
	_charge_dir = (player.grid_pos - grid_pos).normalized()
	_charge_hit = false
	_moving = false


## Andamento de um ataque. Cada um tem preparo (o jogador vê vindo) e efeito.
func _run_attack(delta: float, player: PlayerState, target: Player) -> void:
	var prev := _atk_t
	_atk_t += delta * (1.25 if enraged else 1.0)
	var t := _atk_t
	var proj_col: Color = data["color"]
	match _attack:
		"melee":
			_face_grid(player.grid_pos - grid_pos)
			if prev < 0.55 and t >= 0.55:
				var to := player.grid_pos - grid_pos
				if to.length() <= 2.4:
					target.combat.hurt(_dmg_boss(), grid_pos)
				CombatFx.spawn(get_parent(), position + Vector2(0, -14), CombatFx.Kind.SLASH, proj_col, 46.0, BuildingRenderer.iso(to).angle(), PI * 0.8)
				Sfx.play_at("swing", position, 0.0, 0.6)
			if t >= 0.9:
				_end_attack(0.8)
		"slam":
			if prev == 0.0:
				Hazard.spawn(get_parent(), grid_pos, 3.2, 1.0, _dmg_boss(1.2), proj_col)
			if prev < 1.0 and t >= 1.0:
				Game.shake(6.0)
			if t >= 1.3:
				_end_attack(1.2)
		"rain":
			if prev == 0.0:
				var n := 5 if enraged else 3
				for i in n:
					var off := Vector2(_rng.randf_range(-2.5, 2.5), _rng.randf_range(-2.5, 2.5)) if i > 0 else Vector2.ZERO
					Hazard.spawn(get_parent(), player.grid_pos + off, 1.3, 1.1 + i * 0.15, _dmg_boss(0.9), proj_col)
			if t >= 1.0:
				_end_attack(1.4)
		"fan":
			_face_grid(player.grid_pos - grid_pos)
			if prev < 0.5 and t >= 0.5:
				_fire(player.grid_pos - grid_pos, 7 if enraged else 5, 70.0, proj_col)
			if t >= 0.9:
				_end_attack(1.2)
		"ring":
			if prev < 0.6 and t >= 0.6:
				_fire(Vector2.RIGHT, 16 if enraged else 12, 360.0, proj_col)
			if t >= 1.0:
				_end_attack(1.5)
		"summon":
			if prev == 0.0:
				Sfx.play_at("roar", position, -6.0, 1.4)
				for i in (3 if enraged else 2):
					var spot := grid_pos + Vector2(_rng.randf_range(-3, 3), _rng.randf_range(-3, 3))
					if Game.chunks.get_walk_level(Vector2i(spot.round())) != 0:
						spot = grid_pos
					var m := Creature.new()
					m.setup(data["minion"], Vector2i(spot.round()), _rng.randi(), level)
					m.home = spot
					get_parent().add_child(m)
					m._state = State.CACANDO
					_minions.append(m)
					CombatFx.spawn(get_parent(), Game.grid_to_world(spot), CombatFx.Kind.RING, proj_col, 18.0)
			if t >= 0.8:
				_end_attack(2.0)
		"charge":
			if t < 0.6:
				_charge_dir = (player.grid_pos - grid_pos).normalized()
				_face_grid(_charge_dir)
			elif t < 1.25:
				var before := grid_pos
				_move(_charge_dir * 11.0 * delta)
				_moving = true
				_walk_time += delta * 2.0
				if not _charge_hit and player.grid_pos.distance_to(grid_pos) <= 1.4:
					_charge_hit = true
					target.combat.hurt(_dmg_boss(1.3), grid_pos)
					Game.shake(5.0)
				if grid_pos.distance_squared_to(before) < 0.00001:
					_atk_t = 1.25 # bateu na parede
					Game.shake(4.0)
			else:
				_moving = false
				_end_attack(1.4)
		"teleport":
			_vanish = clampf(t / 0.4, 0.0, 1.0) if t < 0.6 else clampf(1.0 - (t - 0.6) / 0.3, 0.0, 1.0)
			if prev < 0.6 and t >= 0.6:
				var a := _rng.randf() * TAU
				var spot := player.grid_pos + Vector2(cos(a), sin(a)) * 3.0
				if Game.chunks.get_walk_level(Vector2i(spot.round())) == 0:
					grid_pos = spot
				Sfx.play_at("portal", position, -4.0, 1.5)
			if t >= 0.95:
				_vanish = 0.0
				_end_attack(0.6)


func _end_attack(rest: float) -> void:
	_attack = ""
	_cd = rest * (0.65 if enraged else 1.0) + _rng.randf_range(0.2, 0.8)


func _fire(aim: Vector2, count: int, spread: float, col: Color) -> void:
	aim = aim.normalized() if aim.length_squared() > 0.0 else Vector2.RIGHT
	for i in count:
		var a := deg_to_rad(lerpf(-spread / 2.0, spread / 2.0, i / float(maxi(count - 1, 1)))) if spread < 360.0 else TAU * i / count
		var p := Projectile.new()
		p.hostile = true
		p.kind = Projectile.Kind.ORB
		p.grid_pos = grid_pos + aim.rotated(a) * 0.8
		p.dir = aim.rotated(a)
		p.speed = 6.5
		p.max_range = 12.0
		p.damage = _dmg_boss(0.6)
		p.color = col
		get_parent().add_child(p)
	Sfx.play_at("magic", position, 0.0, 0.7)


# ===========================================================================
#  Desenho
# ===========================================================================

func _draw() -> void:
	var h: float = info["height"]
	_ellipse(Vector2.ZERO, 18.0, 6.5, Color(0, 0, 0, 0.4))
	# Investida: linha avisando o caminho.
	if _attack == "charge" and _atk_t < 0.6:
		var s := BuildingRenderer.iso(_charge_dir).normalized()
		draw_line(Vector2.ZERO, s * 140.0, Color(1, 0.3, 0.2, 0.35 * (_atk_t / 0.6)), 10.0)
	var breathe := 1.0 + sin(_idle_t * 2.0) * 0.015
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, breathe))
	var col := 3 # parado: pose de guarda
	if _attack != "" and _attack != "teleport":
		col = mini(int(_atk_t / 0.9 * 4.0), 3)
	elif _moving:
		col = 3
	var tint := Color.WHITE
	if enraged:
		tint = Color(1.25, 0.8, 0.8)
	if _slow_t > 0.0:
		tint = Color(0.7, 0.9, 1.3)
	if _sheet:
		var bob := Vector2(0, -absf(sin(_walk_time * 7.0)) * 2.0) if _moving else Vector2.ZERO
		draw_set_transform(bob, 0.0, Vector2(1.0, breathe))
		_sheet.draw_frame(self, _sprite_row(), col, tint)
		if _flash > 0.0:
			_sheet.draw_frame(self, _sprite_row(), col, Color(3, 3, 3, _flash * 0.6))
	else:
		draw_rect(Rect2(-12, -h, 24, h), Color(info["color"]) * tint)
	draw_set_transform(Vector2.ZERO)
	if _stun_t > 0.0:
		var tt := Time.get_ticks_msec() * 0.006
		for i in 3:
			var a := tt + i * TAU / 3.0
			draw_circle(Vector2(cos(a) * 9.0, -h - 4 + sin(a) * 3.0), 1.8, Color("ffe070"))
	if not awake:
		var font := ThemeDB.fallback_font
		var w := font.get_string_size(boss_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
		draw_string_outline(font, Vector2(-w / 2.0, -h - 6.0), boss_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(-w / 2.0, -h - 6.0), boss_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("f0c060"))


# --- Rede -------------------------------------------------------------------

func net_state() -> Array:
	var a := super()
	a.append_array(["B", dungeon["id"], awake, enraged, _vanish])
	return a


func net_apply(a: Array) -> void:
	super(a)
	if a.size() < 13:
		return
	if a[10] and not awake:
		_wake()
	if a[11] and not enraged:
		enraged = true
		Game.notify("%s está furioso!" % boss_name, Color("ff7a5a"))
		Sfx.play_at("roar", position, 0.0, 1.2)
	_vanish = a[12]


func net_die() -> void:
	if _dead:
		return
	super()
	Game.notify("%s foi derrotado!  O portal se abriu." % boss_name, Color("8fe06a"))
	Sfx.play("levelup")
	Game.shake(10.0)
