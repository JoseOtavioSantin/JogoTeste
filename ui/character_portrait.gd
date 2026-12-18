class_name CharacterPortrait
extends Control
## Retrato do personagem (quadro "parado, de frente" da sprite sheet) num
## quadro com fundo. Usado na HUD (pequeno) e no inventário (grande).
## crop_head = mostra só a parte de cima (cabeça e ombros), bom para a HUD.

var pixel_scale := 2.0
var crop_head := false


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


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.22, 0.2, 0.28))
	# leve degradê: fundo mais claro em cima
	draw_rect(Rect2(0, 0, size.x, size.y * 0.5), Color(1, 1, 1, 0.05))
	var sheet := CharacterSheet.get_default()
	if sheet:
		var src := Rect2(0, 0, sheet.frame_w, sheet.frame_h * (0.55 if crop_head else 1.0))
		var dst_size := src.size / float(sheet.detail) * pixel_scale
		var dst := Rect2(Vector2((size.x - dst_size.x) / 2.0, size.y - dst_size.y - (0.0 if crop_head else 3.0 * pixel_scale)), dst_size)
		draw_texture_rect_region(sheet.texture, dst, src)
	draw_rect(r.grow(-1), UiStyle.PANEL_BORDER, false, 2.0)
