/// Key identifiers used in Azeron profile files, mapped to device codes.
enum AzeronKeys {
    /// Device code for a file value such as `KeyW`, or a legacy numeric key code such as `87`.
    static func code(_ value: String) -> UInt16? {
        if value.isEmpty || value == "0" { return 0 }
        return codes[value] ?? Int(value).flatMap { legacy[$0] }
    }

    static func name(_ code: UInt16) -> String? { code == 0 ? "0" : names[code] }

    private static let names = Dictionary(codes.map { ($1, $0) }, uniquingKeysWith: { a, _ in a })

    private static let codes: [String: UInt16] = [
        "KeyA": 61444, "KeyB": 61445, "KeyC": 61446, "KeyD": 61447, "KeyE": 61448, "KeyF": 61449, "KeyG": 61450,
        "KeyH": 61451, "KeyI": 61452, "KeyJ": 61453, "KeyK": 61454, "KeyL": 61455, "KeyM": 61456, "KeyN": 61457,
        "KeyO": 61458, "KeyP": 61459, "KeyQ": 61460, "KeyR": 61461, "KeyS": 61462, "KeyT": 61463, "KeyU": 61464,
        "KeyV": 61465, "KeyW": 61466, "KeyX": 61467, "KeyY": 61468, "KeyZ": 61469, "Digit1": 61470, "Digit2": 61471,
        "Digit3": 61472, "Digit4": 61473, "Digit5": 61474, "Digit6": 61475, "Digit7": 61476, "Digit8": 61477,
        "Digit9": 61478, "Digit0": 61479, "Enter": 61480, "Escape": 61481, "Backspace": 61482, "Tab": 61483,
        "Space": 61484, "Minus": 61485, "Equal": 61486, "BracketLeft": 61487, "BracketRight": 61488,
        "Backslash": 61489, "IntlBackslash": 61540, "Semicolon": 61491, "Quote": 61492, "Backquote": 61493,
        "Comma": 61494, "Period": 61495, "Slash": 61496, "CapsLock": 61497, "F1": 61498, "F2": 61499, "F3": 61500,
        "F4": 61501, "F5": 61502, "F6": 61503, "F7": 61504, "F8": 61505, "F9": 61506, "F10": 61507, "F11": 61508,
        "F12": 61509, "PrintScreen": 61510, "ScrollLock": 61511, "Pause": 61512, "Insert": 61513, "Home": 61514,
        "PageUp": 61515, "Delete": 61516, "End": 61517, "PageDown": 61518, "ArrowRight": 61519, "ArrowLeft": 61520,
        "ArrowDown": 61521, "ArrowUp": 61522, "NumLock": 61523, "NumpadDivide": 61524, "NumpadMultiply": 61525,
        "NumpadSubtract": 61526, "NumpadAdd": 61527, "NumpadEnter": 61528, "Numpad1": 61529, "Numpad2": 61530,
        "Numpad3": 61531, "Numpad4": 61532, "Numpad5": 61533, "Numpad6": 61534, "Numpad7": 61535, "Numpad8": 61536,
        "Numpad9": 61537, "Numpad0": 61538, "NumpadDecimal": 61539, "ControlLeft": 57345, "ControlRight": 57360,
        "ShiftLeft": 57346, "ShiftRight": 57376, "AltLeft": 57348, "AltRight": 57408, "MetaLeft": 57352,
        "MetaRight": 57472, "ContextMenu": 61541, "MediaPlayPause": 58573, "MediaStop": 58551,
        "MediaTrackNext": 58549, "MediaTrackPrevious": 58550, "AudioVolumeMute": 58594, "AudioVolumeUp": 58601,
        "AudioVolumeDown": 58602, "F13": 61544, "F14": 61545, "F15": 61546, "F16": 61547, "F17": 61548, "F18": 61549,
        "F19": 61550, "F20": 61551, "F21": 61552, "F22": 61553, "F23": 61554, "F24": 61555,
    ]

    /// JavaScript key codes found in older files.
    private static let legacy: [Int: UInt16] = [
        17: 57345, 162: 57345, 163: 57360, 16: 57346, 160: 57346, 161: 57376, 18: 57348, 164: 57348, 165: 57408,
        91: 57352, 92: 57472, 95: 57986, 178: 58551, 176: 58549, 177: 58550, 179: 58573, 173: 58594, 175: 58601,
        174: 58602, 65: 61444, 66: 61445, 67: 61446, 68: 61447, 69: 61448, 70: 61449, 71: 61450, 72: 61451, 73: 61452,
        74: 61453, 75: 61454, 76: 61455, 77: 61456, 78: 61457, 79: 61458, 80: 61459, 81: 61460, 82: 61461, 83: 61462,
        84: 61463, 85: 61464, 86: 61465, 87: 61466, 88: 61467, 89: 61468, 90: 61469, 49: 61470, 50: 61471, 51: 61472,
        52: 61473, 53: 61474, 54: 61475, 55: 61476, 56: 61477, 57: 61478, 48: 61479, 13: 61480, 27: 61481, 8: 61482,
        9: 61483, 32: 61484, 189: 61485, 187: 61486, 219: 61487, 221: 61488, 220: 61489, 186: 61491, 222: 61492,
        192: 61493, 188: 61494, 190: 61495, 191: 61496, 20: 61497, 112: 61498, 113: 61499, 114: 61500, 115: 61501,
        116: 61502, 117: 61503, 118: 61504, 119: 61505, 120: 61506, 121: 61507, 122: 61508, 123: 61509, 44: 61510,
        145: 61511, 19: 61512, 45: 61513, 36: 61514, 33: 61515, 46: 61516, 35: 61517, 34: 61518, 39: 61519, 37: 61520,
        40: 61521, 38: 61522, 144: 61523, 111: 61524, 106: 61525, 109: 61526, 107: 61527, 97: 61529, 98: 61530,
        99: 61531, 100: 61532, 101: 61533, 102: 61534, 103: 61535, 104: 61536, 105: 61537, 96: 61538, 110: 61539,
        93: 61541, 124: 61544, 125: 61545, 126: 61546, 127: 61547, 128: 61548, 129: 61549, 130: 61550, 131: 61551,
        132: 61552, 133: 61553, 134: 61554, 135: 61555, 200: 57360, 201: 57376, 202: 57408, 203: 61528,
    ]
}
