class_name CardBackStrip
extends Control

const GameFontsScript: GDScript = preload("res://scripts/game_fonts.gd")
const CardUIScript: GDScript = preload("res://scripts/card_ui.gd")

## Displays hidden opponent card count as slanted Persona-style card backs.
## Uses res://assets/cards/card_back.webp (fallback .png, fallback procedural vector).
## Completely hides opponent card names, costs, and types.

var card_count: int = 4
var accent_color: Color = Color("#e60012")
var _bob_phase: float = 0.0
var _back_tex: Texture2D = null


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_back_tex = CardUIScript.load_card_back_texture()


func set_count(p_count: int, p_accent: Color) -> void:
	card_count = maxi(0, p_count)
	accent_color = p_accent
	if _back_tex == null:
		_back_tex = CardUIScript.load_card_back_texture()
	queue_redraw()


func _process(delta: float) -> void:
	_bob_phase += delta * 2.5
	queue_redraw()


func _draw() -> void:
	if card_count <= 0:
		var font_e: Font = GameFontsScript.get_display_font()
		draw_string(font_e, Vector2(4.0, 26.0), "KHÔNG CÒN BÀI", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#8b8698"))
		return

	var card_w: float = 34.0
	var card_h: float = 48.0
	var spacing: float = 38.0
	var font: Font = GameFontsScript.get_display_font()
	var shown: int = mini(card_count, 7)

	for i: int in range(shown):
		var bx: float = 6.0 + float(i) * spacing
		var by: float = 4.0 + sin(_bob_phase + float(i) * 0.7) * 1.6
		var poly: PackedVector2Array = PackedVector2Array([
			Vector2(bx + 5.0, by),
			Vector2(bx + card_w + 5.0, by),
			Vector2(bx + card_w, by + card_h),
			Vector2(bx, by + card_h),
		])
		var shad: PackedVector2Array = PackedVector2Array([
			poly[0] + Vector2(3.0, 3.0),
			poly[1] + Vector2(3.0, 3.0),
			poly[2] + Vector2(3.0, 3.0),
			poly[3] + Vector2(3.0, 3.0),
		])
		draw_colored_polygon(shad, Color("#050507"))
		draw_colored_polygon(poly, Color("#0d0d0d"))
		if _back_tex != null:
			var back_rect: Rect2 = Rect2(bx + 2.0, by + 2.0, card_w - 1.0, card_h - 4.0)
			var src_rect: Rect2 = CardUIScript.compute_cropped_cover_src_rect(_back_tex, back_rect.size, 0.0, 0.0)
			draw_texture_rect_region(_back_tex, back_rect, src_rect)
			var cl_img: PackedVector2Array = PackedVector2Array(poly)
			cl_img.append(poly[0])
			draw_polyline(cl_img, accent_color, 1.8, true)
			draw_polyline(cl_img, Color("#ffffff"), 1.0, true)
		else:
			# Inner diagonal accent stripe fallback
			var inner: PackedVector2Array = PackedVector2Array([
				poly[0] + Vector2(4.0, 5.0),
				poly[1] + Vector2(-4.0, 5.0),
				poly[2] + Vector2(-4.0, -5.0),
				poly[3] + Vector2(4.0, -5.0),
			])
			draw_colored_polygon(inner, Color(accent_color.r, accent_color.g, accent_color.b, 0.24))
			var slash: PackedVector2Array = PackedVector2Array([
				Vector2(bx + 12.0, by + 6.0),
				Vector2(bx + 26.0, by + 6.0),
				Vector2(bx + 14.0, by + card_h - 6.0),
				Vector2(bx + 6.0, by + card_h - 6.0),
			])
			draw_colored_polygon(slash, accent_color)
			var cl: PackedVector2Array = PackedVector2Array(poly)
			cl.append(poly[0])
			draw_polyline(cl, Color("#ffffff"), 2.0, true)
			draw_string(font, Vector2(bx + 14.0, by + 30.0), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#ffffff"))
