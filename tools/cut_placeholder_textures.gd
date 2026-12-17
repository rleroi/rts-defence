extends SceneTree
## Cuts the ground textures out of the owner's generated strip sheet
## (assets/placeholder/source/placeholder_texture_sheet_a.jpeg: five upright
## strips side by side) into assets/placeholder/placeholder_texture_<name>.png.
##   godot --headless --path . --script tools/cut_placeholder_textures.gd
## The strips do not tile by themselves; the terrain shaders lay them mirrored,
## which always joins up.

const SOURCE := "res://assets/placeholder/source/placeholder_texture_sheet_a.jpeg"
const TARGET := "res://assets/placeholder/placeholder_texture_%s.png"
## [left, right] in sheet pixels, clear of the white lines between the strips.
## Whole square images that replace a strip of the sheet: name -> source file.
## A name ending in _normal is a normal map: its average is moved to "straight
## up", because generated ones lean to one side as a whole.
const WHOLE := {
	"grass": "res://assets/placeholder/source/placeholder_texture_grass.jpeg",
	"grass_normal": "res://assets/placeholder/source/placeholder_texture_grass_normal.jpeg",
}
const STRIPS := {"dirt": [212, 404], "road": [416, 608], "rock": [622, 814], "cliff": [828, 1020]}
const TOP := 4
const BOTTOM := 1020


func _init() -> void:
	var sheet := Image.new()
	sheet.load_jpg_from_buffer(FileAccess.get_file_as_bytes(SOURCE))
	for strip_name: String in STRIPS:
		var span: Array = STRIPS[strip_name]
		var image := sheet.get_region(Rect2i(span[0], TOP, span[1] - span[0], BOTTOM - TOP))
		image.save_png(TARGET % strip_name)
		print("%s  %dx%d" % [TARGET % strip_name, image.get_width(), image.get_height()])
	for whole_name: String in WHOLE:
		var image := Image.new()
		image.load_jpg_from_buffer(FileAccess.get_file_as_bytes(WHOLE[whole_name]))
		if whole_name.ends_with("_normal"):
			_level(image)
		image.save_png(TARGET % whole_name)
		print("%s  %dx%d" % [TARGET % whole_name, image.get_width(), image.get_height()])
	quit()


## Shifts red and green so their average is 0.5: no overall lean.
func _level(image: Image) -> void:
	image.convert(Image.FORMAT_RGB8)
	var sum := Vector2.ZERO
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			sum += Vector2(c.r, c.g)
	var lean := sum / float(image.get_width() * image.get_height()) - Vector2(0.5, 0.5)
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x, y)
			image.set_pixel(x, y, Color(clampf(c.r - lean.x, 0.0, 1.0), clampf(c.g - lean.y, 0.0, 1.0), c.b))
