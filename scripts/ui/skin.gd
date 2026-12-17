extends RefCounted
## Shared look of panels, buttons and labels, for the HUD and the menu: drawn in
## code (flat style boxes), so it stays sharp at any size.

const Icons = preload("res://scripts/ui/icons.gd")

## Palette after the owner's second mockup (assets/placeholder/source/placeholder_ui_mockup_2.jpeg):
## dark slate panels, thin bronze edges, a cyan glow on what is chosen, sand lettering.
const SLATE := Color(0.075, 0.105, 0.14, 0.95)
const SLATE_LIGHT := Color(0.11, 0.155, 0.2, 0.97)
const SLATE_LIT := Color(0.12, 0.22, 0.3, 0.98)
const BRONZE := Color("7d6442")
const BRONZE_LIGHT := Color("b3945f")
const BRONZE_DARK := Color("4a3b28")
const CYAN := Color("58c6f2")
const SAND := Color("dccba3")
const PARCHMENT := Color("d3bf97")
const INK := Color("33261a")
const INK_DIM := Color("75634a")
const INK_ALERT := Color("a3271a")
const DIM_TEXT := Color("9aa3ad")


## Nine-slice style from frame art. `grow` lets a glow spill outside the control.
static func texture_style(texture: Texture2D, slice: int, content: int, grow: int, tint: Color = Color.WHITE) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.set_texture_margin_all(slice)
	style.set_content_margin_all(content)
	style.set_expand_margin_all(grow)
	style.modulate_color = tint
	return style


## Slate panel with a thin bronze edge; `glow` adds a soft halo outside it.
static func flat_style(fill: Color, border: Color, content: int = 8, glow: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	style.set_content_margin_all(content)
	if glow.a > 0.0:
		style.shadow_color = glow
		style.shadow_size = 7
	return style


## Frame art (placeholder_frame_slate_*, parchment) is used where it exists;
## the flat styles are the fallback and the look of plain buttons.
static func panel_style() -> StyleBox:
	var art := Icons.frame("slate_panel")
	return texture_style(art, 16, 12, 0) if art != null else flat_style(SLATE, BRONZE, 10)


## Old paper, for the wave list. Text on it wants INK, not white.
static func parchment_style() -> StyleBox:
	var art := Icons.frame("parchment")
	return texture_style(art, 24, 14, 0) if art != null else flat_style(PARCHMENT, BRONZE_DARK, 10)


## A button that toggles (tabs, build cards): lit with a cyan rim when chosen.
static func style_toggle(button: Button) -> void:
	var card := Icons.frame("slate_card")
	var lit := Icons.frame("slate_card_selected")
	if card != null and lit != null:
		button.add_theme_stylebox_override("normal", texture_style(card, 14, 6, 0, Color(0.88, 0.88, 0.88)))
		button.add_theme_stylebox_override("hover", texture_style(card, 14, 6, 0, Color(1.2, 1.2, 1.2)))
		button.add_theme_stylebox_override("disabled", texture_style(card, 14, 6, 0, Color(0.5, 0.5, 0.5)))
		for state in ["pressed", "hover_pressed"]:
			# The lit frame carries its glow in a rim that hangs outside the button.
			button.add_theme_stylebox_override(state, texture_style(lit, 20, 6, 6))
	else:
		button.add_theme_stylebox_override("normal", flat_style(SLATE_LIGHT, BRONZE_DARK, 6))
		button.add_theme_stylebox_override("hover", flat_style(SLATE_LIGHT.lightened(0.08), BRONZE, 6))
		button.add_theme_stylebox_override("disabled", flat_style(SLATE, BRONZE_DARK, 6))
		for state in ["pressed", "hover_pressed"]:
			button.add_theme_stylebox_override(state, flat_style(SLATE_LIT, CYAN, 6, Color(CYAN, 0.45)))
	button.add_theme_color_override("font_color", SAND)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_hover_pressed_color", Color.WHITE)


## Dresses an ordinary button.
static func style_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", flat_style(SLATE_LIGHT, BRONZE, 9))
	button.add_theme_stylebox_override("hover", flat_style(SLATE_LIGHT.lightened(0.1), BRONZE_LIGHT, 9))
	button.add_theme_stylebox_override("pressed", flat_style(SLATE_LIT, CYAN, 9))
	button.add_theme_stylebox_override("disabled", flat_style(SLATE, BRONZE_DARK, 9))
	button.add_theme_color_override("font_color", SAND)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(SAND, 0.4))


static func make_button(text: String, font_size: int = 18) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", font_size)
	style_button(button)
	return button


static func make_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", panel_style())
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
