extends SceneTree
## Cuts placeholder icons out of the owner's generated UI sheets and removes the
## grey sheet background. Writes assets/placeholder/placeholder_icon_<name>.png.
##   godot --headless --path . --script tools/cut_placeholder_icons.gd [-- /absolute/contact_sheet.png]
## Also cuts frames from sheet c, which has real transparency, into placeholder_frame_<name>.png:
## trimmed to the drawn pixels and scaled down to HUD size.
## Boxes are [sheet, left, top, right, bottom] in sheet pixels. The optional
## contact sheet shows every icon on a dark background for checking the cuts.

const SOURCE := "res://assets/placeholder/source/placeholder_ui_sheet_%s.png"
const TARGET := "res://assets/placeholder/placeholder_icon_%s.png"
const ICONS := {
	"gold": ["a", 22, 238, 136, 334], "wood": ["a", 148, 240, 264, 336], "stone": ["a", 276, 238, 394, 336],
	"iron": ["a", 403, 244, 524, 336], "food": ["a", 532, 238, 652, 336],
	"stone_wall": ["a", 16, 356, 144, 490], "barricade": ["a", 158, 376, 302, 474], "archer_post": ["a", 324, 350, 430, 492],
	"ballista": ["a", 472, 352, 584, 492], "mortar": ["a", 602, 366, 740, 488],
	"spike_trap": ["a", 10, 500, 152, 610], "fire_vent": ["a", 158, 486, 304, 612], 
	"swing_log": ["a", 1196, 488, 1334, 618],
	"quarry": ["a", 172, 622, 302, 748],
	"house": ["a", 602, 622, 748, 748],
	"farm": ["b", 972, 318, 1078, 420],
	"tab_walls": ["b", 586, 78, 720, 214], "tab_traps": ["b", 734, 78, 868, 214], "tab_towers": ["b", 880, 78, 1014, 214], "tab_economy": ["b", 1028, 78, 1162, 214],
	"hourglass": ["a", 770, 124, 848, 234], "swords": ["a", 866, 126, 974, 232], "skull": ["a", 978, 118, 1092, 234],
}
## Frames: [sheet, left, top, right, bottom, scale]. Boxes are generous; the cut is trimmed.
const FRAME_TARGET := "res://assets/placeholder/placeholder_frame_%s.png"
const FRAMES := {
	"panel": ["c", 20, 20, 350, 350, 0.4], "panel_selected": ["c", 360, 15, 705, 355, 0.4],
	"bar": ["c", 20, 372, 660, 548, 0.4], "button": ["c", 688, 378, 856, 546, 0.5], "button_selected": ["c", 862, 366, 1058, 560, 0.5],
	"health_frame": ["c", 15, 575, 660, 700, 0.5], "health_fill": ["c", 110, 722, 585, 785, 0.5],
	"banner": ["c", 660, 580, 870, 832, 0.5], "minimap": ["c", 875, 570, 1125, 832, 0.5],
}
## Icons from sheets with real transparency: [sheet, left, top, right, bottom, scale]. Trimmed like frames.
## These replace same-named cuts from the grey sheets.
const CLEAR_ICONS := {
	"tar_pit": ["d", 0, 0, 280, 310, 0.5],
	"snare": ["d", 280, 0, 558, 310, 0.5],
	"iron_mine": ["d", 558, 0, 834, 310, 0.5],
	"market": ["d", 834, 0, 1115, 310, 0.5],
	"woodcutter": ["d", 1115, 0, 1395, 310, 0.5],
	"arrow_slits": ["d", 1395, 0, 1672, 310, 0.5],
	"enemy_grunt": ["d", 0, 310, 280, 600, 0.5],
	"enemy_runner": ["d", 280, 310, 558, 600, 0.5],
	"enemy_brute": ["d", 558, 310, 834, 600, 0.5],
	"enemy_sapper": ["d", 834, 310, 1115, 600, 0.5],
	"enemy_flyer": ["d", 1115, 310, 1395, 600, 0.5],
	"enemy_scuttler": ["d", 1395, 310, 1672, 600, 0.5],
	"enemy_shieldbearer": ["d", 0, 600, 280, 941, 0.5],
	"enemy_shaman": ["d", 280, 600, 558, 941, 0.5],
	"enemy_brood_mother": ["d", 558, 600, 834, 941, 0.5],
	"enemy_ram": ["d", 834, 600, 1115, 941, 0.5],
	"enemy_warlord": ["d", 1115, 600, 1395, 941, 0.5],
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
	var trimmed := {}
	for frame_name: String in FRAMES:
		trimmed[FRAME_TARGET % frame_name] = FRAMES[frame_name]
	for icon_name: String in CLEAR_ICONS:
		trimmed[TARGET % icon_name] = CLEAR_ICONS[icon_name]
	for frame_name: String in trimmed:
		var box: Array = trimmed[frame_name]
		if not sheets.has(box[0]):
			var sheet := Image.new()
			sheet.load_png_from_buffer(FileAccess.get_file_as_bytes(SOURCE % box[0]))
			sheet.convert(Image.FORMAT_RGBA8)
			sheets[box[0]] = sheet
		var image: Image = sheets[box[0]].get_region(Rect2i(box[1], box[2], box[3] - box[1], box[4] - box[2]))
		# Drop faint leftovers so they do not widen the trim.
		for y in image.get_height():
			for x in image.get_width():
				var color := image.get_pixel(x, y)
				if color.a < 0.12:
					image.set_pixel(x, y, Color(color.r, color.g, color.b, 0.0))
		image = image.get_region(image.get_used_rect())
		var middle := image.get_pixel(image.get_width() / 2, image.get_height() / 2).a
		image.resize(int(round(image.get_width() * box[5])), int(round(image.get_height() * box[5])), Image.INTERPOLATE_LANCZOS)
		image.save_png(frame_name)
		print("%-70s %dx%d  centre alpha %.2f" % [frame_name, image.get_width(), image.get_height(), middle])
		cut[frame_name] = image
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		var contact := Image.create(1200, 1300, false, Image.FORMAT_RGBA8)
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
