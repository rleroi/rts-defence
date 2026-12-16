extends RefCounted
## Loads HUD icons by name. All of them are placeholder art for now, cut from the
## owner's generated sheets by tools/cut_placeholder_icons.gd. Files are read
## directly, so no editor import is needed. A missing icon gives null and the
## HUD falls back to a colour block.

const PATH := "res://assets/placeholder/placeholder_icon_%s.png"
const FRAME_PATH := "res://assets/placeholder/placeholder_frame_%s.png"

static var _cache: Dictionary = {}


## Icon names: a resource ("gold"), a structure type id ("barricade"), "tab_<group>".
static func find(icon_name: String) -> Texture2D:
	return _load(PATH % icon_name)


## Frame art: "panel", "button", "button_selected", "health_frame", "health_fill", ...
static func frame(frame_name: String) -> Texture2D:
	return _load(FRAME_PATH % frame_name)


static func _load(icon_name: String) -> Texture2D:
	if not _cache.has(icon_name):
		var texture: Texture2D = null
		var bytes := FileAccess.get_file_as_bytes(icon_name) if FileAccess.file_exists(icon_name) else PackedByteArray()
		if not bytes.is_empty():
			var image := Image.new()
			if image.load_png_from_buffer(bytes) == OK:
				image.generate_mipmaps()
				texture = ImageTexture.create_from_image(image)
		_cache[icon_name] = texture
	return _cache[icon_name]


## A TextureRect showing the icon at this size, or null when there is no such icon.
static func make(icon_name: String, side: float) -> TextureRect:
	var texture := find(icon_name)
	if texture == null:
		return null
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(side, side)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect
