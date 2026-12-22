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
	"crag": "res://assets/placeholder/source/placeholder_texture_crag.jpeg",
	"bark": "res://assets/placeholder/source/placeholder_texture_bark.jpeg",
	"cloth": "res://assets/placeholder/source/placeholder_texture_cloth.jpeg",
	"leather": "res://assets/placeholder/source/placeholder_texture_leather.jpeg",
	"leaves": "res://assets/placeholder/source/placeholder_texture_leaves.jpeg",
	"plaster": "res://assets/placeholder/source/placeholder_texture_plaster.jpeg",
	"thatch": "res://assets/placeholder/source/placeholder_texture_thatch.jpeg",
}
## Only ever seen small, on models: half size is plenty.
const HALVED := ["bark", "cloth", "leather", "leaves", "plaster", "thatch"]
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
		if whole_name in HALVED:
			image.resize(image.get_width() / 2, image.get_height() / 2, Image.INTERPOLATE_LANCZOS)
		image.save_png(TARGET % whole_name)
		# Raw file in exports, see CLAUDE.md on release builds.
		var note := FileAccess.open((TARGET % whole_name) + ".import", FileAccess.WRITE)
		note.store_string("[remap]\n\nimporter=\"keep\"\n")
		# What the model shader takes as "no change" for this texture.
		var level := 0.0
		for i in 4096:
			var c := image.get_pixel((i * 31) % image.get_width(), (i * 97) % image.get_height()).srgb_to_linear()
			level += (c.r * 0.3 + c.g * 0.55 + c.b * 0.15) / 4096.0
		print("  level %.3f" % level)
		print("%s  %dx%d" % [TARGET % whole_name, image.get_width(), image.get_height()])
	quit()
