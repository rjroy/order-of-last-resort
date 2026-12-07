extends SceneTree

# Run: godot --headless --path games/company-of-unlikely-heroes --script res://tests/presentation/guild_book_art_test.gd
const ART_SCRIPT := "res://presentation/book/guild_book_art.gd"
const ILLUSTRATED_REPORTS := [
	"bridge_is_out", "bridge_patrol", "company_rescue", "cowardly_captain",
	"dont_wake_the_giant", "duelists", "explosive_situation", "goblin_mob",
	"great_sheep_escape", "harpoon_squad", "hold_the_line", "last_one_standing",
	"last_wagon", "mirror_company", "odd_couple", "shield_wall",
	"unfortunate_healer", "unfortunate_ritual", "unwelcome_guest", "wrong_side_of_the_door",
]
const REWARD_REPORTS := [
	"slayers_yard_sale", "ditch_right_of_way", "knock_before_opening",
	"scree_run", "make_an_example",
	"one_sack_left", "a_toll_for_your_own_good", "the_long_way_round",
	"who_sent_the_collectors", "bread_at_first_bell",
]
const REWARD_ROOT := "res://assets/story-arc-reward-scout-reports"
const UNDERNEATH_DESTINATIONS := {
	"source_of_the_powder": "0988afa7f88156317829f6e91b6d805e5730acab21826c2162ff8a47fac8cd67",
	"preventing_a_tragedy": "ebbe33c68475ac6e9e3625f08f3929abb358d06d7582127b8e5a6a0d9c4ec967",
	"bringing_this_to_an_beginning": "630b5909a7dbaa1baf4d87e726797f537354978c01c722ced1a549db35d89813",
	"learning_the_truth": "6b010da2e3e13d82386dbc49ff035b0314b01c792571c5d01c973dd95495dcc9",
	"noble_villainy": "ea1e60b4a89709c9365ec8b747741a97f1c116381cd84cd8afc5da490f205f7e",
}
var failures: Array[String] = []


func _initialize() -> void:
	var catalog = load("res://content/catalog.gd")
	var defs: Dictionary = catalog.read_default()
	_check(not defs.is_empty(), "Stock catalog loads")
	if not ResourceLoader.exists(ART_SCRIPT):
		_check(false, "Guild book artwork resolver exists")
	else:
		var art = load(ART_SCRIPT)
		for method in ["class_portrait", "destination", "report", "upgrade"]:
			_check(art.has_method(method), "Artwork resolver exposes " + method)
		if ["class_portrait", "destination", "report", "upgrade"].all(func(method): return art.has_method(method)):
			for id in defs.commission_settings.recruitment_roster:
				var portrait_id: String = defs.characters[id].get("guild_portrait", "")
				_check(not portrait_id.is_empty(), "Recruit %s opts into a portrait identity" % id)
				_check_texture(art.call("class_portrait", portrait_id), "classes", portrait_id)
			_check(defs.characters.blacksmith.get("guild_portrait", "") == "blacksmith",
				"Stock Hobby Smith explicitly selects the accepted portrait identity")
			var destinations: Dictionary = {}
			for id in defs.mission_reports:
				if defs.mission_reports[id].has("destination_descriptors"):
					destinations[id] = true
			for id in ILLUSTRATED_REPORTS:
				_check(defs.mission_reports.has(id), "Illustrated original %s remains reportable" % id)
				if defs.mission_reports.get(id, {}).has("requires_chapter_win"):
					continue
				_check_texture(art.call("report", id), "reports", id)
			for id in destinations:
				_check_texture(art.call("destination", id), "destinations", id)
			for id in defs.get("upgrades", {}):
				_check_texture(art.call("upgrade", id), "upgrades", id)
			_check(art.call("class_portrait", "custom_edda") == null,
				"Unknown custom identity does not inherit a stock portrait")
			_check_reward_report_boundary(defs, art, destinations)
			_check_underneath_destinations()
	if failures.is_empty():
		print("PASS: guild book art")
	else:
		for failure in failures:
			push_error("FAIL: " + failure)
	quit(0 if failures.is_empty() else 1)


