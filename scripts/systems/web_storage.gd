class_name WebStorage
extends RefCounted
## Saving that survives more on the web.
##
## Godot keeps user:// in the browser's IndexedDB. Every save made through save_config()
## also keeps a copy of the file's text in localStorage, and load_config() falls back to
## that copy if the file is missing, so a failed IndexedDB sync or a half-cleared site
## does not lose anything. At start-up the game also asks the browser to keep its storage
## permanently (navigator.storage.persist()), so it is not cleared to free up space.
##
## For storage that is wiped anyway (cleared history, Safari dropping a site's data after
## a week away, another browser), download_text() / pick_text_file() save and load a
## backup file the player keeps.
##
## Off the web everything here is a plain ConfigFile save / load.

const MIRROR_PREFIX := "beanie_masters:"

## Set when an upload finishes (see pick_text_file); kept so the JS callback lives on.
static var _upload_callback: JavaScriptObject
static var _upload_handler: Callable


static func is_web() -> bool:
	return OS.has_feature("web")


## Asks the browser to keep this site's storage (no effect off the web, or if refused).
static func request_persistence() -> void:
	if is_web():
		JavaScriptBridge.eval("try { if (navigator.storage && navigator.storage.persist) { navigator.storage.persist(); } } catch (e) {}", true)


## Saves `config` to `path`, plus a localStorage copy on the web.
static func save_config(config: ConfigFile, path: String) -> void:
	config.save(path)
	if is_web():
		_mirror(path, config.encode_to_text())


## Loads `path` into `config`; on the web, from the localStorage copy if the file is gone
## (and puts the file back). True if anything was loaded.
static func load_config(config: ConfigFile, path: String) -> bool:
	if config.load(path) == OK:
		return true
	if not is_web():
		return false
	var text := _mirrored(path)
	if text == "" or config.parse(text) != OK:
		return false
	config.save(path)
	return true


## Offers `text` as a file download named `file_name` (web only).
static func download_text(text: String, file_name: String) -> void:
	if is_web():
		JavaScriptBridge.download_buffer(text.to_utf8_buffer(), file_name, "application/json")


## Opens the browser's file picker; `handler` gets the chosen file's text (web only).
static func pick_text_file(handler: Callable) -> void:
	if not is_web():
		return
	_upload_handler = handler
	_upload_callback = JavaScriptBridge.create_callback(_on_uploaded)
	var window := JavaScriptBridge.get_interface("window")
	window.beanieMastersUploaded = _upload_callback
	JavaScriptBridge.eval("""
		(function () {
			// The input must be in the page: some browsers (iPhone Safari among them) only
			// open the picker for an attached input.
			var old = document.getElementById('beanie-masters-upload');
			if (old) { old.remove(); }
			var input = document.createElement('input');
			input.id = 'beanie-masters-upload';
			input.type = 'file';
			input.accept = '.json,application/json,text/plain';
			input.style.position = 'fixed';
			input.style.left = '-1000px';
			input.style.opacity = '0';
			document.body.appendChild(input);
			input.onchange = function () {
				var file = input.files && input.files[0];
				input.remove();
				if (!file) { return; }
				var reader = new FileReader();
				reader.onload = function () { window.beanieMastersUploaded(String(reader.result)); };
				reader.readAsText(file);
			};
			input.click();
		})();
	""", true)


static func _on_uploaded(args: Array) -> void:
	if _upload_handler.is_valid() and not args.is_empty():
		_upload_handler.call(str(args[0]))


static func _mirror(path: String, text: String) -> void:
	var storage: Variant = JavaScriptBridge.get_interface("localStorage")
	if storage != null:
		storage.setItem(MIRROR_PREFIX + path, text)


static func _mirrored(path: String) -> String:
	var storage: Variant = JavaScriptBridge.get_interface("localStorage")
	if storage == null:
		return ""
	var value: Variant = storage.getItem(MIRROR_PREFIX + path)
	return str(value) if value != null else ""
