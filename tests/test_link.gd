extends RefCounted

const TestObc := preload("res://tests/test_obc.gd")

var link: Link


func _start() -> void:
	link = Link.new()
	link.start()


func _connect() -> StreamPeerTCP:
	var peer := StreamPeerTCP.new()
	peer.connect_to_host("127.0.0.1", link.port)
	_settle([peer])
	return peer


## Lets the sockets deliver what was sent.
func _settle(peers: Array) -> void:
	for i in 10:
		OS.delay_msec(2)
		link.poll()
		for peer in peers:
			peer.poll()


func _received(peer: StreamPeerTCP) -> Array:
	_settle([peer])
	return Array(peer.get_data(peer.get_available_bytes())[1])


func _shown() -> Array:
	return Obc.BUTTONS.keys().filter(link.supports)


func test_two_apps(t) -> void:
	_start()
	t.check(link.app_names() == [] and _shown().size() == 36, "no app: every button")
	var a := _connect()
	var b := _connect()
	t.check(link.app_names() == ["", ""], "two apps connected")
	a.put_data(TestObc.app_info("a", "1", [0x01, 0x33]))
	_settle([a])
	t.check(_shown().size() == 36, "b has not said, so every button is supported")
	var info := TestObc.app_info("b", "1", [0x01, 0x02])
	b.put_data(info.slice(0, 5))
	_settle([b])
	b.put_data(info.slice(5))
	_settle([b])
	t.check(_shown() == [0x01, 0x02, 0x33], "the buttons of both")
	link.press(0x01)
	link.press(0x01)
	link.release(0x01)
	link.release(0x01)
	t.check(_received(a) == [1, 1, 1, 1, 1, 0], "a gets one press and one release")
	t.check(_received(b) == [1, 1, 1, 1, 1, 0], "b gets the same")
	a.disconnect_from_host()
	_settle([b])
	t.check(link.app_names() == ["b"] and _shown() == [0x01, 0x02], "a's buttons leave with it")
	link.press(0x02)
	t.check(_received(b) == [1, 2, 1], "b still gets changes")
	b.disconnect_from_host()
	_settle([])
	t.check(link.app_names() == [] and _shown().size() == 36, "every button again")
	link.free()


func test_garbage(t) -> void:
	_start()
	var bad := _connect()
	var good := _connect()
	var noise := PackedByteArray()
	for i in 10_000:
		noise.append(i * 7 % 256)
	bad.put_data(noise)
	_settle([bad, good])
	link.press(0x35)
	t.check(_received(good) == [1, 0x35, 1], "the other app is still served")
	link.free()


func test_too_many(t) -> void:
	_start()
	var peers := []
	for i in Link.MAX_CLIENTS + 3:
		peers.append(_connect())
	t.check(link.app_names().size() == Link.MAX_CLIENTS, "the number of apps is limited")
	link.free()


func test_port_taken(t) -> void:
	var other := TCPServer.new()
	other.listen(Link.PORT)
	_start()
	t.check(link.port != 0 and link.port != Link.PORT, "another port is used")
	var app := _connect()
	link.press(0x01)
	t.check(_received(app) == [1, 1, 1], "and it works")
	link.free()
	other.stop()
	_start()
	t.check(link.port == Link.PORT, "the preferred port when it is free")
	link.free()


## Stands in for the Kotlin plugin.
class FakePlugin:
	var events := []
	var sent := []
	var calls := []

	func poll() -> PackedStringArray:
		var out := PackedStringArray(events)
		events.clear()
		return out

	func startNetwork(port: int, id: String) -> void:
		calls.append(["network", port, id])

	func startBluetooth(id: String) -> void:
		calls.append(["bluetooth", id])

	func send(change: PackedByteArray, held: PackedByteArray) -> void:
		sent.append([Array(change), Array(held)])


func _start_with_plugin() -> FakePlugin:
	var plugin := FakePlugin.new()
	link = Link.new()
	link._plugin = plugin
	link.start()
	return plugin


func test_bluetooth_app(t) -> void:
	var plugin := _start_with_plugin()
	var network_app := _connect()
	plugin.events = ["connected|AA:BB|", "connected|CC:DD|"]
	link.poll()
	t.check(link.app_names() == ["", "", ""], "apps on both transports")
	var info := TestObc.app_info("roulibrr", "1", [0x01]).hex_encode()
	plugin.events = ["data|AA:BB|" + info.left(8), "data|CC:DD|ff00", "data|AA:BB|" + info.substr(8), "data|EE:FF|" + info]
	link.poll()
	t.check(link.app_names() == ["", "roulibrr", ""], "split writes are joined, per app")
	link.press(0x02)
	link.release(0x02)
	t.check(plugin.sent == [[[1, 2, 1], [1, 2, 1]], [[1, 2, 0], [1]]], "the change, and what is held for reads")
	t.check(_received(network_app) == [1, 2, 1, 1, 2, 0], "the network app gets it too")
	plugin.events = ["disconnected|CC:DD|"]
	network_app.disconnect_from_host()
	_settle([])
	t.check(_shown() == [0x01], "only roulibrr is left")
	plugin.events = ["disconnected|AA:BB|", "connected|AA:BB|"]
	link.poll()
	t.check(link.app_names() == [""] and _shown().size() == 36, "a reconnected app starts afresh")
	link.free()


func test_status_and_retry(t) -> void:
	var plugin := _start_with_plugin()
	t.check(plugin.calls == [["network", link.port, Link._id()], ["bluetooth", Link._id()]], "both start by themselves")
	t.check(Link._id().length() == 12, "a random id")
	plugin.events = ["bluetooth|failed|turned off."]
	link.poll()
	t.check(link.bluetooth_error == "turned off." and link.bluetooth_name == "", "the reason is kept")
	t.check(_received_over_network(), "the network still works")
	plugin.calls.clear()
	link.start()
	t.check(["bluetooth", Link._id()] in plugin.calls and link.bluetooth_error == "", "Retry starts Bluetooth again")
	plugin.events = ["bluetooth|ready|My | phone", "network|failed|could not be announced (code 3)."]
	link.poll()
	t.check(link.bluetooth_error == "" and link.bluetooth_name == "My | phone", "ready, with the phone's name")
	t.check(link.network_error != "", "the network reason")
	plugin.calls.clear()
	link.start()
	t.check(plugin.calls.map(func(c): return c[0]) == ["network"], "Retry leaves a working Bluetooth alone")
	link.free()


func _received_over_network() -> bool:
	var app := _connect()
	link.press(0x01)
	link.release(0x01)
	return _received(app) == [1, 1, 1, 1, 1, 0]


func test_local_network(t) -> void:
	for case in [["wlan0", "192.168.1.20", true], ["wlan0", "10.0.0.4", true], ["ap0", "172.20.10.2", true], ["eth0", "172.32.0.1", false],
			["rmnet_data0", "10.23.4.5", false], ["lo", "127.0.0.1", false], ["wlan0", "fe80:0:0:0:1:2:3:4", false]]:
		t.check(Link._has_local_network([{name = case[0], addresses = [case[1]]}]) == case[2], str(case))
	t.check(not Link._has_local_network([]), "no interface")
