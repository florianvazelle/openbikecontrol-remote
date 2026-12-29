extends SceneTree
## Headless test runner: godot --headless -s tests/run_tests.gd
## Runs every test_* method of every tests/test_*.gd file and exits non-zero on any failure.

## Counts script errors, so a test that crashes or fails to compile is a failure too.
class ScriptErrors extends Logger:
	var count := 0

	func _log_error(_function, _file, _line, _code, _rationale, _editor_notify, error_type, _backtraces) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			count += 1


var failures := 0
var _current := ""


func _initialize() -> void:
	var script_errors := ScriptErrors.new()
	OS.add_logger(script_errors)
	var ran := 0
	await process_frame  # nodes are not ready before the first frame
	for file in DirAccess.get_files_at("res://tests"):
		if not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		var suite = load("res://tests/" + file).new()
		for method in suite.get_method_list():
			if method.name.begins_with("test_"):
				_current = "%s:%s" % [file, method.name]
				await suite.call(method.name, self)
				ran += 1
	failures += script_errors.count
	print("%d tests, %d failure(s), %d of them script errors" % [ran, failures, script_errors.count])
	quit(1 if failures else 0)


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL %s: %s" % [_current, what])
