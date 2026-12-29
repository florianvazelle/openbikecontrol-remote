@tool
extends EditorExportPlugin
## Adds the ObcRemote plugin AAR (built by android-plugin/) to Android exports.


func _get_name() -> String:
	return "ObcRemote"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformAndroid


func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	return PackedStringArray(["obc_remote_android/bin/obc-remote-release.aar"])
