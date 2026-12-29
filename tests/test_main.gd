extends RefCounted
## Touches the real screen and checks the bytes a connected app receives.

const TestObc := preload("res://tests/test_obc.gd")

var tree: SceneTree
var main: Control
var app: StreamPeerTCP


func _open(t) -> void:
	tree = t
	main = load("res://main.tscn").instantiate()
	tree.root.add_child(main)
	app = StreamPeerTCP.new()
	app.connect_to_host("127.0.0.1", main.link.port)
	await _frames()


func _close() -> void:
	app.disconnect_from_host()
	main.queue_free()
	await _frames()


func _frames() -> void:
	for i in 10:
		await tree.process_frame
		app.poll()
		OS.delay_msec(1)


func _touch(id: int, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = tree.root.get_final_transform() * main._buttons[id].get_global_rect().get_center()
	event.pressed = pressed
	Input.parse_input_event(event)


func _received() -> Array:
	await _frames()
	return Array(app.get_data(app.get_available_bytes())[1])


func test_hold(t) -> void:
	await _open(t)
	_touch(0x18, true)
	t.check(await _received() == [1, 0x18, 1], "the press is sent at once")
	t.check(await _received() == [], "nothing while held")
	_touch(0x18, false)
	t.check(await _received() == [1, 0x18, 0], "the release")
	await _close()


func test_fast_taps(t) -> void:
	await _open(t)
	for i in 3:
		_touch(0x01, true)
		_touch(0x01, false)
	t.check(await _received() == [1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 0], "three presses, each released")
	await _close()


func test_slide_off(t) -> void:
	await _open(t)
	_touch(0x18, true)
	await _frames()
	_touch(0x52, false)
	t.check(await _received() == [1, 0x18, 1, 1, 0x18, 0], "lifting outside the button releases it")
	await _close()


func test_hidden_while_held(t) -> void:
	await _open(t)
	_touch(0x18, true)
	await _frames()
	app.put_data(TestObc.app_info("a", "1", [0x01, 0x02, 0x33]))
	t.check(await _received() == [1, 0x18, 1, 1, 0x18, 0], "released when it disappears")
	_touch(0x33, false)
	t.check(await _received() == [], "and not again when the finger lifts")
	t.check(main._buttons.keys().filter(func(id): return main._buttons[id].is_visible_in_tree()) == [0x01, 0x02, 0x33], "only the listed buttons")
	app.disconnect_from_host()
	await _frames()
	t.check(main._buttons.values().all(func(b): return b.is_visible_in_tree()), "every button again")
	await _close()


func test_pause(t) -> void:
	for what in [Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_APPLICATION_FOCUS_OUT]:
		await _open(t)
		_touch(0x10, true)
		await _frames()
		main.propagate_notification(what)
		t.check(await _received() == [1, 0x10, 1, 1, 0x10, 0], "released when leaving the app")
		_touch(0x10, false)
		t.check(await _received() == [], "and not again when the finger lifts")
		await _close()


func test_icons(t) -> void:
	await _open(t)
	t.check(main._buttons.values().all(func(b): return b.icon != null and b.text != ""), "every button has an icon and a label")
	await _close()


func test_translations(t) -> void:
	var before := TranslationServer.get_locale()
	var paths: PackedStringArray = ProjectSettings.get_setting("internationalization/locale/translations")
	t.check(paths.size() == DirAccess.get_files_at("res://i18n").size(), "every file in i18n/ is listed in project.godot")
	var keys := Array(load(paths[0]).get_message_list())
	for path in paths:
		var translation: Translation = load(path)
		TranslationServer.set_locale(translation.locale)
		await _open(t)
		t.check(Array(translation.get_message_list()).all(func(k): return k in keys) and translation.get_message_count() == keys.size(), path + ": same messages as the others")
		for key: String in keys:
			var text := str(translation.get_message(key))
			t.check(text != "" and text.count("%s") == key.count("%s"), "%s: %s" % [path, key])
		for id: int in main._buttons:
			var button: Button = main._buttons[id]
			t.check(button.text in keys, button.text + " can be translated")
			var width := button.get_theme_font("font").get_string_size(button.tr(button.text), 0, -1, button.get_theme_font_size("font_size")).x
			t.check(width <= (163 if id in [Obc.SHIFT_UP, Obc.SHIFT_DOWN] else 76), "%s: %s is too wide (%d)" % [path, button.tr(button.text), width])
		t.check(main._translate_error("did not start (code 133).") == translation.get_message("did not start (code %s).") % "133", path + ": error with a code")
		await _close()
	TranslationServer.set_locale("sv")
	t.check(tr("Brake") == "Brake", "English for other languages")
	TranslationServer.set_locale(before)


func test_screen_stays_on(t) -> void:
	t.check(ProjectSettings.get_setting("display/window/energy_saving/keep_screen_on"), "keep_screen_on")
	await t.process_frame
