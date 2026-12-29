class_name Obc
extends RefCounted
## OpenBikeControl version 1: the buttons, the messages we send, and the incoming stream of one connected app.

const SERVICE := "d273f680-d548-419d-b9d1-fa0472345229"
const SHIFT_UP := 0x01
const SHIFT_DOWN := 0x02
## The on/off buttons of PROTOCOL.md. Ids that only carry a value (0x03-0x05, 0x1B, 0x1C) are left out.
const BUTTONS := {
	SHIFT_UP: "Shift Up", SHIFT_DOWN: "Shift Down",
	0x10: "Up", 0x11: "Down", 0x12: "Left", 0x13: "Right",
	0x14: "Select", 0x15: "Back", 0x16: "Menu", 0x17: "Home",
	0x18: "Steer Left", 0x19: "Steer Right", 0x1A: "Brake",
	0x20: "Emote", 0x21: "Push to Talk", 0x24: "Screenshot",
	0x30: "Harder", 0x31: "Easier", 0x32: "Skip Interval", 0x33: "Pause",
	0x34: "Resume", 0x35: "Lap", 0x36: "Prev Interval", 0x37: "U-Turn",
	0x38: "Change Mode", 0x39: "Take a Break", 0x3A: "Join Rider", 0x3B: "Change Route",
	0x3C: "Cruise Control",
	0x40: "Camera View", 0x44: "HUD", 0x45: "Map", 0x46: "Spectate",
	0x50: "Power-up 1", 0x51: "Power-up 2", 0x52: "Power-up 3",
}

const _BUTTON_STATE := 0x01
const _HAPTIC := 0x03
const _APP_INFO := 0x04

var app_name := ""  ## empty until the app sends its App Information
var _supported := PackedByteArray()  # empty: every button
var _buffer := PackedByteArray()


## A button state message giving every listed button the same state.
static func button_state(ids: Array, pressed: bool) -> PackedByteArray:
	var message := PackedByteArray([_BUTTON_STATE])
	for id: int in ids:
		message.append_array([id, int(pressed)])
	return message


func supports(id: int) -> bool:
	return _supported.is_empty() or id in _supported


## Reads the next piece of the stream; messages may be split or joined in any way.
## What stays buffered is one unfinished message, which its one-byte lengths limit to 770 bytes.
func feed(bytes: PackedByteArray) -> void:
	_buffer.append_array(bytes)
	var at := 0
	while at < _buffer.size():
		var length := _message_length(at)
		if length == 0:  # unknown: nothing says where the next message starts
			_buffer.clear()
			return
		if at + length > _buffer.size():
			break
		if _buffer[at] == _APP_INFO:
			_read_app_info(at + 2)
		at += length
	_buffer = _buffer.slice(at)


## Length of the message starting at `at`: 0 if unknown, more than what is buffered if unfinished.
func _message_length(at: int) -> int:
	if _buffer[at] == _HAPTIC:
		return 4
	if _buffer[at] != _APP_INFO or (at + 1 < _buffer.size() and _buffer[at + 1] != 1):
		return 0
	var end := at + 2
	for field in 3:  # app id, app version and button ids, each after its length
		if end >= _buffer.size():
			return end + 1 - at
		end += 1 + _buffer[end]
	return end - at


func _read_app_info(at: int) -> void:
	var version_at := at + 1 + _buffer[at]
	var buttons_at := version_at + 1 + _buffer[version_at]
	app_name = _buffer.slice(at + 1, version_at).get_string_from_utf8().strip_escapes().left(32)
	_supported = _buffer.slice(buttons_at + 1, buttons_at + 1 + _buffer[buttons_at])
