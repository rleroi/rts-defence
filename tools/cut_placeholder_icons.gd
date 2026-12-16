extends SceneTree
## Cuts placeholder icons out of the owner's generated UI sheets and removes the
## grey sheet background. Writes assets/placeholder/placeholder_icon_<name>.png.
##   godot --headless --path . --script tools/cut_placeholder_icons.gd [-- /absolute/contact_sheet.png]
## Boxes are [sheet, left, top, right, bottom] in sheet pixels. The optional
## contact sheet shows every icon on a dark background for checking the cuts.

const SOURCE := "res://assets/placeholder/source/placeholder_ui_sheet_%s.png"
const TARGET := "res://assets/placeholder/placeholder_icon_%s.png"
const ICONS := {
	"gold": ["a", 22, 238, 136, 334], "wood": ["a", 148, 240, 264, 336], "stone": ["a", 276, 238, 394, 336],
	"iron": ["a", 403, 244, 524, 336], "food": ["a", 532, 238, 652, 336],
	"stone_wall": ["a", 16, 356, 144, 490], "barricade": ["a", 158, 376, 302, 474], "archer_post": ["a", 324, 350, 430, 492],
	"ballista": ["a", 472, 352, 584, 492], "mortar": ["a", 602, 366, 740, 488],
	"spike_trap": ["a", 10, 500, 152, 610], "fire_vent": ["a", 158, 486, 304, 612], "snare": ["a", 600, 496, 744, 610],
	"tar_pit": ["a", 750, 500, 892, 612], "swing_log": ["a", 1196, 488, 1334, 618],
	"market": ["a", 12, 622, 148, 748], "quarry": ["a", 172, 622, 302, 748], "woodcutter": ["a", 308, 622, 452, 748],
	"iron_mine": ["a", 466, 622, 588, 748], "house": ["a", 602, 622, 748, 748],
	"arrow_slits": ["b", 164, 322, 242, 420], "farm": ["b", 972, 318, 1078, 420],
	"tab_walls": ["b", 586, 78, 720, 214], "tab_traps": ["b", 734, 78, 868, 214], "tab_towers": ["b", 880, 78, 1014, 214], "tab_economy": ["b", 1028, 78, 1162, 214],
	"hourglass": ["a", 770, 124, 848, 234], "swords": ["a", 866, 126, 974, 232], "skull": ["a", 978, 118, 1092, 234],
}
## Sheet background: grey (little colour) and of middling brightness.
const MAX_SATURATION := 0.17
const MIN_VALUE := 0.34
const MAX_VALUE := 0.82


func _init() -> void:
	var sheets := {}
	var cut := {}
	for icon_name: String in ICONS:
		var box: Array = ICONS[icon_name]
		if not sheets.has(box[0]):
			var sheet := Image.new()
			sheet.load_png_from_buffer(FileAccess.get_file_as_bytes(SOURCE % box[0]))
			sheet.convert(Image.FORMAT_RGBA8)
			sheets[box[0]] = sheet
		var image: Image = sheets[box[0]].get_region(Rect2i(box[1], box[2], box[3] - box[1], box[4] - box[2]))
		_clear_background(image)
		image.save_png(TARGET % icon_name)
		cut[icon_name] = image
	print("wrote %d icons" % cut.size())
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		var contact := Image.create(1200, 640, false, Image.FORMAT_RGBA8)
		contact.fill(Color("20242c"))
		var at := Vector2i(8, 8)
		for icon_name: String in cut:
			var image: Image = cut[icon_name]
			if at.x + image.get_width() > 1190:
				at = Vector2i(8, at.y + 156)
			contact.blend_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), at)
			at.x += image.get_width() + 8
		contact.save_png(args[0])
	quit()


## Makes the background see-through: everything grey that connects to the edge of the cut.
func _clear_background(image: Image) -> void:
	var width := image.get_width()
	var height := image.get_height()
	var seen := PackedByteArray()
	seen.resize(width * height)
	var queue: Array[Vector2i] = []
	for x in width:
		queue.append(Vector2i(x, 0))
		queue.append(Vector2i(x, height - 1))
	for y in height:
		queue.append(Vector2i(0, y))
		queue.append(Vector2i(width - 1, y))
	while not queue.is_empty():
		var at: Vector2i = queue.pop_back()
		if at.x < 0 or at.y < 0 or at.x >= width or at.y >= height or seen[at.y * width + at.x] == 1:
			continue
		seen[at.y * width + at.x] = 1
		var color := image.get_pixelv(at)
		if color.s > MAX_SATURATION or color.v < MIN_VALUE or color.v > MAX_VALUE:
			continue
		image.set_pixelv(at, Color(color.r, color.g, color.b, 0.0))
		for step in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			queue.append(at + step)
