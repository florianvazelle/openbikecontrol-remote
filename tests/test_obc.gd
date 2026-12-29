extends RefCounted


static func app_info(id: String, version: String, buttons: Array) -> PackedByteArray:
	var message := PackedByteArray([0x04, 0x01, id.length()])
	message.append_array(id.to_utf8_buffer())
	message.append(version.length())
	message.append_array(version.to_utf8_buffer())
	message.append(buttons.size())
	message.append_array(PackedByteArray(buttons))
	return message


func _shown(app: Obc) -> Array:
	return Obc.BUTTONS.keys().filter(app.supports)


func test_buttons(t) -> void:
	t.check(Obc.BUTTONS.size() == 36, "36 on/off buttons")
	for id in [0x03, 0x04, 0x05, 0x1B, 0x1C]:
		t.check(id not in Obc.BUTTONS, "value-only id %d is left out" % id)


func test_button_state(t) -> void:
	t.check(Obc.button_state([0x01], true) == PackedByteArray([1, 1, 1]), "press")
	t.check(Obc.button_state([0x02], false) == PackedByteArray([1, 2, 0]), "release")
	t.check(Obc.button_state([], true) == PackedByteArray([1]), "nothing held is only the type byte")


## The example of BLE.md and MDNS.md, byte for byte.
func test_protocol_example(t) -> void:
	var app := Obc.new()
	app.feed(PackedByteArray([0x04, 0x01, 0x05, 122, 119, 105, 102, 116, 0x06, 49, 46, 53, 50, 46, 48, 0x04, 0x01, 0x02, 0x10, 0x14]))
	t.check(app.app_name == "zwift", "app name")
	t.check(_shown(app) == [0x01, 0x02, 0x10, 0x14], "supported buttons")


func test_split(t) -> void:
	var app := Obc.new()
	for byte in app_info("mywhoosh", "5.1", [0x01, 0x33]):
		t.check(app.app_name == "", "nothing is read before the last byte")
		app.feed(PackedByteArray([byte]))
	t.check(app.app_name == "mywhoosh" and _shown(app) == [0x01, 0x33], "read once whole")


func test_joined(t) -> void:
	var app := Obc.new()
	var haptic := PackedByteArray([0x03, 0x01, 0x04, 0x04])  # its values look like message types
	app.feed(haptic + app_info("first", "1", [0x01]) + haptic + haptic + app_info("second", "2", [0x02]) + haptic.slice(0, 2))
	t.check(app.app_name == "second" and _shown(app) == [0x02], "the last app information wins")
	app.feed(haptic.slice(2) + app_info("third", "3", [0x35]))
	t.check(app.app_name == "third", "a message after a split haptic command")


func test_empty_list(t) -> void:
	var app := Obc.new()
	t.check(_shown(app).size() == 36, "no app information: every button")
	app.feed(app_info("a", "1", [0x01]))
	app.feed(app_info("", "", []))
	t.check(_shown(app).size() == 36, "an empty list: every button")


func test_unknown(t) -> void:
	var app := Obc.new()
	for garbage in [[0x00], [0xFF, 1, 2, 3], [0x01, 0x01, 0x01], [0x04, 0x02, 0x01]]:
		app.feed(PackedByteArray(garbage))
		t.check(app._buffer.is_empty(), "%s is dropped" % [garbage])
	app.feed(app_info("ok", "1", [0x01]))
	t.check(app.app_name == "ok", "a valid message still works afterwards")


func test_oversized(t) -> void:
	var app := Obc.new()
	var huge := PackedByteArray()
	huge.resize(200_000)
	huge.fill(0x03)
	app.feed(huge)
	t.check(app._buffer.size() < 4, "a flood of haptic commands is consumed")
	app = Obc.new()
	var longest := PackedByteArray([0x04, 0x01])
	for field in 3:
		longest.append(255)
		for i in 255:
			longest.append(65)
	app.feed(longest.slice(0, -1))
	t.check(app._buffer.size() == 769, "the longest unfinished message stays under 770 bytes")
	app.feed(longest.slice(-1))
	t.check(app._buffer.is_empty() and app.app_name.length() == 32, "its name is cut to 32 characters")
