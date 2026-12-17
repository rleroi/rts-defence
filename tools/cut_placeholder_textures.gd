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
## Whole square images taken as they are: name -> source file.
const WHOLE := {
	"masonry": "res://assets/placeholder/source/placeholder_texture_masonry.jpeg",
	"roof": "res://assets/placeholder/source/placeholder_texture_roof.jpeg",
	"wood": "res://assets/placeholder/source/placeholder_texture_wood.jpeg",
	"iron": "res://assets/placeholder/source/placeholder_texture_iron.jpeg",
}
const STRIPS := {"grass": [4, 200], "dirt": [212, 404], "road": [416, 608], "rock": [622, 814], "cliff": [828, 1020]}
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
		image.save_png(TARGET % whole_name)
		print("%s  %dx%d" % [TARGET % whole_name, image.get_width(), image.get_height()])
	quit()
