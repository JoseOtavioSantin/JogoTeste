class_name BossBar
extends Control
## Barra de vida do chefe no topo da tela (só durante a luta).
## main.gd cria e passa o DungeonView (que sabe qual chefe está lutando).

var dungeon_view: DungeonView
var _shown := 0.0 ## vida mostrada (desce devagar: dá para ver o tamanho do golpe)
var _fade := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(520, 44)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	var boss := dungeon_view.active_boss() if dungeon_view else null
	_fade = move_toward(_fade, 1.0 if boss else 0.0, delta * 3.0)
	visible = _fade > 0.0
	if boss:
		var k := float(boss.hp) / float(boss.max_hp)
		_shown = k if _shown < k else move_toward(_shown, k, delta * 0.5)
		set_meta("name", boss.boss_name)
		set_meta("hp", k)
		set_meta("rage", boss.enraged)
	modulate.a = _fade
	position = Vector2((get_viewport().get_visible_rect().size.x - size.x) / 2.0, 64)
	queue_redraw()


func _draw() -> void:
	if not has_meta("hp"):
		return
	var w := size.x
	var k: float = get_meta("hp")
	var font := ThemeDB.fallback_font
	var title: String = get_meta("name")
	var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	draw_string_outline(font, Vector2((w - tw) / 2.0, 14), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, 0.9))
	draw_string(font, Vector2((w - tw) / 2.0, 14), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ff7a5a") if get_meta("rage") else Color("f0c860"))
	var r := Rect2(0, 22, w, 14)
	draw_rect(r.grow(2), Color(0, 0, 0, 0.75))
	draw_rect(Rect2(r.position, Vector2(w * _shown, r.size.y)), Color("f0e0a0"))
	draw_rect(Rect2(r.position, Vector2(w * k, r.size.y)), Color("c0303a"))
	draw_rect(Rect2(r.position, Vector2(w * k, 4)), Color(1, 1, 1, 0.18))
	draw_rect(r.grow(2), Color("6a5a3a"), false, 1.5)
