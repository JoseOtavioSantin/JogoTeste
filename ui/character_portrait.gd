class_name CharacterPortrait
extends Control
## Retrato do personagem (quadro "parado, de frente" da sprite sheet) num
## quadro com fundo. Usado na HUD (pequeno), no inventário (grande) e na
## criação do personagem. crop_head = mostra só cabeça e ombros (HUD).
## Sexo e cor da roupa: os do jogador local, ou os definidos em sex/outfit
## (tela de criação).

var pixel_scale := 2.0
var crop_head := false
var sex := "" ## "" = do jogador local
var outfit := Color(-1, -1, -1) ## negativo = do jogador local
var _fig := Control.new() ## o boneco (com o material que pinta a roupa)
var _applied := Color(-2, -2, -2)


func _init(p_scale := 2.0, p_crop_head := false) -> void:
	pixel_scale = p_scale
	crop_head = p_crop_head
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var sheet := CharacterSheet.get_default()
	var k := float(sheet.detail) if sheet else 1.0 # imagem tem k pixels por pixel do mundo
	var fw := sheet.frame_w / k if sheet else 16.0
	var fh := sheet.frame_h / k if sheet else 28.0
	var h := fh * (0.55 if crop_head else 1.0)
	custom_minimum_size = Vector2(fw + 6, h + 6) * pixel_scale
	_fig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fig.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_fig.clip_contents = true
	_fig.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fig.draw.connect(_draw_figure)
	add_child(_fig)


func _process(_delta: float) -> void:
	var col := _outfit()
	if not col.is_equal_approx(_applied):
		_applied = col
		_fig.material = CharacterSheet.outfit_material(col)
	_fig.queue_redraw()


func _sex() -> String:
	if sex != "":
		return sex
	var p := Game.local_player()
	return p.sex if p else "m"


func _outfit() -> Color:
	if outfit.r >= 0.0:
		return outfit
	var p := Game.local_player()
	return p.color if p else CharacterSheet.OUTFIT_COLORS[0]


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.22, 0.2, 0.28))
	# leve degradê: fundo mais claro em cima
	draw_rect(Rect2(0, 0, size.x, size.y * 0.5), Color(1, 1, 1, 0.05))
	draw_rect(r.grow(-1), UiStyle.PANEL_BORDER, false, 2.0)


func _draw_figure() -> void:
	var s := _sex()
	var sheet := CharacterSheet.get_default(s)
	if sheet == null:
		return
	var k := float(sheet.detail)
	var src := Rect2(0, 0, sheet.frame_w, sheet.frame_h * (0.55 if crop_head else 1.0))
	var dst_size := src.size / k * pixel_scale
	var dst := Rect2(Vector2((size.x - dst_size.x) / 2.0, size.y - dst_size.y - (0.0 if crop_head else 3.0 * pixel_scale)), dst_size)
	var long_hair := s == "f" and not CharacterSheet.has_female_art()
	var feet := Vector2(dst.position.x + sheet.anchor.x / k * pixel_scale, dst.position.y + (sheet.anchor.y / k - 1.0) * pixel_scale)
	if long_hair: # pés do boneco (mesma conta de CharacterSheet.draw_frame), na escala do retrato
		_fig.draw_set_transform(feet, 0.0, Vector2(pixel_scale, pixel_scale))
		CharacterSheet.draw_long_hair(_fig, 0, true)
		_fig.draw_set_transform(Vector2.ZERO)
	_fig.draw_texture_rect_region(sheet.texture, dst, src)
