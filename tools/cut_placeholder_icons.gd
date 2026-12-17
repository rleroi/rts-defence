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
	"stone_wall": ["a", 16, 356, 144, 490], "barricade": ["b", 386, 322, 490, 420], "archer_post": ["a", 324, 350, 430, 492],
	"ballista": ["a", 472, 352, 584, 492], "mortar": ["a", 602, 366, 740, 488],
	"spike_trap": ["a", 10, 500, 152, 610], "fire_vent": ["a", 158, 486, 304, 612], 
	"swing_log": ["a", 1056, 490, 1184, 610],
	"quarry": ["a", 172, 622, 302, 748],
	"house": ["a", 602, 622, 748, 748],
	"farm": ["b", 972, 318, 1078, 420],
	"tab_walls": ["b", 586, 78, 720, 214], "tab_traps": ["b", 734, 78, 868, 214], "tab_towers": ["b", 880, 78, 1014, 214], "tab_economy": ["b", 1028, 78, 1162, 214],
	"push_plate": ["g", 636, 36, 744, 124], "boulder": ["g", 746, 30, 850, 126],
	"hourglass": ["a", 770, 124, 848, 234], "swords": ["a", 866, 126, 974, 232], "skull": ["a", 978, 118, 1092, 234],
}
## Frames: [sheet, left, top, right, bottom, scale]. Boxes are generous; the cut is trimmed.
const FRAME_TARGET := "res://assets/placeholder/placeholder_frame_%s.png"
const FRAMES := {
	"panel": ["c", 20, 20, 350, 350, 0.4], "panel_selected": ["c", 360, 15, 705, 355, 0.4],
	"bar": ["c", 20, 372, 660, 548, 0.4], "button": ["c", 688, 378, 856, 546, 0.5], "button_selected": ["c", 862, 366, 1058, 560, 0.5],
	"health_frame": ["c", 15, 575, 660, 700, 0.5], "health_fill": ["c", 110, 722, 585, 785, 0.5],
	"banner": ["c", 660, 580, 870, 832, 0.5], "minimap": ["c", 875, 570, 1125, 832, 0.5],
	"wide": ["e", 25, 25, 662, 198, 0.25], "wide_hover": ["e", 25, 215, 662, 390, 0.25], "wide_pressed": ["e", 25, 408, 662, 580, 0.25],
	"minimap_wide": ["e", 680, 25, 990, 262, 0.5], "tooltip": ["e", 1000, 240, 1318, 440, 0.3],
	# Sheet i: the slate and bronze frames of the present HUD.
	"slate_panel": ["i", 340, 196, 558, 414, 0.6], "slate_card": ["i", 568, 198, 782, 412, 0.6],
	"slate_card_selected": ["i", 786, 186, 1014, 424, 0.6], "parchment": ["i", 10, 460, 328, 698, 0.6],
	"keep_frame": ["i", 370, 490, 980, 596, 0.5], "keep_fill": ["i", 450, 608, 902, 662, 0.5],
}
## Icons from sheets with real transparency: [sheet, left, top, right, bottom, scale]. Trimmed like frames.
## These replace same-named cuts from the grey sheets.
const CLEAR_ICONS := {
	"tar_pit": ["f", 0, 0, 224, 250, 0.5],
	"snare": ["f", 224, 0, 448, 250, 0.5],
	# Sheet i: one set of structure icons in the same hand, real transparency.
	"blade_wheel": ["i", 2, 722, 144, 832, 0.5], "trapdoor": ["i", 146, 732, 294, 834, 0.5],
	"barricade": ["i", 298, 716, 436, 846, 0.5], "stone_wall": ["i", 446, 708, 578, 848, 0.5],
	"archer_post": ["i", 602, 704, 712, 852, 0.5], "ballista": ["i", 730, 712, 876, 848, 0.5],
	"mortar": ["i", 880, 714, 1016, 848, 0.5],
	"woodcutter": ["i", 10, 860, 170, 1010, 0.5], "quarry": ["i", 172, 860, 334, 1014, 0.5],
	"iron_mine": ["i", 346, 860, 506, 1016, 0.5], "farm": ["i", 510, 866, 690, 1014, 0.5],
	"house": ["i", 690, 858, 846, 1016, 0.5], "market": ["i", 858, 860, 1010, 1014, 0.5],
	"arrow_slits": ["f", 1120, 0, 1344, 250, 0.5],
	"enemy_grunt": ["f", 0, 250, 224, 500, 0.5],
	"enemy_runner": ["f", 224, 250, 448, 500, 0.5],
	"enemy_brute": ["f", 448, 250, 672, 500, 0.5],
	"enemy_sapper": ["f", 672, 250, 896, 500, 0.5],
	"enemy_flyer": ["f", 896, 250, 1120, 500, 0.5],
	"enemy_scuttler": ["f", 1120, 250, 1344, 500, 0.5],
	"enemy_shieldbearer": ["f", 0, 500, 224, 756, 0.5],
	"enemy_shaman": ["f", 224, 500, 448, 756, 0.5],
	"enemy_brood_mother": ["f", 448, 500, 672, 756, 0.5],
	"enemy_ram": ["f", 672, 500, 896, 756, 0.5],
	"enemy_warlord": ["f", 896, 500, 1120, 756, 0.5],
	"ui_worker": ["e", 28, 618, 132, 728, 0.5],
	"ui_house": ["e", 136, 618, 240, 728, 0.5],
	"ui_hunger": ["e", 244, 618, 348, 728, 0.5],
	"ui_upgrade": ["e", 351, 618, 455, 728, 0.5],
	"ui_repair": ["e", 459, 618, 563, 728, 0.5],
	"ui_sell": ["e", 567, 618, 671, 728, 0.5],
	"ui_pause": ["e", 675, 618, 779, 728, 0.5],
	"ui_play": ["e", 783, 618, 887, 728, 0.5],
	"ui_fast": ["e", 890, 618, 994, 728, 0.5],
	"ui_star": ["e", 998, 618, 1102, 728, 0.5],
	"ui_star_empty": ["e", 1106, 618, 1210, 728, 0.5],
	"ui_alarm": ["e", 1214, 618, 1318, 728, 0.5],
}
## Touch-ups after cutting: [left, top, right, bottom] in icon pixels is painted over
## with the mirror image of the icon's other half. Removes the warning sign on the Traps tab.
const MIRROR_PATCHES := {"tab_traps": [76, 12, 116, 52]}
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
		if MIRROR_PATCHES.has(icon_name):
			var patch: Array = MIRROR_PATCHES[icon_name]
			for y in range(patch[1], patch[3]):
				for x in range(patch[0], patch[2]):
					image.set_pixel(x, y, image.get_pixel(image.get_width() - 1 - x, y))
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
