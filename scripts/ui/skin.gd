extends RefCounted
## Shared look of panels, buttons and labels, for the HUD and the menu. Uses the
## frame art from scripts/ui/icons.gd and falls back to flat boxes without it.

const Icons = preload("res://scripts/ui/icons.gd")

const PANEL_COLOR := Color(0.07, 0.08, 0.1, 0.9)
const BORDER_COLOR := Color("6b5a3a")
const DIM_TEXT := Color("9aa3ad")
## Ink on the parchment of the wave list.
const PARCHMENT := Color("d3bf97")
const INK := Color("33261a")
const INK_DIM := Color("75634a")
const INK_ALERT := Color("a3271a")


## Nine-slice style from frame art. `grow` lets a glow spill outside the control.
static func texture_style(texture: Texture2D, slice: int, content: int, grow: int, tint: Color) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.set_texture_margin_all(slice)
	style.set_content_margin_all(content)
	style.set_expand_margin_all(grow)
	style.modulate_color = tint
	return style


## Old paper, for the wave list. Text on it wants INK, not white.
static func parchment_style() -> StyleBox:
	var art := Icons.frame("parchment")
	if art != null:
		return texture_style(art, 24, 14, 0, Color.WHITE)
	var style := StyleBoxFlat.new()
	style.bg_color = PARCHMENT
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	return style


## Dresses an ordinary button in the wide button art, if there is any.
static func style_button(button: Button) -> void:
	var plain := Icons.frame("wide")
	if plain == null:
		return
	button.add_theme_stylebox_override("normal", texture_style(plain, 12, 9, 0, Color.WHITE))
	button.add_theme_stylebox_override("disabled", texture_style(plain, 12, 9, 0, Color(0.55, 0.55, 0.55)))
	for state in ["hover", "pressed"]:
		var art := Icons.frame("wide_%s" % state)
		button.add_theme_stylebox_override(state, texture_style(art if art != null else plain, 12, 9, 0, Color.WHITE))


static func make_button(text: String, font_size: int = 18) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", font_size)
	style_button(button)
	return button


static func make_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var art := Icons.frame("panel")
	if art != null:
		panel.add_theme_stylebox_override("panel", texture_style(art, 22, 12, 0, Color(1.0, 1.0, 1.0, 0.96)))
		return panel
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.border_color = BORDER_COLOR
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	return panel


static func make_label(text: String, font_size: int, color: Color = Color.WHITE) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	return label
