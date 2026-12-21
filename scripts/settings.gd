class_name Settings
extends RefCounted
## Persistent user settings (user://settings.cfg).

static var _cfg: ConfigFile
const PATH := "user://settings.cfg"


static func _load() -> void:
	if _cfg:
		return
	_cfg = ConfigFile.new()
	_cfg.load(PATH)


static func get_val(key: String, default: Variant) -> Variant:
	_load()
	return _cfg.get_value("game", key, default)


static func set_val(key: String, v: Variant) -> void:
	_load()
	_cfg.set_value("game", key, v)
	_cfg.save(PATH)


static func has(key: String) -> bool:
	_load()
	return _cfg.has_section_key("game", key)


## First launch: pick a graphics preset from the GPU (-2 Potato .. 3 Ultra). Integrated graphics start on
## Performance, software / unknown adapters on Potato, recent discrete cards on High, the rest on Medium.
static func detect_quality() -> int:
	var t := RenderingServer.get_video_adapter_type()
	var name := RenderingServer.get_video_adapter_name().to_lower()
	if t == RenderingDevice.DEVICE_TYPE_CPU or name.contains("llvmpipe") or name.contains("swiftshader") or name.contains("microsoft basic"):
		return -2
	if t == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU or (name.contains("intel") and not name.contains("arc")) or name.contains("vega 8") \
			or name.contains("radeon(tm) graphics") or name.contains("uhd") or name.contains("iris"):
		return -1
	if OS.get_name() == "Android" or OS.get_name() == "iOS":
		return -2
	for fast in ["rtx 30", "rtx 40", "rtx 50", "rx 6", "rx 7", "rx 9", "arc a7", "arc b"]:
		if name.contains(fast):
			return 2
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return -1
	return 1
