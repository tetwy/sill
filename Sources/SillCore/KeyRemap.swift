/// The keyboard remap that turns the Dictation key (F5 on a MacBook) into F18, a key no keyboard here has.
public enum KeyRemap {
    public static let source = "HIDKeyboardModifierMappingSrc", target = "HIDKeyboardModifierMappingDst"
    public static let dictation: Int64 = 0xC_0000_00CF, f18: Int64 = 0x7_0000_006D

    /// Adds or removes Sill's entry and keeps every remap the user made elsewhere.
    public static func updated(_ map: [[String: Int64]], on: Bool) -> [[String: Int64]] {
        let others = map.filter { !($0[source] == dictation && (on || $0[target] == f18)) }
        return on ? others + [[source: dictation, target: f18]] : others
    }
}
