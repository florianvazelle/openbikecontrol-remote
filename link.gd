class_name Link
extends Node
## The connected apps, and the button changes sent to them.

signal changed  ## the connected apps, what they support, or the status

const PORT := 36867  ## the one BikeControl uses
const MAX_CLIENTS := 16

var port := 0  ## the TCP port in use, 0 if none
var network_error := ""  ## "" while starting or ready
var bluetooth_error := ""
var bluetooth_name := ""  ## the phone's Bluetooth name once ready; some apps list it instead of ours

var _plugin: Object  # the ObcRemote singleton; a stand-in in tests
var _server := TCPServer.new()
var _apps := {}  # StreamPeerTCP, or Bluetooth address -> Obc
var _held := []
var _announce_error := ""


func _ready() -> void:
	if Engine.has_singleton("ObcRemote"):
		_plugin = Engine.get_singleton("ObcRemote")
	get_tree().on_request_permissions_result.connect(_on_permission_result)
	var timer := Timer.new()
	timer.timeout.connect(_check_network)
	add_child(timer)
	timer.start(2)
	start()


func _process(_delta: float) -> void:
	poll()


## Starts what is not running; also what Retry does.
func start() -> void:
	if not _server.is_listening() and _server.listen(PORT) != OK:
		_server.listen(0)
	port = _server.get_local_port() if _server.is_listening() else 0
	if _plugin == null:
		_announce_error = "port %d, only announced on Android." % port
		bluetooth_error = "only available on Android."
	else:
		_announce_error = ""
		if port:
			_plugin.startNetwork(port, _id())
		if bluetooth_name == "":
			bluetooth_error = ""
			if OS.request_permissions():  # already granted; otherwise the answer comes as a signal
				_plugin.startBluetooth(_id())
	_check_network()
	changed.emit()


func _on_permission_result(permission: String, _granted: bool) -> void:
	if permission.ends_with("BLUETOOTH_CONNECT"):  # asked together with BLUETOOTH_ADVERTISE
		_plugin.startBluetooth(_id())  # reports a refusal itself


func _check_network() -> void:
	var error := _announce_error
	if port == 0:
		error = "no port could be opened."
	elif not _has_local_network(IP.get_local_interfaces()):
		error = "not connected to Wi-Fi."
	if error != network_error:
		network_error = error
		changed.emit()


## Whether an interface other than mobile data has a private IPv4 address.
static func _has_local_network(interfaces: Array) -> bool:
	for interface: Dictionary in interfaces:
		if interface.name.begins_with("rmnet") or interface.name.begins_with("ccmni"):
			continue
		for address: String in interface.addresses:
			var parts := address.split(".")
			if address.begins_with("192.168.") or address.begins_with("10.") \
					or (parts[0] == "172" and int(parts[1]) in range(16, 32)):
				return true
	return false


## A random id made on first start, so nothing that identifies the phone is sent.
static func _id() -> String:
	var id := FileAccess.get_file_as_string("user://id") if FileAccess.file_exists("user://id") else ""
	if id == "":
		id = OS.get_entropy(6).hex_encode()
		var file := FileAccess.open("user://id", FileAccess.WRITE)
		if file:
			file.store_string(id)
	return id


func press(id: int) -> void:
	if id not in _held:
		_held.append(id)
		_send(id, true)


## Does nothing unless the button is held, so every way a press can end may call it.
func release(id: int) -> void:
	if id in _held:
		_held.erase(id)
		_send(id, false)


func release_all() -> void:
	for id in _held.duplicate():
		release(id)


## Whether at least one app supports the button; all are when no app is connected.
func supports(id: int) -> bool:
	return _apps.is_empty() or _apps.values().any(func(app: Obc) -> bool: return app.supports(id))


## The connected apps' names, "" for those that have not said.
func app_names() -> Array:
	return _apps.values().map(func(app: Obc) -> String: return app.app_name)


func poll() -> void:
	while _server.is_connection_available():
		var peer := _server.take_connection()
		if _peers().size() >= MAX_CLIENTS:
			peer.disconnect_from_host()
			continue
		peer.set_no_delay(true)
		_apps[peer] = Obc.new()
		changed.emit()
	for peer: StreamPeerTCP in _peers():
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_drop(peer)
			continue
		var available := mini(peer.get_available_bytes(), 4096)  # the rest waits for the next frame
		if available > 0:
			_apps[peer].feed(peer.get_partial_data(available)[1])
			changed.emit()
	if _plugin:
		for event: String in _plugin.poll():
			_on_plugin_event(event)


## "type|id|text"; the text comes last so the phone's name may contain "|".
func _on_plugin_event(event: String) -> void:
	var parts := event.split("|", true, 2)
	match parts[0]:
		"connected":
			_apps[parts[1]] = Obc.new()
		"data":
			if parts[1] in _apps:
				_apps[parts[1]].feed(parts[2].hex_decode())
		"disconnected":
			_apps.erase(parts[1])
		"bluetooth":
			var is_ready := parts[1] == "ready"
			bluetooth_name = parts[2] if is_ready else ""
			bluetooth_error = "" if is_ready else parts[2]
		"network":
			_announce_error = parts[2]
			_check_network()
	changed.emit()


func _peers() -> Array:
	return _apps.keys().filter(func(app: Variant) -> bool: return app is StreamPeerTCP)


func _send(id: int, pressed: bool) -> void:
	var message := Obc.button_state([id], pressed)
	if _plugin:
		_plugin.send(message, Obc.button_state(_held, true))
	for peer: StreamPeerTCP in _peers():
		# Never waits: an app that has stopped reading is dropped instead of freezing the screen.
		var result := peer.put_partial_data(message)
		if result[0] != OK or result[1] != message.size():
			_drop(peer)


func _drop(peer: StreamPeerTCP) -> void:
	peer.disconnect_from_host()
	_apps.erase(peer)
	changed.emit()