func _check_underneath_destinations() -> void:
	var scene: Node = load("res://main.tscn").instantiate()
	scene.set("_uses_builtin_catalog", true)
	for id in UNDERNEATH_DESTINATIONS:
		var path := "res://assets/guild-book/destinations/%s.png" % id
		var image := _png_image(path)
		_check(image != null, path + " is a packaged readable PNG")
		if image != null:
			_check(FileAccess.get_sha256(path) == UNDERNEATH_DESTINATIONS[id],
				id + " is the approved distinct painting")
			_check(image.get_size() == Vector2i(960, 500), id + " painting is 960×500")
		_check(_texture_matches(scene.call("_destination_plate", id), image),
			id + " resolves to its exact painting")
		_check(scene.call("_destination_plate", "test_renamed_" + id) == null,
			"Renamed mission cannot inherit destination art " + id)
	scene.set("_uses_builtin_catalog", false)
	for id in UNDERNEATH_DESTINATIONS:
		_check(scene.call("_destination_plate", id) == null,
			"Custom catalog cannot inherit stock destination art " + id)
	scene.free()


func _check_reward_report_boundary(defs: Dictionary, art: Script, destinations: Dictionary) -> void:
	# Exercise the same disclosed-ID consumer as the field report page, without
	# granting progression or relying on a particular unlock implementation.
	var scene: Node = load("res://main.tscn").instantiate()
	var fixture: Dictionary = defs.duplicate(true)
	scene.set("_uses_builtin_catalog", true)
	scene.set("_definitions", fixture)
	var reward_images: Array[Image] = []
	for id in REWARD_REPORTS:
		var path := REWARD_ROOT.path_join(id + ".png")
		var expected := _png_image(path)
		_check(expected != null, path + " is a packaged readable PNG")
		_check(fixture.get("missions", {}).has(id), id + " is a stock mission")
		_check(art.call("report", id) == null, id + " is absent from the ordinary report resolver")
		var actual: Texture2D = scene.call("_report_plate", id)
		_check(_texture_matches(actual, expected), id + " displays its exact reward report PNG")
		if expected != null:
			reward_images.append(expected)
		var alias: String = "test_renamed_" + id
		fixture.missions[alias] = {
			"base_mission_id": id,
			"encounter": fixture.missions.get(id, {}).get("encounter", "test_missing"),
		}
		_check(scene.call("_report_plate", alias) == null,
			"Ordinary renamed mission cannot inherit reward sketch " + id)
	for id in ILLUSTRATED_REPORTS:
		if fixture.mission_reports.get(id, {}).has("requires_chapter_win"):
			continue
		var ordinary: Texture2D = scene.call("_report_plate", id)
		_check(ordinary == art.call("report", id) and ordinary != null,
			id + " retains its ordinary report")
		for image in reward_images:
			_check(not _texture_matches(ordinary, image), id + " cannot display reward art")
	for id in destinations:
		var destination: Texture2D = scene.call("_destination_plate", id)
		_check(destination == art.call("destination", id) and destination != null,
			id + " retains its destination art")
		for image in reward_images:
			_check(not _texture_matches(destination, image), id + " destination cannot display reward art")
	scene.set("_uses_builtin_catalog", false)
	for id in REWARD_REPORTS:
		_check(scene.call("_report_plate", id) == null,
			"Custom catalog cannot inherit stock reward report " + id)
	scene.free()


func _png_image(path: String) -> Image:
	if not FileAccess.file_exists(path):
		return null
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return null
	image.convert(Image.FORMAT_RGBA8)
	return image


func _texture_matches(texture: Texture2D, expected: Image) -> bool:
	if texture == null or expected == null:
		return false
	var actual := texture.get_image()
	if actual == null:
		return false
	actual.convert(Image.FORMAT_RGBA8)
	return actual.get_size() == expected.get_size() and actual.get_data() == expected.get_data()


func _check_texture(value: Variant, category: String, id: String) -> void:
	var path := "res://assets/guild-book/%s/%s.png" % [category, id]
	_check(value is Texture2D, path + " resolves to a texture")
	_check(FileAccess.file_exists(path) or ResourceLoader.exists(path, "Texture2D"),
		path + " is packaged in the project")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
