class_name NativeForm
extends RefCounted
## Typing on phones: the browser's own text boxes instead of Godot's.
##
## On a touch screen in a browser, Godot's text boxes can't reliably bring up the phone's
## keyboard (and iPhone zooms the page when a small text box gets focus). show() opens a
## small HTML card over the game, styled like the game, at the top of the screen so the
## keyboard never covers it, with real <input>s (the phone's keyboard, autofill and
## password managers all work). Its result goes to a callback: a Dictionary of the values
## by field id, or null when cancelled.

## Kept so the JS callback lives on while the card is open.
static var _callback: JavaScriptObject
static var _handler: Callable


## True where the card is used instead of Godot's text boxes (web on a touch screen).
static func wanted() -> bool:
	return OS.has_feature("web") and DeviceProfile.touch


## Opens the card. `fields`: [{id, label, type ("text" or "password"), max, value}].
## `handler` gets {id: text, ...} on submit, or null on cancel.
static func show(title: String, note: String, fields: Array, submit_label: String, handler: Callable) -> void:
	if not OS.has_feature("web"):
		return
	_handler = handler
	_callback = JavaScriptBridge.create_callback(_on_done)
	var window := JavaScriptBridge.get_interface("window")
	window.beanieMastersFormDone = _callback
	var spec := JSON.stringify({"title": title, "note": note, "fields": fields, "submit": submit_label})
	JavaScriptBridge.eval("(function (spec) {%s})(%s);" % [JS, spec], true)


static func _on_done(args: Array) -> void:
	var result: Variant = null
	if not args.is_empty() and str(args[0]) != "":
		result = JSON.parse_string(str(args[0]))
	if _handler.is_valid():
		_handler.call(result)


const JS := """
	var old = document.getElementById('bm-form');
	if (old) { old.remove(); }
	if (!document.getElementById('bm-form-style')) {
		var style = document.createElement('style');
		style.id = 'bm-form-style';
		style.textContent = '#bm-form input::placeholder { color: #5f6878; opacity: 1; }' +
			'#bm-form button { transition: transform .05s; }' +
			'#bm-form button:active { transform: translateY(4px); border-bottom-width: 3px !important; }';
		document.head.appendChild(style);
	}
	var wrap = document.createElement('div');
	wrap.id = 'bm-form';
	wrap.style.cssText = 'position:fixed;inset:0;z-index:1000;background:rgba(5,8,16,0.72);' +
		'display:flex;justify-content:center;align-items:flex-start;padding:max(10px, env(safe-area-inset-top)) 12px 12px;' +
		'font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;-webkit-user-select:text;user-select:text;';
	var card = document.createElement('form');
	// Like the game's cards: striped navy, a glowing gold border.
	card.style.cssText = 'width:min(580px,100%);border:5px solid #ffd133;border-radius:22px;' +
		'background:repeating-linear-gradient(115deg, rgba(255,255,255,0.035) 0 20px, rgba(255,255,255,0) 20px 54px), #1f2438;' +
		'padding:12px 16px 16px;box-sizing:border-box;color:#fff;text-align:center;' +
		'box-shadow:0 0 18px rgba(255,209,51,0.4), 0 10px 26px rgba(0,0,0,.5);';
	// The title on a slanted ink ribbon, like "VICTORY!".
	var title = document.createElement('div');
	title.textContent = spec.title;
	title.style.cssText = 'display:inline-block;transform:skewX(-12deg);background:#141a26;border:3px solid #ffd133;' +
		'border-radius:10px;padding:3px 26px;margin:0 auto 8px;font-size:22px;font-weight:900;color:#ffd133;' +
		'letter-spacing:.5px;text-shadow:0 2px 0 #141a26;';
	card.appendChild(title);
	if (spec.note) {
		var note = document.createElement('div');
		note.textContent = spec.note;
		note.style.cssText = 'font-size:14px;font-weight:600;color:#d1d6e8;margin-bottom:6px;';
		card.appendChild(note);
	}
	var inputs = [];
	spec.fields.forEach(function (f) {
		var input = document.createElement('input');
		input.type = f.type || 'text';
		input.placeholder = f.label;
		input.value = f.value || '';
		if (f.max) { input.maxLength = f.max; }
		input.autocapitalize = 'none';
		input.spellcheck = false;
		input.setAttribute('autocorrect', 'off');
		input.autocomplete = f.type === 'password' ? (f.id === 'password' && spec.submit !== 'SIGN IN' ? 'new-password' : 'current-password') : (f.id === 'username' ? 'username' : 'off');
		input.dataset.id = f.id;
		// 16px or more, or iPhone zooms the page in.
		input.style.cssText = 'display:block;width:100%;box-sizing:border-box;font-size:18px;font-weight:600;padding:10px 14px;margin:7px 0;' +
			'border:3px solid #141a26;border-bottom-width:6px;border-radius:12px;background:#fff;color:#141a26;outline:none;';
		input.onfocus = function () { input.style.borderColor = '#ffd133'; };
		input.onblur = function () { input.style.borderColor = '#141a26'; };
		card.appendChild(input);
		inputs.push(input);
	});
	var row = document.createElement('div');
	row.style.cssText = 'display:flex;gap:12px;justify-content:center;margin-top:12px;';
	function button(text, bg, fg, kind) {
		var b = document.createElement('button');
		b.type = kind;
		b.textContent = text;
		// Chunky buttons that press down into a thick ink edge, like the lobby keypad.
		b.style.cssText = 'font-size:17px;font-weight:800;padding:10px 20px;border-radius:14px;border:3px solid #141a26;' +
			'border-bottom-width:7px;background:' + bg + ';color:' + fg + ';min-width:130px;';
		return b;
	}
	var back = button('< BACK', '#e8eaf0', '#141a26', 'button');
	var go = button(spec.submit, '#ffd133', '#141a26', 'submit');
	row.appendChild(back);
	row.appendChild(go);
	card.appendChild(row);
	wrap.appendChild(card);
	document.body.appendChild(wrap);
	function finish(result) {
		wrap.remove();
		var canvas = document.querySelector('canvas');
		if (canvas) { canvas.focus(); }
		window.scrollTo(0, 0);
		window.beanieMastersFormDone(result === null ? '' : JSON.stringify(result));
	}
	back.onclick = function () { finish(null); };
	card.onsubmit = function (e) {
		e.preventDefault();
		var values = {};
		inputs.forEach(function (i) { values[i.dataset.id] = i.value; });
		finish(values);
	};
	setTimeout(function () { if (inputs[0]) { inputs[0].focus(); } }, 50);
"""
